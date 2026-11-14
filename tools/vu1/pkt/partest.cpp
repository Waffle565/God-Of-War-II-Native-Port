// gow2-nat32 (docs/vu1.md "Optimization 7"): can two consecutive runs of the main program execute at the same time?
// On a recorded VIF1 stream (.vifr) at every MSCAL (the recorded snapshot = the oracle):
//   - the run's footprint F = its input region (the one TOP starts in: [0,246) / [341,587) / [682,928)) + its ITOP header
//     buffer ([itop, itop + 95)); the scratch 928..1023 is per executor (carries nothing, CARRYPOISON);
//   - footprint proof per run: the packet path (vu1pktRunRec) on the snapshot and on the snapshot with every carried qword
//     outside F poisoned (two patterns): same packets, same memory inside F, the poison outside F untouched;
//   - the hazards of a pair (run k-1 on a helper, gap k + run k on the worker): gap k's VIF writes (snapshot k vs the
//     memory after run k-1, changed words) inside F(k-1), F(k) overlapping F(k-1), gap writes into the scratch;
//   - memo potential: runs whose (pc, TOP, ITOP, memory in F) equal an earlier run's.
// usage: partest <in.vifr> [max runs]
#include "runtime/ps2_memory.h"
#include "runtime/ps2_vu1.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <algorithm>
#include <chrono>
#include <map>
#include <memory>
#include <unordered_map>
#include <unordered_set>
#include <vector>

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);
int vu1pktRunRec(int kind, const VU1State &st, const uint8_t *code, const uint8_t *mem, uint8_t *memOut, std::vector<uint8_t> &packets,
                 uint32_t &reason);

namespace
{
    struct Fp
    {
        uint32_t rLo = 0, rHi = 0, hLo = 0, hHi = 0;
        bool ok = false;
        bool in(uint32_t q) const { return (q >= rLo && q < rHi) || (q >= hLo && q < hHi); }
    };
    // the batch sits at TOP + 0 / 341 / 683 by entry (pc 0x00 / 0x18 / 0x30: ps2_vu1_pkt.inl's slot)
    Fp footprint(uint32_t pc, uint32_t top, uint32_t itop)
    {
        Fp f;
        top = (top + (pc == 0x18u ? 341u : pc == 0x30u ? 683u : 0u)) & 0x3FFu, itop &= 0x3FFu;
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
    uint64_t fnv(const uint8_t *p, size_t n, uint64_t h)
    {
        for (size_t i = 0; i < n; ++i)
            h = (h ^ p[i]) * 0x100000001B3ull;
        return h;
    }
    // a qword's place relative to a footprint: 'h'+offset in the header buffer, 'r' in the input region
    int place(const Fp &f, uint32_t q) { return q >= f.hLo && q < f.hHi ? static_cast<int>(q - f.hLo) : q >= f.rLo && q < f.rHi ? 1000 : -1; }
    uint32_t poison(uint32_t word, int pat) { return (0xFFC0DEADu ^ (word * 0x9E3779B1u)) ^ (pat ? 0x00800001u : 0u); }
}

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: partest <in.vifr> [max runs]\n"), 1;
    FILE *f = std::fopen(argv[1], "rb");
    if (!f)
        return 1;
    const long maxRuns = argc > 2 ? std::atol(argv[2]) : 1L << 40;
    uint32_t hdr[4];
    if (std::fread(hdr, 4, 4, f) != 4 || hdr[0] != 0x52464956u)
        return std::fprintf(stderr, "not a VIFR file\n"), 1;
    const uint32_t S = hdr[2], R = hdr[3];
    if (S != sizeof(VU1State) || R != 92u)
        return std::fprintf(stderr, "state size %u\n", S), 1;
    std::vector<uint8_t> payload, pkO, pkA, pkB;
    auto prevSnap = std::make_unique<uint8_t[]>(16384), prevAfter = std::make_unique<uint8_t[]>(16384), mem = std::make_unique<uint8_t[]>(16384), mp = std::make_unique<uint8_t[]>(16384),
         outA = std::make_unique<uint8_t[]>(16384), outB = std::make_unique<uint8_t[]>(16384);
    bool havePrev = false;
    Fp prevF;
    bool prevElig = false;
    int prevKind = -1;
    long run = 0;
    struct K
    {
        unsigned long long runs = 0, rec = 0, fpOk = 0, fpBadPk = 0, fpBadIn = 0, fpBadOut = 0, noFp = 0, memoHit = 0, memoSame = 0;
    };
    std::map<int, K> byKind;
    unsigned long long pairs = 0, pairElig = 0, hzGapInPrev = 0, hzOverlap = 0, hzGapScratch = 0, pairOk = 0;
    unsigned long long vtxAll = 0, vtxDupRun = 0, vtxDupPrev = 0;
    std::unordered_set<uint64_t> prevVtx;
    unsigned long long gapWords = 0, gapScratchWords = 0, hzRaw = 0, hzWar = 0, hzRawRead = 0, pairOk2 = 0;
    std::map<int, unsigned long long> rawAt, warAt, rawReadAt; // place -> pairs
    std::map<int, unsigned long long> overlapBy; // prev kind -> overlaps
    std::unordered_map<uint64_t, uint64_t> memo, memoB;
    std::unordered_set<uint64_t> pkSeen;
    std::unordered_map<uint64_t, uint64_t> memoC;
    unsigned long long memoCHit = 0, memoCBad = 0, memoCBig = 0;
    std::unordered_map<uint64_t, long> pkLastRun;
    unsigned long long distHist[6] = {};
    std::unordered_map<uint64_t, std::vector<uint8_t>> pkInputs; // packets hash -> the first run's batch + header qwords
    unsigned long long memoBHit = 0, memoBSame = 0, pkSame = 0, bigRuns = 0, bigSame = 0;    // key hash -> packets hash
    int shownFp = 0;
    // PAR_TRACE=<file>: one line per run for tools/vu1/pkt/parsim.py: idx kind region hdr ns pkbytes, then per earlier run
    // d = 1..3 its hazard bits (1 gap k writes F(k-d), 2 run k reads a live write of run k-d (poison test), 4 run k writes
    // F(k-d), 8 F overlap)
    FILE *trace = std::getenv("PAR_TRACE") ? std::fopen(std::getenv("PAR_TRACE"), "w") : nullptr;
    struct Hist
    {
        std::unique_ptr<uint8_t[]> snap = std::make_unique<uint8_t[]>(16384), after = std::make_unique<uint8_t[]>(16384);
        Fp F;
        bool valid = false;
    } hh[3];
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
        // oracle
        std::memcpy(mem.get(), data, 16384);
        VU1State so = st;
        int kind = -1;
        const bool okO = vu1natRunFamily(so, mem.get(), code, pkO, kind);
        K &kk = byKind[kind];
        ++kk.runs;
        const Fp F = footprint(st.pc, st.top, st.itop);
        bool elig = false;
        if (!F.ok)
            ++kk.noFp;
        else if (kind >= 0 && kind < 254)
        {
            uint32_t reason = 0;
            const int rA = vu1pktRunRec(kind, st, code, data, outA.get(), pkA, reason);
            if (rA == 1)
            {
                ++kk.rec;
                bool good = true;
                for (int pat = 0; pat < 2 && good; ++pat)
                {
                    std::memcpy(mp.get(), data, 16384);
                    uint32_t *w = reinterpret_cast<uint32_t *>(mp.get());
                    for (uint32_t q = 0; q < 928u; ++q)
                        if (!F.in(q))
                            for (int c = 0; c < 4; ++c)
                                w[q * 4 + c] = poison(q * 4 + c, pat);
                    const int rB = vu1pktRunRec(kind, st, code, mp.get(), outB.get(), pkB, reason);
                    bool badPk = rB != 1 || pkB != pkA, badIn = false, badOut = false;
                    if (rB == 1)
                    {
                        const uint32_t *wo = reinterpret_cast<const uint32_t *>(outB.get());
                        for (uint32_t q = 0; q < 928u; ++q)
                        {
                            if (F.in(q))
                                badIn |= std::memcmp(outA.get() + q * 16, outB.get() + q * 16, 16) != 0;
                            else
                                for (int c = 0; c < 4; ++c)
                                    badOut |= wo[q * 4 + c] != poison(q * 4 + c, pat);
                        }
                    }
                    kk.fpBadPk += badPk, kk.fpBadIn += badIn, kk.fpBadOut += badOut;
                    if ((badPk || badIn || badOut) && shownFp < 8)
                        ++shownFp, std::printf("run %ld kind %d pc %x top %u itop %u: footprint broken (pat %d pk %d in %d out %d)\n", run, kind,
                                               st.pc, st.top, st.itop, pat, badPk, badIn, badOut);
                    good = !(badPk || badIn || badOut);
                }
                if (good)
                {
                    ++kk.fpOk;
                    elig = true;
                    // memo key: pc, TOP, ITOP, the memory in F
                    uint64_t h = 0xcbf29ce484222325ull;
                    const uint32_t key3[3] = {st.pc, st.top & 0x3FFu, st.itop & 0x3FFu};
                    h = fnv(reinterpret_cast<const uint8_t *>(key3), sizeof key3, h);
                    h = fnv(data + F.rLo * 16, (F.rHi - F.rLo) * 16, h);
                    h = fnv(data + F.hLo * 16, (F.hHi - F.hLo) * 16, h);
                    const uint64_t ph = fnv(pkA.data(), pkA.size(), 0xcbf29ce484222325ull);
                    auto it = memo.find(h);
                    if (it != memo.end())
                        ++kk.memoHit, kk.memoSame += it->second == ph;
                    else
                        memo.emplace(h, ph);
                    // looser keys: only the batch's qwords (base .. base + the kicked qwords + 2, and the sphere +244) with the
                    // header buffer; and the upper bound of any memo: the same packets as an earlier run
                    const uint32_t base = (st.top + (st.pc == 0x18u ? 341u : st.pc == 0x30u ? 683u : 0u)) & 0x3FFu;
                    const uint32_t L = std::min<uint32_t>(F.rHi - base, static_cast<uint32_t>(pkA.size() / 16u) + 2u);
                    // (no pc / TOP / ITOP: the same object lands in another slot / header buffer next time; the header's
                    // bookkeeping words 0 / 69 / 79..85 left out)
                    uint64_t h2 = fnv(reinterpret_cast<const uint8_t *>(&kind), sizeof kind, 0xcbf29ce484222325ull);
                    h2 = fnv(data + base * 16, L * 16, h2);
                    if (base + 244u < F.rHi)
                        h2 = fnv(data + (base + 244u) * 16, 16, h2);
                    h2 = fnv(data + (F.hLo + 1u) * 16, 68u * 16, h2);
                    h2 = fnv(data + (F.hLo + 70u) * 16, 9u * 16, h2);
                    h2 = fnv(data + (F.hLo + 86u) * 16, 9u * 16, h2);
                    if (pkA.size() > 256u)
                    {
                        ++bigRuns, bigSame += pkSeen.count(ph) != 0;
                        // PAR_MEMODIFF=<n>: for the first n such runs, the batch / header qwords that differ from the earlier run's
                        static int showD = std::getenv("PAR_MEMODIFF") ? std::atoi(std::getenv("PAR_MEMODIFF")) : 0;
                        auto pi = pkInputs.find(ph);
                        if (pi != pkInputs.end() && showD > 0)
                        {
                            --showD;
                            const std::vector<uint8_t> &o = pi->second;
                            std::printf("run %ld kind %d L %u: same packets as an earlier run; differing input qw (b = batch, h = header):", run, kind, L);
                            for (uint32_t q = 0; q < L && 16u * q + 16u <= o.size() - 95u * 16u; ++q)
                                if (std::memcmp(o.data() + 16 * q, data + (base + q) * 16, 16))
                                {
                                    uint32_t a[4], c[4];
                                    std::memcpy(a, o.data() + 16 * q, 16), std::memcpy(c, data + (base + q) * 16, 16);
                                    std::printf(" b%u[%08x %08x %08x %08x|%08x %08x %08x %08x]", q, a[0], a[1], a[2], a[3], c[0], c[1], c[2], c[3]);
                                }
                            const size_t ho = o.size() - 95u * 16u;
                            for (uint32_t q = 0; q < 95u; ++q)
                                if (std::memcmp(o.data() + ho + 16 * q, data + (F.hLo + q) * 16, 16))
                                    std::printf(" h%u", q);
                            std::printf("\n");
                        }
                        if (pi == pkInputs.end())
                        {
                            std::vector<uint8_t> v(data + base * 16, data + (base + L) * 16);
                            v.insert(v.end(), data + F.hLo * 16, data + F.hHi * 16);
                            pkInputs.emplace(ph, std::move(v));
                        }
                    }
                    // memo on a declared read set: the batch (tags from base up to the EOP one, then L qwords), the sphere,
                    // header 0..15 + 64..94 and per tag its matrix rows 16 + tag.w .. +3 (+4 .. +7 as a second matrix guess)
                    {
                        uint64_t h3 = fnv(reinterpret_cast<const uint8_t *>(&kind), sizeof kind, 0xcbf29ce484222325ull);
                        h3 = fnv(data + base * 16, L * 16, h3);
                        if (base + 244u < F.rHi)
                            h3 = fnv(data + (base + 244u) * 16, 16, h3);
                        h3 = fnv(data + F.hLo * 16, 16u * 16, h3);
                        h3 = fnv(data + (F.hLo + 64u) * 16, 31u * 16, h3);
                        for (uint32_t t = 0; t < 32u && base + t < F.rHi; ++t)
                        {
                            uint32_t tg[4];
                            std::memcpy(tg, data + (base + t) * 16, 16);
                            const uint32_t mo = (16u + (tg[3] & 0xFFFFu)) & 0x3FFu;
                            for (uint32_t r = 0; r < 8u; ++r)
                                if (mo + r < 95u)
                                    h3 = fnv(data + (F.hLo + mo + r) * 16, 16, h3);
                            if (tg[0] & 0x8000u)
                                break;
                        }
                        auto i3 = memoC.find(h3);
                        if (i3 != memoC.end())
                            ++memoCHit, memoCBad += i3->second != ph, memoCBig += pkA.size() > 256u;
                        else
                            memoC.emplace(h3, ph);
                    }
                    auto i2 = memoB.find(h2);
                    if (i2 != memoB.end())
                        ++memoBHit, memoBSame += i2->second == ph;
                    else
                        memoB.emplace(h2, ph);
                    pkSame += !pkSeen.insert(ph).second;
                    if (pkA.size() > 256u)
                    {
                        // distance (runs) to the last run with the same packets, by bucket
                        auto lr = pkLastRun.find(ph);
                        if (lr != pkLastRun.end())
                        {
                            const long d = run - lr->second;
                            ++distHist[d < 8 ? 0 : d < 64 ? 1 : d < 512 ? 2 : d < 1500 ? 3 : d < 2500 ? 4 : 5];
                        }
                        pkLastRun[ph] = run;
                    }
                }
            }
        }
        // the pair (k-1 on the helper, gap k + run k here)
        if (havePrev)
        {
            ++pairs;
            if (prevElig && elig)
            {
                ++pairElig;
                bool gapIn = false, gapScr = false, ov = false;
                for (uint32_t q = 0; q < 1024u; ++q)
                {
                    const bool chg = std::memcmp(prevAfter.get() + q * 16, data + q * 16, 16) != 0;
                    if (!chg)
                        continue;
                    if (q >= 928u)
                    {
                        // scratch: only the two carried .w words matter (CarryK)
                        if ((q == 930u || q == 967u) && std::memcmp(prevAfter.get() + q * 16 + 12, data + q * 16 + 12, 4))
                            gapScr = true, ++gapScratchWords;
                        continue;
                    }
                    ++gapWords;
                    gapIn |= prevF.in(q);
                }
                for (uint32_t q = 0; q < 928u && !ov; ++q)
                    ov = F.in(q) && prevF.in(q);
                // run k-1's own writes (its memory after vs its snapshot) read / written by run k (RAW / WAW), run k's writes
                // into F(k-1) (WAR); and whether run k's result depends on the RAW qwords (poisoned)
                bool raw = false, war = false;
                std::vector<uint32_t> rawQ;
                for (uint32_t q = 0; q < 928u; ++q)
                {
                    const bool w1 = std::memcmp(prevSnap.get() + q * 16, prevAfter.get() + q * 16, 16) != 0;
                    const bool w2 = std::memcmp(data + q * 16, mem.get() + q * 16, 16) != 0;
                    if (w1 && F.in(q))
                        raw = true, rawQ.push_back(q), ++rawAt[place(F, q)];
                    if (w2 && prevF.in(q))
                        war = true, ++warAt[place(prevF, q)];
                }
                hzRaw += raw, hzWar += war;
                if (raw && kind >= 0 && kind < 254)
                {
                    // does run k read them? (poisoned -> different result)
                    std::memcpy(mp.get(), data, 16384);
                    uint32_t *w = reinterpret_cast<uint32_t *>(mp.get());
                    for (uint32_t q : rawQ)
                        for (int c = 0; c < 4; ++c)
                            w[q * 4 + c] = poison(q * 4 + c, 0);
                    uint32_t reason = 0;
                    const int rB = vu1pktRunRec(kind, st, code, mp.get(), outB.get(), pkB, reason);
                    bool dep = rB != 1 || pkB != pkA;
                    for (uint32_t q = 0; q < 928u && !dep; ++q)
                        if (F.in(q) && std::find(rawQ.begin(), rawQ.end(), q) == rawQ.end())
                            dep = std::memcmp(outA.get() + q * 16, outB.get() + q * 16, 16) != 0;
                    hzRawRead += dep;
                    if (dep)
                        for (uint32_t q : rawQ)
                            ++rawReadAt[place(F, q)];
                }
                pairOk2 += !(gapIn || gapScr || raw || war);
                hzGapInPrev += gapIn, hzOverlap += ov, hzGapScratch += gapScr;
                if (ov)
                    ++overlapBy[prevKind];
                pairOk += !(gapIn || ov || gapScr);
            }
        }
        if (trace)
        {
            double ns = -1;
            uint32_t reason = 0;
            if (elig)
                for (int r = 0; r < 5; ++r)
                {
                    const auto t0 = std::chrono::steady_clock::now();
                    vu1pktRunRec(kind, st, code, data, outB.get(), pkB, reason);
                    const double t = std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - t0).count();
                    ns = ns < 0 || t < ns ? t : ns;
                }
            const int reg = !F.ok ? -1 : F.rLo == 0 ? 0 : F.rLo == 341 ? 1 : 2, hb = !F.ok ? -1 : F.hLo == 246 ? 0 : 1;
            std::fprintf(trace, "%ld %d %d %d %.0f %zu", run, elig ? kind : -kind - 2, reg, hb, ns, pkO.size());
            for (int d = 1; d <= 3; ++d)
            {
                const Hist &h = hh[d - 1];
                int bits = 0;
                if (h.valid && elig)
                {
                    std::vector<uint32_t> live;
                    for (uint32_t q = 0; q < 928u; ++q)
                    {
                        const bool inK = F.in(q), inJ = h.F.in(q);
                        if (inK && inJ)
                            bits |= 8;
                        // gap k: snapshot k vs the memory after run k-1 (d = 1) - only the last gap is k's own; for d > 1 the
                        // writes since run k-d (gaps and runs in between) are checked against F(k-d) as the worker would
                        if (inJ && std::memcmp(prevAfter.get() + q * 16, data + q * 16, 16))
                            bits |= 1;
                        if (inJ && std::memcmp(data + q * 16, mem.get() + q * 16, 16))
                            bits |= 4;
                        if (inK && std::memcmp(h.snap.get() + q * 16, h.after.get() + q * 16, 16) &&
                            !std::memcmp(h.after.get() + q * 16, data + q * 16, 16))
                            live.push_back(q);
                    }
                    if (!live.empty())
                    {
                        std::memcpy(mp.get(), data, 16384);
                        uint32_t *w = reinterpret_cast<uint32_t *>(mp.get());
                        for (uint32_t q : live)
                            for (int c = 0; c < 4; ++c)
                                w[q * 4 + c] = poison(q * 4 + c, 0);
                        const int rB = vu1pktRunRec(kind, st, code, mp.get(), outB.get(), pkB, reason);
                        bool dep = rB != 1 || pkB != pkA;
                        for (uint32_t q = 0; q < 928u && !dep; ++q)
                            if (F.in(q) && std::find(live.begin(), live.end(), q) == live.end())
                                dep = std::memcmp(outA.get() + q * 16, outB.get() + q * 16, 16) != 0;
                        bits |= dep ? 2 : 0;
                    }
                }
                std::fprintf(trace, " %d", bits);
            }
            std::fprintf(trace, "\n");
            for (int d = 2; d >= 1; --d)
                std::swap(hh[d], hh[d - 1]);
            std::memcpy(hh[0].snap.get(), data, 16384), std::memcpy(hh[0].after.get(), mem.get(), 16384);
            hh[0].F = F, hh[0].valid = okO && elig;
        }
        std::memcpy(prevAfter.get(), mem.get(), 16384);
        std::memcpy(prevSnap.get(), data, 16384);
        havePrev = okO;
        prevF = F, prevElig = elig, prevKind = kind;
        // vertex records (one GIF loop of a PACKED tag) repeated within the run / equal to one of the previous run's
        {
            std::unordered_map<uint64_t, int> seen;
            const size_t sz = pkO.size();
            for (size_t off = 0; off + 16u <= sz;)
            {
                uint64_t lo;
                std::memcpy(&lo, pkO.data() + off, 8);
                const uint32_t nloop = static_cast<uint32_t>(lo & 0x7FFFu), flg = static_cast<uint32_t>((lo >> 58) & 3u);
                uint32_t nreg = static_cast<uint32_t>((lo >> 60) & 0xFu);
                nreg = nreg ? nreg : 16u;
                const uint32_t n = flg == 0u ? nloop * nreg : flg == 1u ? (nloop * nreg + 1u) / 2u : nloop;
                if (flg == 0u && nloop > 1u && off + 16u * (1u + n) <= sz)
                    for (uint32_t v = 0; v < nloop; ++v)
                    {
                        const uint64_t h = fnv(pkO.data() + off + 16u + 16u * nreg * v, 16u * nreg, 0xcbf29ce484222325ull);
                        ++vtxAll;
                        if (seen[h]++)
                            ++vtxDupRun;
                        else if (prevVtx.count(h))
                            ++vtxDupPrev;
                    }
                off += 16u * (1u + n);
            }
            prevVtx.clear();
            for (auto &e : seen)
                prevVtx.insert(e.first);
        }
        if (++run >= maxRuns)
            break;
    }
    unsigned long long all = 0, el = 0, mh = 0, ms = 0;
    std::printf("runs %ld\nby kind: runs / packet path (rec) / footprint ok / broken pk in out / no footprint / memo hits (same packets)\n", run);
    for (auto &k : byKind)
    {
        const K &x = k.second;
        all += x.runs, el += x.fpOk, mh += x.memoHit, ms += x.memoSame;
        std::printf("  kind %3d: %6llu %6llu %6llu  %llu %llu %llu  %llu  %llu (%llu)\n", k.first, x.runs, x.rec, x.fpOk, x.fpBadPk, x.fpBadIn,
                    x.fpBadOut, x.noFp, x.memoHit, x.memoSame);
    }
    std::printf("memo on the batch qwords + header: hits %llu (same packets %llu); runs whose packets equal an earlier run's %llu; runs > 256 B %llu, equal to an earlier run's %llu\n", memoBHit, memoBSame, pkSame,
                bigRuns, bigSame);
    std::printf("distance to the last run with the same packets (> 256 B): <8 %llu, <64 %llu, <512 %llu, <1500 %llu, <2500 %llu, more %llu\n",
                distHist[0], distHist[1], distHist[2], distHist[3], distHist[4], distHist[5]);
    std::printf("memo on the declared read set: hits %llu (packets differ %llu), of them > 256 B %llu\n", memoCHit, memoCBad, memoCBig);
    std::printf("eligible (footprint proven) %llu / %llu runs; memo hits %llu (same packets %llu)\n", el, all, mh, ms);
    std::printf("pairs %llu, both eligible %llu: gap writes in F(k-1) %llu, F overlap %llu, gap writes CarryK %llu -> pairs free of hazards %llu\n",
                pairs, pairElig, hzGapInPrev, hzOverlap, hzGapScratch, pairOk);
    std::printf("gap words changed (carried) %llu, CarryK %llu; overlaps by previous kind:", gapWords, gapScratchWords);
    for (auto &o : overlapBy)
        std::printf(" %d:%llu", o.first, o.second);
    std::printf("\n");
    std::printf("RAW (run k-1 wrote, in F(k)) %llu pairs, of them run k's result depends on them %llu; WAR (run k writes in F(k-1)) %llu; "
                "pairs with no gap / RAW / WAR hazard %llu\n", hzRaw, hzRawRead, hzWar, pairOk2);
    auto hist = [](const char *t, std::map<int, unsigned long long> &m) {
        std::printf("%s (hdr offset / 1000 region: pairs):", t);
        for (auto &o : m)
            std::printf(" %d:%llu", o.first, o.second);
        std::printf("\n");
    };
    hist("RAW at", rawAt), hist("RAW read at", rawReadAt), hist("WAR at", warAt);
    std::printf("vertex records %llu: repeated within the run %llu, equal to one of the previous run's %llu\n", vtxAll, vtxDupRun, vtxDupPrev);
    return 0;
}
