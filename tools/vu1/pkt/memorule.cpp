// gow2-nat33 (docs/vu1.md "Optimization 8"): proof and hit rate of the run memo's read sets (ps2_vu1_pkt_memo.inl,
// vu1pktMemoReadSet) on a recorded VIF1 stream (.vifr). At every MSCAL of a memoizable run (the snapshot = its inputs):
//   - complement test: the run (vu1pktRunRec) on the snapshot, then on the snapshot with every word of the footprint
//     (input region + header buffer) outside the read set changed at once, four patterns (a NaN-like poison, a mantissa
//     change, a sign flip, the words of the run before's snapshot): the same return, packets, and memory in qw 0..927 +
//     930.w / 967.w (a changed word: stored by neither run, or by both with the same value; the memo takes its stores
//     from a run on the block with those words changed, so a store of the value already there is seen);
//   - key test: runs whose read-set bits (and kind / pc / TOP / ITOP) equal an earlier run's must have its packets and
//     stores (the memo's own condition, on real data);
//   - the memo's hit rate (stored on the second sighting, taken from the third), by count and x86 ns.
// usage: memorule <in.vifr> [max runs]
#include "runtime/ps2_memory.h"
#include "runtime/ps2_vu1.h"
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include <memory>
#include <unordered_map>
#include <vector>

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);
int vu1pktRunRec(int kind, const VU1State &st, const uint8_t *code, const uint8_t *mem, uint8_t *memOut, std::vector<uint8_t> &packets,
                 uint32_t &reason);
bool vu1pktMemoReadSet(int kind, uint32_t pc, uint32_t top, uint32_t itop, const uint8_t *mem, uint8_t lanes[1024]);

namespace
{
    uint64_t fnv(const void *pv, size_t n, uint64_t h)
    {
        const uint8_t *p = static_cast<const uint8_t *>(pv);
        for (size_t i = 0; i < n; ++i)
            h = (h ^ p[i]) * 0x100000001B3ull;
        return h;
    }
    uint32_t pat(uint32_t word, uint32_t idx, int p, const uint32_t *prev)
    {
        return p == 0 ? (0xFFC0DEADu ^ (idx * 0x9E3779B1u)) : p == 1 ? word ^ 0x00400001u : p == 2 ? word ^ 0x80000000u : prev[idx];
    }
}

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: memorule <in.vifr> [max runs]\n"), 1;
    FILE *f = std::fopen(argv[1], "rb");
    if (!f)
        return 1;
    const long maxRuns = argc > 2 ? std::atol(argv[2]) : 1L << 40;
    // a VIFR stream (its MSCAL records) or a replay recording (.rec: one record per run, tools/vu1/harness)
    uint32_t hdr[4] = {};
    const bool vifr = std::fread(hdr, 4, 4, f) == 4 && hdr[0] == 0x52464956u;
    uint32_t S = sizeof(VU1State), R = 92u;
    if (vifr)
    {
        S = hdr[2], R = hdr[3];
        if (S != sizeof(VU1State) || R != 92u)
            return std::fprintf(stderr, "state size %u\n", S), 1;
    }
    else
        std::fseek(f, 0, SEEK_SET);
    struct RecR
    {
        uint32_t magic, maxCycles;
        uint64_t hash;
        VU1State state;
        uint8_t code[PS2_VU1_CODE_SIZE];
        uint8_t data[16384];
    };
    auto rr = std::make_unique<RecR>();
    std::vector<uint8_t> payload, pkO, pkA, pkB;
    auto mem = std::make_unique<uint8_t[]>(16384), outA = std::make_unique<uint8_t[]>(16384), outB = std::make_unique<uint8_t[]>(16384),
         mp = std::make_unique<uint8_t[]>(16384), prev = std::make_unique<uint8_t[]>(16384);
    bool havePrev = false;
    uint8_t lanes[1024];
    struct K
    {
        unsigned long long runs = 0, elig = 0, compBad = 0, keyRep = 0, keyBad = 0, hits = 0;
        double ns = 0, nsElig = 0, nsHit = 0, keyBytes = 0;
    };
    std::map<int, K> byKind;
    struct Seen
    {
        uint64_t res;
        int sightings;
        std::vector<uint8_t> data, out, pk; // the first run's block before / after and its packets
    };
    std::unordered_map<uint64_t, Seen> seen; // key hash -> result hash, sightings
    std::unordered_map<uint64_t, std::vector<uint8_t>> firstWith; // (result, kind, pc, TOP, ITOP) -> the first such run's block
    std::map<int, std::map<std::string, unsigned long long>> diffAt;
    std::map<int, unsigned long long> diffRuns;
    double nsAll = 0;
    int shown = 0;
    long run = 0;
    for (;;)
    {
        VU1State st;
        const uint8_t *code, *data;
        if (vifr)
        {
            uint32_t kh[2];
            if (std::fread(kh, 4, 2, f) != 2)
                break;
            payload.resize(kh[1]);
            if (kh[1] && std::fread(payload.data(), 1, kh[1], f) != kh[1])
                break;
            if (kh[0] != 2u)
                continue;
            std::memcpy(&st, payload.data() + 16, S);
            code = payload.data() + 16 + S + R, data = code + 16384;
        }
        else
        {
            if (std::fread(rr.get(), sizeof(RecR), 1, f) != 1)
                break;
            st = rr->state, code = rr->code, data = rr->data;
        }
        if (run++ >= maxRuns)
            break;
        std::memcpy(mem.get(), data, 16384);
        VU1State so = st;
        int kind = -1;
        (void)vu1natRunFamily(so, mem.get(), code, pkO, kind);
        K &kk = byKind[kind];
        ++kk.runs;
        uint32_t reason = 0;
        double ns = 0;
        int rA = 0;
        if (kind >= 0 && kind < 254)
        {
            ns = -1;
            for (int r = 0; r < 3; ++r)
            {
                const auto t0 = std::chrono::steady_clock::now();
                rA = vu1pktRunRec(kind, st, code, data, outA.get(), pkA, reason);
                const double t = std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - t0).count();
                ns = ns < 0 || t < ns ? t : ns;
            }
            kk.ns += ns, nsAll += ns;
        }
        const bool elig = rA == 1 && vu1pktMemoReadSet(kind, st.pc, st.top, st.itop, data, lanes);
        if (elig)
        {
            ++kk.elig, kk.nsElig += ns;
            // the footprint (input region + header buffer), as the read set's function names them
            const uint32_t base = (st.top + (st.pc == 0x18u ? 341u : st.pc == 0x30u ? 683u : 0u)) & 0x3FFu, itop = st.itop & 0x3FFu;
            const uint32_t rLo = base < 246u ? 0u : base < 587u ? 341u : 682u, rHi = rLo + 246u;
            auto inF = [&](uint32_t q) { return (q >= rLo && q < rHi) || (q >= itop && q < itop + 95u); };
            const uint32_t *wd = reinterpret_cast<const uint32_t *>(data);
            for (int p = 0; p < (havePrev ? 4 : 3); ++p)
            {
                std::memcpy(mp.get(), data, 16384);
                uint32_t *w = reinterpret_cast<uint32_t *>(mp.get());
                for (uint32_t q = 0; q < 928u; ++q)
                    if (inF(q))
                        for (int c = 0; c < 4; ++c)
                            if (!(lanes[q] >> c & 1u))
                                w[q * 4 + c] = pat(wd[q * 4 + c], q * 4 + c, p, reinterpret_cast<const uint32_t *>(prev.get()));
                const int rB = vu1pktRunRec(kind, st, code, mp.get(), outB.get(), pkB, reason);
                bool bad = rB != 1 || pkB != pkA;
                uint32_t at = 0;
                const uint32_t *wa = reinterpret_cast<const uint32_t *>(outA.get()), *wb = reinterpret_cast<const uint32_t *>(outB.get());
                for (uint32_t i = 0; i < 928u * 4u && !bad; ++i)
                {
                    const bool changed = w[i] != wd[i];
                    // (a changed word: neither run stored it, or both stored the same value: the memo's stores are the
                    // words a run on the changed block leaves different)
                    // (pattern 3, the run before's words: a word it gets may be the value the run stores, so only a
                    // different store or a missing one counts)
                    bad = !changed ? wb[i] != wa[i]
                        : p < 3 ? !((wb[i] == w[i] && wa[i] == wd[i]) || (wb[i] != w[i] && wb[i] == wa[i]))
                                : !(wb[i] == wa[i] || (wb[i] == w[i] && wa[i] == wd[i]));
                    at = i;
                }
                bad = bad || wb[930u * 4u + 3u] != wa[930u * 4u + 3u] || wb[967u * 4u + 3u] != wa[967u * 4u + 3u];
                if (bad)
                {
                    ++kk.compBad;
                    if (shown++ < 12)
                        std::printf("run %ld kind %d pc %x top %u itop %u: complement pattern %d changes the result (rB %d pk %zu/%zu, word %u = qw %u.%c)\n",
                                    run - 1, kind, st.pc, st.top, st.itop, p, rB, pkB.size(), pkA.size(), at, at / 4u, "xyzw"[at % 4u]);
                    break;
                }
            }
            // the key (read-set bits + kind / pc / TOP / ITOP) and the result (packets + changed qwords)
            uint64_t kh2 = fnv(&kind, 4, 0xcbf29ce484222325ull);
            const uint32_t h3[3] = {st.pc, st.top & 0x3FFu, itop};
            kh2 = fnv(h3, 12, kh2);
            for (uint32_t q = 0; q < 1024u; ++q)
                if (lanes[q])
                {
                    kh2 = fnv(&q, 4, kh2);
                    for (int c = 0; c < 4; ++c)
                        if (lanes[q] >> c & 1u)
                            kh2 = fnv(data + q * 16u + c * 4u, 4, kh2), kk.keyBytes += 4;
                }
            uint64_t res = fnv(pkA.data(), pkA.size(), 0xcbf29ce484222325ull);
            for (uint32_t q = 0; q < 928u; ++q)
                if (std::memcmp(outA.get() + q * 16u, data + q * 16u, 16))
                    res = fnv(&q, 4, res), res = fnv(outA.get() + q * 16u, 16, res);
            // MEMO_DIFF=1: a run with an earlier run's result (and kind / pc / TOP / ITOP) but other read-set bits: the
            // read-set words that differ, by place (h<row>.<lane> / b<offset from the base> / s the sphere)
            static const bool showDiff = std::getenv("MEMO_DIFF") != nullptr;
            if (showDiff)
            {
                const uint64_t rk = fnv(h3, 12, fnv(&kind, 4, res));
                auto ri = firstWith.find(rk);
                if (ri == firstWith.end())
                    firstWith.emplace(rk, std::vector<uint8_t>(data, data + 16384));
                else if (seen.find(kh2) == seen.end())
                {
                    ++diffRuns[kind];
                    for (uint32_t q = 0; q < 1024u; ++q)
                        for (int c = 0; c < 4; ++c)
                            if ((lanes[q] >> c & 1u) && std::memcmp(ri->second.data() + q * 16u + c * 4u, data + q * 16u + c * 4u, 4))
                            {
                                char b[32];
                                if (q >= itop && q < itop + 95u)
                                    std::snprintf(b, sizeof b, "h%u.%c", q - itop, "xyzw"[c]);
                                else if (q == base + 244u)
                                    std::snprintf(b, sizeof b, "s.%c", "xyzw"[c]);
                                else
                                    std::snprintf(b, sizeof b, "b%u.%c", q - base < 8u ? q - base : 8u, "xyzw"[c]);
                                ++diffAt[kind][b];
                            }
                }
            }
            auto it = seen.find(kh2);
            if (it == seen.end())
                seen.emplace(kh2, Seen{res, 1, std::vector<uint8_t>(data, data + 16384), std::vector<uint8_t>(outA.get(), outA.get() + 16384), pkA});
            else
            {
                ++kk.keyRep;
                // the same effects: packets, and every word either run stored (changed) holds the same value after both
                bool differ = it->second.pk != pkA;
                const uint32_t *d0 = reinterpret_cast<const uint32_t *>(it->second.data.data()), *o0 = reinterpret_cast<const uint32_t *>(it->second.out.data());
                const uint32_t *d1 = reinterpret_cast<const uint32_t *>(data), *o1 = reinterpret_cast<const uint32_t *>(outA.get());
                for (uint32_t i = 0; i < 928u * 4u && !differ; ++i)
                    differ = (o0[i] != d0[i] || o1[i] != d1[i]) && o0[i] != o1[i];
                if (differ)
                {
                    ++kk.keyBad;
                    if (shown++ < 12)
                        std::printf("run %ld kind %d: same read-set bits as an earlier run, different result\n", run - 1, kind);
                }
                if (++it->second.sightings >= 2) // (steady state: a scene seen again; the memo stores on the second sighting and hits from the third)
                    ++kk.hits, kk.nsHit += ns;
            }
        }
        std::memcpy(prev.get(), data, 16384);
        havePrev = true;
    }
    std::printf("runs %ld, packet path %.0f ns (x86, min of 3)\nkind: runs memoizable complement-bad | key repeats key-bad | repeats of a key (2nd+ sighting) | ns: memoizable / hits (share of all) | key bytes per run\n", run, nsAll);
    unsigned long long cb = 0, kb = 0;
    double nh = 0;
    for (auto &k : byKind)
        if (k.second.elig)
        {
            const K &x = k.second;
            cb += x.compBad, kb += x.keyBad, nh += x.nsHit;
            std::printf("  kind %3d: %6llu %6llu %4llu | %6llu %4llu | %6llu | %5.1f %% / %5.1f %% | %.0f\n", k.first, x.runs, x.elig, x.compBad, x.keyRep,
                        x.keyBad, x.hits, 100.0 * x.nsElig / nsAll, 100.0 * x.nsHit / nsAll, x.keyBytes / x.elig);
        }
    std::printf("complement-bad %llu key-bad %llu; memo hits %.1f %% of the packet path's time\n", cb, kb, 100.0 * nh / nsAll);
    for (auto &d : diffAt)
    {
        std::printf("kind %d: %llu runs with an earlier result, other read-set bits; differing:", d.first, diffRuns[d.first]);
        for (auto &x : d.second)
            if (x.second * 20u >= diffRuns[d.first])
                std::printf(" %s:%llu", x.first.c_str(), x.second);
        std::printf("\n");
    }
    return 0;
}
