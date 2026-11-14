// gow2-nat33 (docs/vu1.md "Optimization 8"): which input words a run's result depends on, per word, on a recorded VIF1
// stream (.vifr). At every MSCAL of the main program (kinds 0..253, footprint as partest.cpp): the packet path
// (vu1pktRunRec) on the snapshot, then once per word of the footprint (header buffer 95 qw, input region 246 qw) and per
// pattern (a NaN-like poison, a mantissa change, a sign flip) with that one word changed: a different result (declined /
// packets / memory in qw 0..927 + 930.w / 967.w, the changed word itself compared as the run left it) = the run reads it.
// Prints, per kind, per place (header row by number, or as a row of a tag's matrix "m+k" (16 + tag.w + k); batch: tag 0 /
// later tags, stream qword s of S, after the batch, the sphere, before the base) the number of runs that read it.
// usage: memoscan <in.vifr> [max runs] [every n-th run]
#include "runtime/ps2_memory.h"
#include "runtime/ps2_vu1.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <set>
#include <string>
#include <vector>

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);
int vu1pktRunRec(int kind, const VU1State &st, const uint8_t *code, const uint8_t *mem, uint8_t *memOut, std::vector<uint8_t> &packets,
                 uint32_t &reason);

namespace
{
    struct Fp
    {
        uint32_t rLo = 0, rHi = 0, hLo = 0, hHi = 0, base = 0;
        bool ok = false;
    };
    Fp footprint(uint32_t pc, uint32_t top, uint32_t itop)
    {
        Fp f;
        top = (top + (pc == 0x18u ? 341u : pc == 0x30u ? 683u : 0u)) & 0x3FFu, itop &= 0x3FFu;
        f.base = top;
        if (top < 246u)
            f.rLo = 0, f.rHi = 246;
        else if (top >= 341u && top < 587u)
            f.rLo = 341, f.rHi = 587;
        else if (top >= 682u && top < 928u)
            f.rLo = 682, f.rHi = 928;
        else
            return f;
        if (itop != 246u && itop != 587u)
            return f;
        f.hLo = itop, f.hHi = itop + 95u;
        f.ok = true;
        return f;
    }
    struct Batch
    {
        uint32_t nTags = 0, S = 0, L = 0;
        std::vector<uint32_t> mats; // 16 + tag.w per tag
    };
    Batch batch(const Fp &F, const uint8_t *mem)
    {
        Batch b;
        uint32_t nl = 0;
        for (uint32_t t = 0; F.base + t < F.rHi && t < 64u; ++t)
        {
            uint32_t tg[4];
            std::memcpy(tg, mem + (F.base + t) * 16u, 16);
            nl += tg[0] & 0x7FFFu;
            b.mats.push_back((16u + (tg[3] & 0xFFFFu)) & 0x3FFu);
            if (t == 0)
                b.S = (tg[1] >> 28) ? (tg[1] >> 28) : 16u;
            if (tg[0] & 0x8000u)
            {
                b.nTags = t + 1u;
                break;
            }
        }
        b.L = b.nTags + nl * b.S;
        return b;
    }
    // header row h: "m<t?>+k" when it is row k (0..7) of a tag's matrix, else "h<h>"
    std::string hplace(const Batch &b, uint32_t h, int c)
    {
        char s[48];
        for (uint32_t t = 0; t < b.mats.size(); ++t)
            if (h >= b.mats[t] && h < b.mats[t] + 8u)
            {
                std::snprintf(s, sizeof s, "%s+%u.%c", t ? "mT" : "m0", h - b.mats[t], "xyzw"[c]);
                return s;
            }
        std::snprintf(s, sizeof s, "h%u.%c", h, "xyzw"[c]);
        return s;
    }
    std::string rplace(const Fp &F, const Batch &b, uint32_t q, int c)
    {
        char s[48];
        if (q < F.base)
            std::snprintf(s, sizeof s, "pre.%c", "xyzw"[c]);
        else
        {
            const uint32_t o = q - F.base;
            if (o == 244u)
                std::snprintf(s, sizeof s, "sph.%c", "xyzw"[c]);
            else if (o < b.nTags)
                std::snprintf(s, sizeof s, "tag%s.%c", o ? "T" : "0", "xyzw"[c]);
            else if (o < b.L)
                std::snprintf(s, sizeof s, "S%u.s%u.%c", b.S, (o - b.nTags) % b.S, "xyzw"[c]);
            else
                std::snprintf(s, sizeof s, "after.%c", "xyzw"[c]);
        }
        return s;
    }
    uint32_t pat(uint32_t word, uint32_t idx, int p)
    {
        return p == 0 ? (0xFFC0DEADu ^ (idx * 0x9E3779B1u)) : p == 1 ? word ^ 0x00400001u : word ^ 0x80000000u;
    }
}

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: memoscan <in.vifr> [max runs] [every n-th]\n"), 1;
    FILE *f = std::fopen(argv[1], "rb");
    if (!f)
        return 1;
    const long maxRuns = argc > 2 ? std::atol(argv[2]) : 1L << 40;
    const long every = argc > 3 ? std::max(1L, std::atol(argv[3])) : 1L;
    uint32_t hdr[4];
    if (std::fread(hdr, 4, 4, f) != 4 || hdr[0] != 0x52464956u)
        return std::fprintf(stderr, "not a VIFR file\n"), 1;
    const uint32_t S = hdr[2], R = hdr[3];
    if (S != sizeof(VU1State) || R != 92u)
        return std::fprintf(stderr, "state size %u\n", S), 1;
    std::vector<uint8_t> payload, pkO, pkA, pkB;
    auto mem = std::make_unique<uint8_t[]>(16384), outA = std::make_unique<uint8_t[]>(16384), outB = std::make_unique<uint8_t[]>(16384),
         mp = std::make_unique<uint8_t[]>(16384);
    std::map<int, unsigned long long> runsOf;
    std::map<int, std::map<std::string, unsigned long long>> readAt, presentAt; // kind -> place -> runs
    long run = 0;
    for (;;)
    {
        uint32_t kh[2];
        if (std::fread(kh, 4, 2, f) != 2)
            break;
        payload.resize(kh[1]);
        if (kh[1] && std::fread(payload.data(), 1, kh[1], f) != kh[1])
            break;
        if (kh[0] != 2u)
            continue;
        const long thisRun = run++;
        if (thisRun >= maxRuns)
            break;
        if (thisRun % every)
            continue;
        VU1State st;
        std::memcpy(&st, payload.data() + 16, S);
        const uint8_t *code = payload.data() + 16 + S + R, *data = code + 16384;
        std::memcpy(mem.get(), data, 16384);
        VU1State so = st;
        int kind = -1;
        (void)vu1natRunFamily(so, mem.get(), code, pkO, kind);
        const Fp F = footprint(st.pc, st.top, st.itop);
        if (!F.ok || kind < 0 || kind >= 254)
            continue;
        uint32_t reason = 0;
        if (vu1pktRunRec(kind, st, code, data, outA.get(), pkA, reason) != 1)
            continue;
        ++runsOf[kind];
        const Batch b = batch(F, data);
        std::set<std::string> read, present;
        auto probe = [&](uint32_t q, int c, const std::string &pl) {
            present.insert(pl);
            if (read.count(pl))
                return;
            const uint32_t idx = q * 4u + static_cast<uint32_t>(c);
            const uint32_t *wd = reinterpret_cast<const uint32_t *>(data);
            for (int p = 0; p < 3; ++p)
            {
                std::memcpy(mp.get(), data, 16384);
                uint32_t *w = reinterpret_cast<uint32_t *>(mp.get());
                w[idx] = pat(wd[idx], idx, p);
                const int rB = vu1pktRunRec(kind, st, code, mp.get(), outB.get(), pkB, reason);
                bool diff = rB != 1 || pkB != pkA;
                if (!diff)
                {
                    const uint32_t *wa = reinterpret_cast<const uint32_t *>(outA.get()), *wb = reinterpret_cast<const uint32_t *>(outB.get());
                    for (uint32_t i = 0; i < 928u * 4u && !diff; ++i)
                        diff = i == idx ? !(wb[i] == wa[i] || (wa[i] == wd[i] && wb[i] == w[idx])) : wb[i] != wa[i];
                    diff = diff || wb[930u * 4u + 3u] != wa[930u * 4u + 3u] || wb[967u * 4u + 3u] != wa[967u * 4u + 3u];
                }
                if (diff)
                {
                    read.insert(pl);
                    return;
                }
            }
        };
        for (uint32_t h = 0; h < 95u; ++h)
            for (int c = 0; c < 4; ++c)
                probe(F.hLo + h, c, hplace(b, h, c));
        for (uint32_t q = F.rLo; q < F.rHi; ++q)
            for (int c = 0; c < 4; ++c)
                probe(q, c, rplace(F, b, q, c));
        for (const std::string &p : present)
            ++presentAt[kind][p];
        for (const std::string &p : read)
            ++readAt[kind][p];
    }
    std::printf("runs %ld (every %ld-th scanned)\n", run, every);
    for (auto &k : runsOf)
    {
        std::printf("kind %d (%llu runs) read / present:", k.first, k.second);
        for (auto &p : presentAt[k.first])
        {
            const unsigned long long r = readAt[k.first][p.first];
            if (r)
                std::printf(" %s:%llu/%llu", p.first.c_str(), r, p.second);
        }
        std::printf("\n  never read:");
        for (auto &p : presentAt[k.first])
            if (!readAt[k.first][p.first])
                std::printf(" %s", p.first.c_str());
        std::printf("\n");
    }
    return 0;
}
