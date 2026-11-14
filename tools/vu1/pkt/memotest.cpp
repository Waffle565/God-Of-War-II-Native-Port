// gow2-nat33 (docs/vu1.md "Optimization 8"): how much of the worker's time a frame-to-frame memo of whole runs could
// save, and which input words differ between runs with the same result. On a recorded VIF1 stream (.vifr), at every
// MSCAL of the main program (kinds 0..253, footprint as partest.cpp: the input region + the ITOP header buffer):
//   - the packet path (vu1pktRunRec) on the snapshot, timed (x86 ns, min of 3);
//   - the run's result R = its packets + its writes inside the footprint (qword offsets relative to the batch base / the
//     header buffer, bytes after), hashed; a run whose R equals an earlier run's is a "repeat" (time-weighted per kind);
//   - for a repeat: the input words (footprint, relative) that differ from the first run with that R, by place
//     (header row / lane, batch tag / stream qword / lane, after the batch, the sphere): the candidates for "not read".
// usage: memotest <in.vifr> [max runs]   (MEMO_ABS=1: R and the places with absolute addresses (pc / TOP / ITOP in R))
#include "runtime/ps2_memory.h"
#include "runtime/ps2_vu1.h"
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <unordered_map>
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
        bool in(uint32_t q) const { return (q >= rLo && q < rHi) || (q >= hLo && q < hHi); }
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
    uint64_t fnv(const void *pv, size_t n, uint64_t h)
    {
        const uint8_t *p = static_cast<const uint8_t *>(pv);
        for (size_t i = 0; i < n; ++i)
            h = (h ^ p[i]) * 0x100000001B3ull;
        return h;
    }
    // the input words of the footprint, relative: header rows 0..94 at 0..94, the region from the batch base at 100..
    // (base .. rHi), the region before the base at 400.. (rLo .. base)
    struct In
    {
        std::vector<uint32_t> w; // [rel qw * 4 + lane]
        uint32_t nTags = 0, S = 0, L = 0;
    };
    In inputs(const Fp &F, const uint8_t *mem)
    {
        In in;
        in.w.assign(700u * 4u, 0u);
        auto put = [&](uint32_t rel, uint32_t q) { std::memcpy(&in.w[rel * 4u], mem + q * 16u, 16); };
        for (uint32_t k = 0; k < 95u; ++k)
            put(k, F.hLo + k);
        for (uint32_t q = F.base; q < F.rHi; ++q)
            put(100u + (q - F.base), q);
        for (uint32_t q = F.rLo; q < F.base; ++q)
            put(400u + (q - F.rLo), q);
        // the batch: tags up to the EOP one, then the vertices
        uint32_t nl = 0;
        for (uint32_t t = 0; F.base + t < F.rHi && t < 64u; ++t)
        {
            uint32_t tg[4];
            std::memcpy(tg, mem + (F.base + t) * 16u, 16);
            nl += tg[0] & 0x7FFFu;
            if (t == 0)
                in.S = (tg[1] >> 28) ? (tg[1] >> 28) : 16u;
            if (tg[0] & 0x8000u)
            {
                in.nTags = t + 1u;
                break;
            }
        }
        in.L = in.nTags + nl * in.S;
        return in;
    }
    // the place of a relative word for the histogram
    std::string place(const In &in, uint32_t rel)
    {
        const uint32_t q = rel / 4u, c = rel % 4u;
        char b[64];
        if (q < 95u)
            std::snprintf(b, sizeof b, "h%u.%c", q, "xyzw"[c]);
        else if (q >= 400u)
            std::snprintf(b, sizeof b, "pre.%c", "xyzw"[c]);
        else
        {
            const uint32_t o = q - 100u;
            if (o == 244u)
                std::snprintf(b, sizeof b, "sph.%c", "xyzw"[c]);
            else if (o < in.nTags)
                std::snprintf(b, sizeof b, "tag%u.%c", o ? 1u : 0u, "xyzw"[c]);
            else if (o < in.L)
                std::snprintf(b, sizeof b, "S%u.s%u.%c", in.S, (o - in.nTags) % in.S, "xyzw"[c]);
            else
                std::snprintf(b, sizeof b, "after.%c", "xyzw"[c]);
        }
        return b;
    }
}

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: memotest <in.vifr> [max runs]\n"), 1;
    FILE *f = std::fopen(argv[1], "rb");
    if (!f)
        return 1;
    const long maxRuns = argc > 2 ? std::atol(argv[2]) : 1L << 40;
    const bool absKey = std::getenv("MEMO_ABS") && std::getenv("MEMO_ABS")[0] == '1';
    uint32_t hdr[4];
    if (std::fread(hdr, 4, 4, f) != 4 || hdr[0] != 0x52464956u)
        return std::fprintf(stderr, "not a VIFR file\n"), 1;
    const uint32_t S = hdr[2], R = hdr[3];
    if (S != sizeof(VU1State) || R != 92u)
        return std::fprintf(stderr, "state size %u\n", S), 1;
    std::vector<uint8_t> payload, pkO, pkA;
    auto mem = std::make_unique<uint8_t[]>(16384), outA = std::make_unique<uint8_t[]>(16384);
    struct K
    {
        unsigned long long runs = 0, elig = 0, rep = 0, repBig = 0;
        double ns = 0, nsRep = 0, nsBig = 0;
    };
    std::map<int, K> byKind;
    struct First
    {
        long run;
        int kind;
        In in;
    };
    std::unordered_map<uint64_t, First> firstOf;
    std::map<int, std::map<std::string, unsigned long long>> diffAt; // kind -> place -> repeats where it differs
    std::map<int, unsigned long long> repsWithIn;
    unsigned long long dist[6] = {};
    double nsAll = 0;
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
        VU1State st;
        std::memcpy(&st, payload.data() + 16, S);
        const uint8_t *code = payload.data() + 16 + S + R, *data = code + 16384;
        std::memcpy(mem.get(), data, 16384);
        VU1State so = st;
        int kind = -1;
        (void)vu1natRunFamily(so, mem.get(), code, pkO, kind);
        K &kk = byKind[kind];
        ++kk.runs;
        const Fp F = footprint(st.pc, st.top, st.itop);
        if (F.ok && kind >= 0 && kind < 254)
        {
            uint32_t reason = 0;
            double ns = -1;
            int rA = 0;
            for (int r = 0; r < 3; ++r)
            {
                const auto t0 = std::chrono::steady_clock::now();
                rA = vu1pktRunRec(kind, st, code, data, outA.get(), pkA, reason);
                const double t = std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - t0).count();
                ns = ns < 0 || t < ns ? t : ns;
            }
            nsAll += ns;
            kk.ns += ns;
            if (rA == 1)
            {
                ++kk.elig;
                const bool big = pkA.size() > 256u;
                if (big)
                    kk.nsBig += ns;
                // the result: packets + writes inside F (relative offsets)
                uint64_t h = fnv(&kind, sizeof kind, 0xcbf29ce484222325ull);
                if (absKey)
                {
                    const uint32_t k3[3] = {st.pc, st.top & 0x3FFu, st.itop & 0x3FFu};
                    h = fnv(k3, sizeof k3, h);
                }
                h = fnv(pkA.data(), pkA.size(), h);
                for (uint32_t q = 0; q < 928u; ++q)
                    if (std::memcmp(outA.get() + q * 16u, data + q * 16u, 16))
                    {
                        const int32_t rel = q >= F.hLo && q < F.hHi ? static_cast<int32_t>(q - F.hLo) : static_cast<int32_t>(q) - static_cast<int32_t>(F.base) + 1000;
                        h = fnv(&rel, 4, h);
                        h = fnv(outA.get() + q * 16u, 16, h);
                    }
                auto it = firstOf.find(h);
                if (it == firstOf.end())
                    firstOf.emplace(h, First{run, kind, inputs(F, data)});
                else
                {
                    ++kk.rep, kk.nsRep += ns, kk.repBig += big;
                    const long d = run - it->second.run;
                    ++dist[d < 8 ? 0 : d < 64 ? 1 : d < 512 ? 2 : d < 1500 ? 3 : d < 2500 ? 4 : 5];
                    const In now = inputs(F, data);
                    const In &was = it->second.in;
                    ++repsWithIn[kind];
                    std::map<std::string, unsigned long long> &m = diffAt[kind];
                    std::vector<std::string> seen;
                    for (uint32_t w = 0; w < now.w.size(); ++w)
                        if (now.w[w] != was.w[w])
                        {
                            std::string p = place(now, w);
                            if (std::find(seen.begin(), seen.end(), p) == seen.end())
                                seen.push_back(p), ++m[p];
                        }
                    it->second.run = run;
                }
            }
        }
        if (++run >= maxRuns)
            break;
    }
    std::printf("runs %ld, packet path ns %.0f (x86, min of 3)\nkind: runs eligible repeats (big) | ns share | ns of repeats (share of all)\n", run, nsAll);
    for (auto &k : byKind)
        if (k.second.elig)
            std::printf("  kind %3d: %6llu %6llu %6llu (%llu) | %5.1f %% | %5.1f %% big %5.1f %%\n", k.first, k.second.runs, k.second.elig, k.second.rep,
                        k.second.repBig, 100.0 * k.second.ns / nsAll, 100.0 * k.second.nsRep / nsAll, 100.0 * k.second.nsBig / nsAll);
    double rep = 0;
    for (auto &k : byKind)
        rep += k.second.nsRep;
    std::printf("repeats: %.1f %% of the packet path's time; distance <8 / <64 / <512 / <1500 / <2500 / more: %llu %llu %llu %llu %llu %llu\n",
                100.0 * rep / nsAll, dist[0], dist[1], dist[2], dist[3], dist[4], dist[5]);
    for (auto &d : diffAt)
    {
        std::printf("kind %d (%llu repeats): differing input words by place (repeats):", d.first, repsWithIn[d.first]);
        std::vector<std::pair<unsigned long long, std::string>> v;
        for (auto &p : d.second)
            v.push_back({p.second, p.first});
        std::sort(v.rbegin(), v.rend());
        for (size_t i = 0; i < v.size() && i < 60u; ++i)
            std::printf(" %s:%llu", v[i].second.c_str(), v[i].first);
        std::printf("\n");
    }
    return 0;
}
