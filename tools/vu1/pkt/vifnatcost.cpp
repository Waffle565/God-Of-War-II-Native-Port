// gow2-vifnat (docs/native-inventory.md #8): go / no-go gate for skipping UNPACKs that nobody reads, measured offline on a
// recorded VIF1 stream (.vifr, GOW_VIF1_REC) before any runtime code. Per run: the kind (vu1natRunFamily on the snapshot)
// and its input slot; per UNPACK: format, qwords, source bytes. Then three timed passes over the same UNPACK sequence:
//   base: every UNPACK expanded (vu1pktGameUnpack = the runtime's unpackInto), as today;
//   model: per input slot an ordered list of pending UNPACK records (interval [lo, hi) + regs; a later whole-lane record
//          that covers an older one drops it; anything else appends, so replay in order stays exact). At a run of a GPU-mesh
//          kind (assumed a key hit: reads only its tags / sphere / last vertex) the slot stays pending and the records made
//          for the run are hashed (CRC32C over their source bytes = the source-byte key); at any other typed run the own
//          slot's records are replayed (materialized); kinds 3 / 31 / 254 / 255 / unknown: every slot. Eager: UNPACKs
//          outside a slot, wrapping, MODE 2, CL < WL.
//   hash: the CRC32C pass alone.
// Prints qwords expanded / dropped / materialized, ns per run of each pass. A skip scheme can save at most base - model.
// usage: vifnatcost <in.vifr> [reps]
#include "runtime/ps2_memory.h"
#include "runtime/ps2_vu1.h"
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <nmmintrin.h>
#include <vector>

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);
void vu1pktGameUnpack(uint8_t *vuData, uint32_t cmd, const uint8_t *src, uint32_t cycle, uint32_t mode, uint32_t mask, uint32_t tops,
                      uint32_t row[4], const uint32_t col[4]);

namespace
{
    struct U
    {
        uint32_t cmd, cycle, mode, mask, tops, srcOff, nbytes, lo, hi, qw;
        uint32_t row[4], col[4];
        int slot;   // -1: eager
        bool whole; // unused
        uint32_t cl, wl;   // the write pattern: qwords lo + k * cl + j, j < wl
        uint8_t wr, cov;   // lanes it may write (over-estimate) / surely writes (under-estimate)
    };
    struct Run
    {
        uint32_t u0, u1; // UNPACKs since the previous run
        int kind, slot;
    };
    int slotOf(uint32_t q)
    {
        return q < 246u ? 0 : (q >= 341u && q < 587u) ? 1 : (q >= 682u && q < 928u) ? 2 : -1;
    }
    bool gpuKind(int k)
    {
        switch (k)
        {
        case 2: case 4: case 5: case 6: case 7: case 8: case 9: case 10: case 13: case 14: case 15: case 16: case 17: case 18:
        case 19: case 28: case 29: case 32: case 33: case 34: case 35: return true;
        default: return false;
        }
    }
    struct Rec
    {
        uint32_t u, lo, hi;
        bool whole;
    };
    // every qword / lane older writes is written again by newer (same pattern phase, inside its range)
    inline bool covers(const U &n, const U &o)
    {
        if ((o.wr & ~n.cov) || o.lo < n.lo || o.hi > n.hi)
            return false;
        if (n.cl == n.wl)
            return true; // contiguous
        return o.cl == n.cl && o.wl <= n.wl && (o.lo - n.lo) % n.cl + o.wl <= n.wl;
    }
    struct Stats
    {
        uint64_t eagerQw = 0, recQw = 0, dropQw = 0, matQw = 0, hashB = 0, recs = 0, maxList = 0, mat[4] = {};
    };
    inline uint64_t nowNs()
    {
        return std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
    }
    uint32_t crc(const uint8_t *p, uint32_t n, uint32_t c)
    {
        uint64_t h = c;
        while (n >= 8)
        {
            uint64_t v;
            std::memcpy(&v, p, 8);
            h = _mm_crc32_u64(h, v), p += 8, n -= 8;
        }
        while (n--)
            h = _mm_crc32_u8(static_cast<uint32_t>(h), *p++);
        return static_cast<uint32_t>(h);
    }
}

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: vifnatcost <in.vifr> [reps]\n"), 1;
    const int reps = argc > 2 ? std::max(1, std::atoi(argv[2])) : 5;
    FILE *f = std::fopen(argv[1], "rb");
    if (!f)
        return 1;
    uint32_t hdr[4];
    if (std::fread(hdr, 4, 4, f) != 4 || hdr[0] != 0x52464956u)
        return std::fprintf(stderr, "not a VIFR file\n"), 1;
    const uint32_t S = hdr[2], R = hdr[3];
    if (S != sizeof(VU1State) || R != 92u)
        return std::fprintf(stderr, "state size %u\n", S), 1;
    std::vector<uint8_t> payload, pk, src; // src: every parsed stream byte (UNPACK sources point into it)
    src.reserve(256u << 20);
    std::vector<U> us;
    std::vector<Run> runs;
    auto mem = std::make_unique<uint8_t[]>(16384);
    bool haveRegs = false;
    uint32_t cycle = 0, mode = 0, mask = 0, base = 0, ofst = 0, tops = 0, dbf = 0, row[4] = {}, col[4] = {};
    size_t parsed = 0; // first unparsed byte of src
    uint32_t u0 = 0;
    std::map<uint32_t, uint64_t> fmtQw; // (vn vl) -> qwords
    auto parse = [&]() {
        size_t pos = parsed;
        const size_t n = src.size();
        while (pos + 4 <= n)
        {
            uint32_t code;
            std::memcpy(&code, &src[pos], 4);
            const uint32_t imm = code & 0xFFFFu, num = (code >> 16) & 0xFFu, cmd = (code >> 24) & 0x7Fu;
            if (cmd >= 0x60u)
            {
                const uint32_t vn = (cmd >> 2) & 3u, vl = cmd & 3u, nn = num ? num : 256u;
                const uint32_t cl = cycle & 0xFFu, wl0 = (cycle >> 8) & 0xFFu, wl = wl0 ? wl0 : 256u;
                const uint32_t ndata = cl >= wl ? nn : (nn / wl) * cl + std::min(nn % wl, cl);
                const uint32_t bits = vl == 3u ? 16u : (32u >> vl) * (vn + 1u);
                const uint32_t nbytes = (ndata * bits + 31u) / 32u * 4u;
                if (pos + 4 + nbytes > n)
                    break;
                U u{};
                u.cmd = code, u.cycle = cycle, u.mode = mode, u.mask = mask, u.tops = tops, u.srcOff = static_cast<uint32_t>(pos + 4);
                u.nbytes = nbytes, u.qw = nn;
                std::memcpy(u.row, row, 16), std::memcpy(u.col, col, 16);
                uint32_t addr = imm & 0x3FFu;
                if (imm & 0x8000u)
                    addr += tops;
                const uint32_t clx = cl ? cl : 1u, wlx = wl0 ? wl0 : 1u;
                const uint32_t span = clx >= wlx ? ((nn - 1u) / wlx) * clx + (nn - 1u) % wlx + 1u : nn;
                u.lo = addr, u.hi = addr + std::max(span, 1u);
                const bool masked = (cmd & 0x10u) != 0;
                u.cl = clx, u.wl = wlx;
                u.wr = 0xFu, u.cov = masked ? 0u : (vn == 2u && vl != 3u && (mode & 3u) == 0u) ? 0x7u : 0xFu; // V3 keeps W
                const int s = slotOf(u.lo);
                u.slot = (s >= 0 && slotOf(u.hi - 1u) == s && u.hi <= 1024u && clx >= wlx && (mode & 3u) != 2u) ? s : -1;
                fmtQw[(vn << 4) | vl] += nn;
                us.push_back(u);
                pos += 4 + nbytes;
                continue;
            }
            size_t size = 4;
            if (cmd == 0x01u)
                cycle = imm;
            else if (cmd == 0x02u)
                ofst = imm & 0x3FFu, dbf = 0, tops = base;
            else if (cmd == 0x03u)
                base = imm & 0x3FFu;
            else if (cmd == 0x05u)
                mode = imm & 3u;
            else if (cmd == 0x14u || cmd == 0x15u || cmd == 0x17u)
                tops = dbf ? base : (base + ofst) & 0x3FFu, dbf ^= 1u;
            else if (cmd == 0x20u)
            {
                if (pos + 8 > n)
                    break;
                std::memcpy(&mask, &src[pos + 4], 4), size = 8;
            }
            else if (cmd == 0x30u || cmd == 0x31u)
            {
                if (pos + 20 > n)
                    break;
                std::memcpy(cmd == 0x30u ? row : col, &src[pos + 4], 16), size = 20;
            }
            else if (cmd == 0x4Au)
                size = 4 + (num ? num : 256u) * 8u;
            else if (cmd == 0x50u || cmd == 0x51u)
                size = 4 + (imm ? imm : 65536u) * 16u;
            if (pos + size > n)
                break;
            pos += size;
        }
        parsed = pos;
    };
    for (;;)
    {
        uint32_t kh[2];
        if (std::fread(kh, 4, 2, f) != 2)
            break;
        payload.resize(kh[1]);
        if (kh[1] && std::fread(payload.data(), 1, kh[1], f) != kh[1])
            break;
        if (kh[0] == 1u)
        {
            if (haveRegs)
                src.insert(src.end(), payload.begin(), payload.end()), parse();
            continue;
        }
        if (kh[0] != 2u)
            continue;
        uint32_t vr[23];
        std::memcpy(vr, payload.data() + 16 + S, sizeof vr);
        cycle = vr[4], mode = vr[5], mask = vr[7], base = vr[10], ofst = vr[11];
        if (!haveRegs)
        {
            tops = vr[12], dbf = (vr[0] >> 7) & 1u, haveRegs = true, parsed = src.size();
            std::memcpy(row, vr + 15, 16), std::memcpy(col, vr + 19, 16);
            u0 = static_cast<uint32_t>(us.size());
            continue;
        }
        tops = vr[12], dbf = (vr[0] >> 7) & 1u;
        uint32_t st[4];
        std::memcpy(st, payload.data(), 16);
        VU1State s;
        std::memcpy(&s, payload.data() + 16, S);
        const uint8_t *code = payload.data() + 16 + S + R, *data = code + 16384;
        std::memcpy(mem.get(), data, 16384);
        int kind = -1;
        (void)vu1natRunFamily(s, mem.get(), code, pk, kind);
        const uint32_t pc = st[0] & 0x3FFFu;
        const uint32_t top = ((st[1] & 0x3FFu) + (pc == 0x18u ? 341u : pc == 0x30u ? 683u : 0u)) & 0x3FFu;
        Run r{u0, static_cast<uint32_t>(us.size()), kind, (pc == 0u || pc == 0x18u || pc == 0x30u) ? slotOf(top) : -1};
        runs.push_back(r);
        u0 = r.u1;
    }
    std::fclose(f);
    std::printf("runs %zu unpacks %zu stream bytes %zu\n", runs.size(), us.size(), src.size());
    std::map<int, std::pair<uint64_t, uint64_t>> byKind; // kind -> runs, qwords
    uint64_t totQw = 0, slotQw = 0, srcB = 0;
    for (const Run &r : runs)
        for (uint32_t i = r.u0; i < r.u1; ++i)
            byKind[r.kind].second += us[i].qw, totQw += us[i].qw, slotQw += us[i].slot >= 0 ? us[i].qw : 0u, srcB += us[i].nbytes;
    for (const Run &r : runs)
        ++byKind[r.kind].first;
    std::printf("qwords %llu (%.0f per run), in-slot recordable %.1f %%, source bytes %.1f %% of the expanded bytes\n",
                (unsigned long long)totQw, double(totQw) / runs.size(), 100.0 * slotQw / totQw, 100.0 * srcB / (totQw * 16.0));
    for (auto &kv : byKind)
        if (kv.second.second * 200 > totQw)
            std::printf("  kind %3d%s runs %6llu qw %8llu (%4.1f %%)\n", kv.first, gpuKind(kv.first) ? " gpu" : "    ",
                        (unsigned long long)kv.second.first, (unsigned long long)kv.second.second, 100.0 * kv.second.second / totQw);
    for (auto &kv : fmtQw)
        std::printf("  fmt V%u-%u qw %llu\n", (kv.first >> 4) + 1u, 32u >> (kv.first & 3u), (unsigned long long)kv.second);

    auto vm = std::make_unique<uint8_t[]>(16384);
    auto unpack = [&](const U &u) {
        uint32_t rw[4];
        std::memcpy(rw, u.row, 16);
        vu1pktGameUnpack(vm.get(), u.cmd, src.data() + u.srcOff, u.cycle, u.mode, u.mask, u.tops, rw, u.col);
    };
    uint32_t sink = 0;
    std::vector<uint8_t> dropped(us.size(), 0);
    Stats stt;
    auto model = [&](bool doHash) {
        Stats st;
        std::vector<Rec> list[3];
        for (auto &l : list)
            l.reserve(64);
        auto materialize = [&](int s, int why) {
            for (const Rec &rc : list[s])
                unpack(us[rc.u]), st.matQw += us[rc.u].qw, st.mat[why] += us[rc.u].qw;
            list[s].clear();
        };
        const uint64_t t0 = nowNs();
        for (const Run &r : runs)
        {
            const uint32_t first = r.u0;
            for (uint32_t i = r.u0; i < r.u1; ++i)
            {
                const U &u = us[i];
                if (u.slot < 0)
                {
                    for (int s = 0; s < 3; ++s) // an eager write over pending qwords: those first (in order)
                        if (!list[s].empty() && slotOf(u.lo) == s)
                            materialize(s, 0);
                    unpack(u), st.eagerQw += u.qw;
                    continue;
                }
                std::vector<Rec> &l = list[u.slot];
                if (u.cov)
                {
                    size_t w = 0;
                    for (size_t j = 0; j < l.size(); ++j)
                        if (covers(u, us[l[j].u]))
                            st.dropQw += us[l[j].u].qw, dropped[l[j].u] = 1;
                        else
                            l[w++] = l[j];
                    l.resize(w);
                }
                if (l.size() >= 48u)
                    materialize(u.slot, 1);
                l.push_back(Rec{i, u.lo, u.hi, false}), st.recQw += u.qw, ++st.recs;
                st.maxList = std::max<uint64_t>(st.maxList, l.size());
            }
            if (r.slot >= 0 && gpuKind(r.kind))
            {
                // the source-byte key over this run's records (hit: nothing else read but a few qwords)
                if (doHash)
                    for (const Rec &rc : list[r.slot])
                        if (rc.u >= first)
                            sink ^= crc(src.data() + us[rc.u].srcOff, us[rc.u].nbytes, us[rc.u].cmd), st.hashB += us[rc.u].nbytes;
            }
            else if (r.slot >= 0 && r.kind >= 0 && r.kind != 3 && r.kind != 31 && r.kind < 254)
                materialize(r.slot, 2);
            else
                for (int s = 0; s < 3; ++s)
                    materialize(s, 3);
        }
        for (int s = 0; s < 3; ++s)
            materialize(s, 3);
        const uint64_t t = nowNs() - t0;
        if (doHash)
            stt = st;
        return t;
    };
    // model2: the cheapest bookkeeping found: a record is tested for cover only against the newest record that starts at
    // the same qword (a direct table per slot), dropped records are marked dead in place
    auto model2 = [&](bool doHash, uint64_t *dropOut) {
        struct R2 { uint32_t u; uint8_t dead; };
        std::vector<R2> list[3];
        static int32_t at[3][1024];
        for (int s = 0; s < 3; ++s)
            list[s].reserve(256), std::fill(at[s], at[s] + 1024, -1);
        uint64_t drop = 0;
        auto materialize = [&](int s) {
            for (const R2 &rc : list[s])
                if (!rc.dead)
                    unpack(us[rc.u]);
            for (const R2 &rc : list[s])
                at[s][us[rc.u].lo] = -1;
            list[s].clear();
        };
        const uint64_t t0 = nowNs();
        for (const Run &r : runs)
        {
            const uint32_t first = r.u0;
            for (uint32_t i = r.u0; i < r.u1; ++i)
            {
                const U &u = us[i];
                if (u.slot < 0)
                {
                    const int s = slotOf(u.lo);
                    if (s >= 0 && !list[s].empty())
                        materialize(s);
                    unpack(u);
                    continue;
                }
                std::vector<R2> &l = list[u.slot];
                int32_t &a = at[u.slot][u.lo];
                if (a >= 0 && !l[a].dead && covers(u, us[l[a].u]))
                    l[a].dead = 1, drop += us[l[a].u].qw;
                if (l.size() >= 255u)
                    materialize(u.slot);
                a = static_cast<int32_t>(l.size());
                l.push_back(R2{i, 0});
            }
            if (r.slot >= 0 && gpuKind(r.kind))
            {
                if (doHash)
                    for (uint32_t i = r.u0; i < r.u1; ++i)
                        if (us[i].slot >= 0)
                            sink ^= crc(src.data() + us[i].srcOff, us[i].nbytes, us[i].cmd);
                (void)first;
            }
            else if (r.slot >= 0 && r.kind >= 0 && r.kind != 3 && r.kind != 31 && r.kind < 254)
                materialize(r.slot);
            else
                for (int s = 0; s < 3; ++s)
                    materialize(s);
        }
        for (int s = 0; s < 3; ++s)
            materialize(s);
        if (dropOut)
            *dropOut = drop;
        return nowNs() - t0;
    };
    uint64_t drop2 = 0, tM2 = ~0ull, tM2h = ~0ull;
    model2(false, &drop2);
    model(true); // fills dropped[]
    uint64_t tBase = ~0ull, tHash = ~0ull, tModel = ~0ull, tModelNh = ~0ull, tIdeal = ~0ull, tRunHash = ~0ull;
    for (int k = 0; k < reps; ++k)
    {
        uint64_t t0 = nowNs();
        for (const U &u : us)
            unpack(u);
        tBase = std::min(tBase, nowNs() - t0);
        t0 = nowNs(); // the expansions a skip scheme still does, with zero bookkeeping (same order)
        for (size_t i = 0; i < us.size(); ++i)
            if (!dropped[i])
                unpack(us[i]);
        tIdeal = std::min(tIdeal, nowNs() - t0);
        t0 = nowNs();
        for (const U &u : us)
            sink ^= crc(src.data() + u.srcOff, u.nbytes, u.cmd);
        tHash = std::min(tHash, nowNs() - t0);
        t0 = nowNs(); // the hash of the GPU-kind runs' recorded UNPACKs alone
        for (const Run &r : runs)
            if (r.slot >= 0 && gpuKind(r.kind))
                for (uint32_t i = r.u0; i < r.u1; ++i)
                    if (us[i].slot >= 0)
                        sink ^= crc(src.data() + us[i].srcOff, us[i].nbytes, us[i].cmd);
        tRunHash = std::min(tRunHash, nowNs() - t0);
        tModel = std::min(tModel, model(true));
        tModelNh = std::min(tModelNh, model(false));
        tM2 = std::min(tM2, model2(false, nullptr));
        tM2h = std::min(tM2h, model2(true, nullptr));
    }
    const double nr = double(runs.size());
    std::printf("model: eager qw %llu, recorded %llu, dropped %llu (%.1f %% of all), materialized %llu, hashed bytes %llu, max list %llu\n",
                (unsigned long long)stt.eagerQw, (unsigned long long)stt.recQw, (unsigned long long)stt.dropQw, 100.0 * stt.dropQw / totQw,
                (unsigned long long)stt.matQw, (unsigned long long)stt.hashB, (unsigned long long)stt.maxList);
    std::printf("materialized by: eager write %llu, list full %llu, own-slot typed run %llu, whole-block run / end %llu\n",
                (unsigned long long)stt.mat[0], (unsigned long long)stt.mat[1], (unsigned long long)stt.mat[2], (unsigned long long)stt.mat[3]);
    std::printf("ns per run (min of %d): base %.1f | ideal (no dropped expansion, no bookkeeping) %.1f | model w/o key %.1f | model + "
                "source key %.1f | key alone %.1f | crc of every source byte %.1f   [sink %u]\n",
                reps, tBase / nr, tIdeal / nr, tModelNh / nr, tModel / nr, tRunHash / nr, tHash / nr, sink);
    std::printf("ceiling saving %.1f %% of base; bookkeeping %.1f ns/run; key %.1f ns/run; net (with key) %.1f %%\n",
                100.0 * (double(tBase) - double(tIdeal)) / double(tBase), (double(tModelNh) - double(tIdeal)) / nr,
                (double(tModel) - double(tModelNh)) / nr, 100.0 * (double(tBase) - double(tModel)) / double(tBase));
    std::printf("model2 (same-start cover only): dropped %.1f %% of all qwords, ns per run w/o key %.1f, with key %.1f, net %.1f %%\n",
                100.0 * drop2 / totQw, tM2 / nr, tM2h / nr, 100.0 * (double(tBase) - double(tM2h)) / double(tBase));
    return 0;
}
