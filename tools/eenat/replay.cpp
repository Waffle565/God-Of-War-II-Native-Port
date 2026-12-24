// eenat-L00 (2026-12-24): the CPU-only check harness of one lot (port/eenat/INTERFACE.md s. 7). Built by
// port/eenat/harness.sh from the lot file, port/eenat/dry.h and the lot's plain generated functions (gen_all.py's
// eenat_all.inc, sections REAL / DRY / HARNESS). No runtime, no window, no GPU.
// usage: replay_<lot>.exe [--replay <cap file>...] [--fuzz N] [--fuzz-nan] [--fn 13BEF8] [--min 50] [--min-body 25] [--resume-max 64] [--seed S]
//        [--selfcap <file> N]
//   --min-body P: with --replay, FAIL a function whose replayed plain runs reach < P % of its resume points (static list
//   from gen_all: every resume PC = checkpoint resumes + call fall-throughs, plus every dispatch without a fall-through;
//   early-exit-only captures cannot count as verified). A function without resume points (leaf) passes on entry
//   coverage: at least one replayed record (eenat-L00b; was: call sites only)
#define EENAT_HARNESS 1
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <set>
#include <vector>
#include <stdexcept>
#include "ps2_runtime_macros.h"
#include "ps2_runtime.h"
#include <ps2_recompiled_functions.h>
#include <ps2_recompiled_stubs.h>
#include "ps2_syscalls.h"
#include "ps2_stubs.h"
#include "eenat_dry.h"

#define EENAT_ALL_REAL
#include "eenat_all.inc"
#undef EENAT_ALL_REAL

// ---- the plain functions against the dry environment (as gow2_ee_native.cpp's DRY section) ----------------------
#undef READ8
#undef READ16
#undef READ32
#undef READ64
#undef READ128
#undef WRITE8
#undef WRITE16
#undef WRITE32
#undef WRITE64
#undef WRITE128
#undef FAST_READ8
#undef FAST_READ16
#undef FAST_READ32
#undef FAST_READ64
#undef FAST_READ128
#undef FAST_WRITE8
#undef FAST_WRITE16
#undef FAST_WRITE32
#undef FAST_WRITE64
#undef FAST_WRITE128
#define READ8(a) ee1::dryLoad<uint8_t>(rdram, (uint32_t)(a))
#define READ16(a) ee1::dryLoad<uint16_t>(rdram, (uint32_t)(a))
#define READ32(a) ee1::dryLoad<uint32_t>(rdram, (uint32_t)(a))
#define READ64(a) ee1::dryLoad<uint64_t>(rdram, (uint32_t)(a))
#define READ128(a) ee1::dryLoad<__m128i>(rdram, (uint32_t)(a) & ~0xFu)
#define WRITE8(a, v) ee1::dryStore<uint8_t>((uint32_t)(a), (uint8_t)(v))
#define WRITE16(a, v) ee1::dryStore<uint16_t>((uint32_t)(a), (uint16_t)(v))
#define WRITE32(a, v) ee1::dryStore<uint32_t>((uint32_t)(a), (uint32_t)(v))
#define WRITE64(a, v) ee1::dryStore<uint64_t>((uint32_t)(a), (uint64_t)(v))
#define WRITE128(a, v) ee1::dryStore<__m128i>((uint32_t)(a) & ~0xFu, (v))
#define FAST_READ8(a) READ8(a)
#define FAST_READ16(a) READ16(a)
#define FAST_READ32(a) READ32(a)
#define FAST_READ64(a) READ64(a)
#define FAST_READ128(a) READ128(a)
#define FAST_WRITE8(a, v) WRITE8(a, v)
#define FAST_WRITE16(a, v) WRITE16(a, v)
#define FAST_WRITE32(a, v) WRITE32(a, v)
#define FAST_WRITE64(a, v) WRITE64(a, v)
#define FAST_WRITE128(a, v) WRITE128(a, v)
#define PS2Runtime ee1::DryRuntime
#define EENAT_ALL_DRY
#include "eenat_all.inc"
#undef EENAT_ALL_DRY
#undef PS2Runtime

#define EENAT_ALL_HARNESS
#include "eenat_all.inc"
#undef EENAT_ALL_HARNESS

// what the headers declare and the plain code may touch, without the runtime library
bool g_ps2EeVuAccOn = false;

namespace
{
    using ee1::DryLog;
    constexpr uint32_t kRam = PS2_RAM_SIZE;
    uint8_t *g_ram = nullptr;          // guest RAM image (captured bytes, or the fuzz fill)
    std::vector<uint8_t> g_known;      // 1 bit per RAM / scratchpad byte: captured
    uint8_t g_spr[PS2_SCRATCHPAD_SIZE];
    std::vector<uint8_t> g_sprKnown(PS2_SCRATCHPAD_SIZE / 8);
    bool g_fuzz = false;
    uint64_t g_uncov = 0; uint32_t g_uncovAddr = 0; const char *g_uncovWho = "native"; uint32_t g_resumePc = 0;

    // EE hardware registers (timers: env.hwread, dry.h dryHwRead): the captured 4-byte values of the current record
    std::vector<std::pair<uint32_t, uint32_t>> g_hw;
    bool isHw(uint32_t addr) { const uint32_t p = addr & 0x1FFFFFFFu; return p >= 0x10000000u && p < 0x10010000u; }
    bool hwSrc(uint32_t addr, uint32_t &v)
    {
        if (g_fuzz) { uint64_t x = (addr * 0x9E3779B97F4A7C15ull) ^ 0x5851F42D4C957F2Dull; x ^= x >> 29; v = (uint32_t)x & 0xFFFFu; return true; }
        for (const auto &h : g_hw) if (h.first == addr) { v = h.second; return true; }
        return false; // not captured (an older capture): the dry run skips
    }
    bool known(uint32_t addr)
    {
        if (g_fuzz) return true;
        if (isHw(addr)) return true; // only reached through hwSrc, which had the value
        if (addr < kRam) return (g_known[addr >> 3] >> (addr & 7)) & 1;
        const uint32_t off = (addr & 0x7FFFFFFFu) - PS2_SCRATCHPAD_BASE;
        return off < PS2_SCRATCHPAD_SIZE && ((g_sprKnown[off >> 3] >> (off & 7)) & 1);
    }
    void coverObs(uint32_t addr, uint32_t size, const uint8_t *)
    {
        for (uint32_t b = 0; b < size; ++b)
            if (!known(addr + b)) { if (!g_uncov) g_uncovAddr = addr + b; ++g_uncov; return; }
    }

    struct Res { const char *what = nullptr; int idx = -1; };
    Res compareRuns(const R5900Context &a, const R5900Context &b)
    {
        const DryLog &A = ee1::g_dryA, &B = ee1::g_dryB;
        Res r;
        if (A.nw != B.nw) r.what = "write count";
        else for (int i = 0; i < A.nw && !r.what; ++i)
            if (A.w[i].addr != B.w[i].addr || A.w[i].size != B.w[i].size || std::memcmp(A.w[i].data, B.w[i].data, 16) != 0) { r.what = "write"; r.idx = i; }
        if (!r.what && A.nc != B.nc) r.what = "call count";
        else for (int i = 0; i < A.nc && !r.what; ++i)
            if (std::memcmp(&A.c[i], &B.c[i], sizeof(ee1::DryCall)) != 0) { r.what = "call state"; r.idx = i; }
        if (!r.what && (A.nchk != B.nchk || (A.nchk && std::memcmp(A.chk.data(), B.chk.data(), sizeof(uint32_t) * A.nchk) != 0))) r.what = "checkpoints";
        // eenat-PERF rule (c): branch_pc is read only while in_delay_slot is set (raiseCop0Exception); outside a delay
        // slot it is dead state, which the lazy native code does not keep -> compared only when in_delay_slot is
        R5900Context na = a;
        if (!a.in_delay_slot && !b.in_delay_slot) na.branch_pc = b.branch_pc;
        if (!r.what && std::memcmp(&na, &b, sizeof(R5900Context)) != 0)
        {
            r.what = "context";
            const uint8_t *pa = reinterpret_cast<const uint8_t *>(&na), *pb = reinterpret_cast<const uint8_t *>(&b);
            for (size_t i = 0; i < sizeof(R5900Context); ++i) if (pa[i] != pb[i]) { r.idx = (int)i; break; }
        }
        return r;
    }

    struct FnStat { std::set<uint32_t> sites; int maxEv = 0; uint64_t capconflict = 0; uint64_t entries = 0, replayed = 0, resumes = 0, mism = 0, uncov = 0, skipped = 0, capincons = 0, fuzz = 0, fuzzMism = 0, fuzzSkip = 0; int printed = 0; };

    // one full test from `in`: native-dry vs plain-dry; with stopAt >= 0 both stop at that event and are resumed
    // (call: at its fall-through; checkpoint: at the pc the code stored), in the same overlay, to the end.
    // returns 0 ok, 1 mismatch, 2 skipped, 3 uncovered, 4 capture inconsistent, 5 no such stop
    int runOne(const eenat::HFn &f, const R5900Context &in, int stopAt, Res &res, int &events)
    {
        static R5900Context a, b;
        a = in; b = in;
        g_uncov = 0; g_uncovWho = "native";
        ee1::dryHwBegin();
        ee1::g_dryObs = coverObs;
        ee1::g_dry = &ee1::g_dryB; ee1::g_dryB.reset(); ee1::g_dryB.stopAt = stopAt;
        ee1::g_dryChkPcs.clear(); ee1::g_dryChkCtx = stopAt < 0 ? &b : nullptr; // body coverage: the full plain run only
        { ee1::DryRuntime dr; f.plain(g_ram, &b, &dr); }
        ee1::g_dryChkCtx = nullptr;
        const uint64_t plainUncov = g_uncov; g_uncov = 0;
        ee1::g_dry = &ee1::g_dryA; ee1::g_dryA.reset(); ee1::g_dryA.stopAt = stopAt;
        f.nat(g_ram, &a);
        if (stopAt >= 0)
        {
            if (!ee1::g_dryB.stopped) { ee1::g_dry = nullptr; ee1::g_dryObs = nullptr; return 5; }
            // resume both, each from its own state (identical when exact)
            for (int k = 0; k < 2; ++k)
            {
                DryLog &L = k ? ee1::g_dryB : ee1::g_dryA;
                R5900Context &c = k ? b : a;
                if (!L.stopped) continue;
                // a call resumes at its fall-through; a dispatch without one (IndirectJump / tail jump) only when its
                // target is one of the function's own entry / resume PCs (a jump table), else the function's work ended
                // there and nothing runs on (was: re-entered at pc 0, eenat-L00b)
                if (L.lastWasCall)
                {
                    const ee1::DryCall &dc = L.c[L.nc - 1];
                    bool own = dc.fall != 0u;
                    for (int q = 0; !own && q < f.npcs; ++q) own = f.pcs[q] == dc.target;
                    if (!own) { L.stopAt = -1; L.stopped = false; continue; }
                    c.pc = dc.fall ? dc.fall : dc.target;
                }
                if (k) g_resumePc = c.pc;
                L.stopAt = -1; L.stopped = false;
                ee1::g_dry = &L;
                if (k) { const uint64_t u0 = g_uncov; ee1::g_dryObs = coverObs; ee1::DryRuntime dr; f.plain(g_ram, &c, &dr); if (g_uncov && !u0) g_uncovWho = "plain"; }
                else f.nat(g_ram, &c);
            }
        }
        ee1::g_dry = nullptr; ee1::g_dryObs = nullptr;
        events = ee1::g_dryB.nev;
        if (plainUncov) return 4;
        if (ee1::g_dryA.skip || ee1::g_dryB.skip) return 2;
        if (g_uncov) return 3; // first: a native that read bytes outside the capture computed on zeros
        res = compareRuns(a, b);
        if (res.what) return 1;
        return 0;
    }

    void report(const eenat::HFn &f, FnStat &s, const char *kind, const Res &r, const R5900Context &in, uint64_t call, int stopAt)
    {
        if (s.printed++ >= 10) return;
        std::printf("[eenat] MISMATCH %s 0x%06X %s: %s idx=%d stop=%d call=%llu (native writes %d calls %d checks %d / plain %d %d %d) a0=%08x a1=%08x sp=%08x\n",
                    f.lot, f.entry, kind, r.what ? r.what : "?", r.idx, stopAt, (unsigned long long)call,
                    ee1::g_dryA.nw, ee1::g_dryA.nc, ee1::g_dryA.nchk, ee1::g_dryB.nw, ee1::g_dryB.nc, ee1::g_dryB.nchk,
                    (unsigned)GPR_U32((&in), 4), (unsigned)GPR_U32((&in), 5), (unsigned)GPR_U32((&in), 29));
    }

    void testEntry(const eenat::HFn &f, FnStat &s, const R5900Context &in, uint64_t call, int resumeMax)
    {
        Res r; int events = 0;
        const int rc = runOne(f, in, -1, r, events);
        if (rc == 2) { ++s.skipped; return; }
        if (rc == 4) { ++s.capincons; return; }
        ++s.replayed;
        // body coverage: the resume points the plain run of this record reached (real data only: replay, not fuzz):
        // a call by its fall-through (a jump without one by its source), a checkpoint by the resume pc it stored
        for (int i = 0; i < ee1::g_dryB.nc; ++i) s.sites.insert(ee1::g_dryB.c[i].fall ? ee1::g_dryB.c[i].fall : ee1::g_dryB.c[i].source);
        for (uint32_t pc : ee1::g_dryChkPcs) s.sites.insert(pc);
        if (events > s.maxEv) s.maxEv = events;
        if (rc == 1) { ++s.mism; report(f, s, "entry", r, in, call, -1); return; }
        if (rc == 3) { ++s.uncov; if (s.printed++ < 10) std::printf("[eenat] UNCOVERED %s 0x%06X call=%llu first byte 0x%08X\n", f.lot, f.entry, (unsigned long long)call, g_uncovAddr); return; }
        for (int k = 0; k < events && k < resumeMax; ++k)
        {
            Res rr; int ev2 = 0;
            const int rk = runOne(f, in, k, rr, ev2);
            if (rk == 2 || rk == 5) continue;
            ++s.resumes;
            if (rk == 1) { ++s.mism; report(f, s, "resume", rr, in, call, k); return; }
            if (rk == 3) { ++s.uncov; if (s.printed++ < 10) std::printf("[eenat] UNCOVERED %s 0x%06X resume stop=%d at 0x%06X call=%llu first byte 0x%08X (%s)\n", f.lot, f.entry, k, g_resumePc, (unsigned long long)call, g_uncovAddr, g_uncovWho); return; }
        }
    }

    uint64_t g_rng = 0x9E3779B97F4A7C15ull;
    bool g_fuzzNan = false; // --fuzz-nan: NaN / Inf bit patterns allowed in fuzzed floats and memory (default: excluded)
    uint64_t rnd() { g_rng ^= g_rng << 13; g_rng ^= g_rng >> 7; g_rng ^= g_rng << 17; return g_rng; }
    float rndFloat()
    {
        static const float sp[] = {0.0f, -0.0f, 1.0f, -1.0f, 0.5f, 1e-38f, 3.4e38f, -3.4e38f, 1e-20f};
        float v;
        if (rnd() % 4 == 0) v = sp[rnd() % (sizeof(sp) / sizeof(sp[0]))];
        else
        {
            uint32_t b = (uint32_t)rnd();
            if (rnd() % 2) b = (b & 0x807FFFFFu) | ((uint32_t)(100 + rnd() % 56) << 23); // |v| ~ 1e-8 .. 1e8
            if (!g_fuzzNan && ((b >> 23) & 0xFFu) == 0xFFu) b ^= 0x00800000u;
            std::memcpy(&v, &b, 4);
        }
        return v;
    }
    void fuzzFill()
    {
        // words: half of them RAM addresses (16-byte aligned), so pointer chains stay inside RAM; the rest raw hash bits
        for (uint32_t i = 0; i < kRam; i += 4)
        {
            uint64_t h = (uint64_t)(i + 1) * 0x9E3779B97F4A7C15ull; h ^= h >> 29; h *= 0xBF58476D1CE4E5B9ull; h ^= h >> 32;
            uint32_t w = (h & 1) ? (uint32_t)((h >> 8) % (kRam - 0x10000)) & ~0xFu : (uint32_t)(h >> 16);
            if (!g_fuzzNan && ((w >> 23) & 0xFFu) == 0xFFu) w ^= 0x00800000u; // no NaN / Inf bit patterns (default)
            std::memcpy(g_ram + i, &w, 4);
        }
        for (uint32_t i = 0; i < PS2_SCRATCHPAD_SIZE; i += 4)
        {
            uint64_t h = (uint64_t)(i + kRam) * 0x9E3779B97F4A7C15ull; h ^= h >> 31;
            uint32_t w = (uint32_t)(h >> 16);
            if (!g_fuzzNan && ((w >> 23) & 0xFFu) == 0xFFu) w ^= 0x00800000u;
            std::memcpy(g_spr + i, &w, 4);
        }
    }
    void fuzzCtx(R5900Context &c, const R5900Context &tmpl, uint32_t entry)
    {
        c = tmpl;
        for (int r = 1; r < 32; ++r)
        {
            uint64_t v; const uint64_t k = rnd() % 8;
            static const uint64_t am[3] = {~0xFull, ~0x7ull, ~0x3ull}; // RAM pointers 16-, 8- or 4-byte aligned
            if (k < 4) v = (uint64_t)(int64_t)(int32_t)((rnd() % (kRam - 0x10000)) & am[rnd() % 3]);
            else if (k < 5) v = (uint64_t)(int64_t)(int32_t)(PS2_SCRATCHPAD_BASE + ((rnd() % PS2_SCRATCHPAD_SIZE) & ~0xFull));
            else if (k < 7) v = (uint64_t)(int64_t)(int32_t)(int16_t)rnd();                                // small
            else v = rnd();
            uint64_t hi = (rnd() & 1) ? rnd() : 0;
            if (!g_fuzzNan) // the 128-bit GPRs carry vectors too (0x170460 takes floats there): no exponent-0xFF word
                for (uint64_t *q : {&v, &hi})
                    for (int s = 0; s < 64; s += 32)
                        if (((*q >> (s + 23)) & 0xFFu) == 0xFFu) *q ^= 0x00800000ull << s;
            std::memcpy(reinterpret_cast<unsigned char *>(&c.r[r]), &v, 8);
            std::memcpy(reinterpret_cast<unsigned char *>(&c.r[r]) + 8, &hi, 8);
        }
        { uint64_t sp = (uint64_t)(int64_t)(int32_t)(0x01F00000u + ((rnd() % 0xF0000u) & ~0xFu)); std::memcpy(&c.r[29], &sp, 8); }
        for (int i = 0; i < 32; ++i) c.f[i] = rndFloat();
        // VU0: vf1..vf31 (vf0 = 0,0,0,1 as on the PS2), ACC, Q / P / I, R
        for (int i = 0; i < 32; ++i)
        {
            float v[4] = {rndFloat(), rndFloat(), rndFloat(), rndFloat()};
            if (i == 0) { v[0] = v[1] = v[2] = 0.0f; v[3] = 1.0f; }
            std::memcpy(&c.vu0_vf[i], v, 16);
        }
        { float v[4] = {rndFloat(), rndFloat(), rndFloat(), rndFloat()}; std::memcpy(&c.vu0_acc, v, 16); }
        c.vu0_q = rndFloat(); c.vu0_p = rndFloat(); c.vu0_i = rndFloat();
        for (int i = 1; i < 16; ++i) c.vi[i] = (uint16_t)rnd();
        c.pc = entry;
    }

    bool readAll(std::FILE *f, void *p, size_t n) { return std::fread(p, 1, n, f) == n; }
}

int main(int argc, char **argv)
{
    std::string selfcap; uint64_t selfcapN = 0;
    std::vector<std::string> caps; uint64_t fuzzN = 0; uint32_t only = 0; uint64_t minRep = 50; int resumeMax = 64; int minBody = 25;
    for (int i = 1; i < argc; ++i)
    {
        const std::string a = argv[i];
        if (a == "--replay") { while (i + 1 < argc && argv[i + 1][0] != '-') caps.push_back(argv[++i]); }
        else if (a == "--fuzz" && i + 1 < argc) fuzzN = std::strtoull(argv[++i], nullptr, 10);
        else if (a == "--fn" && i + 1 < argc) only = (uint32_t)std::strtoul(argv[++i], nullptr, 16);
        else if (a == "--fuzz-nan") g_fuzzNan = true;
        else if (a == "--fuzz-nonan") g_fuzzNan = false;
        else if (a == "--min-body" && i + 1 < argc) minBody = std::atoi(argv[++i]);
        else if (a == "--min" && i + 1 < argc) minRep = std::strtoull(argv[++i], nullptr, 10);
        else if (a == "--resume-max" && i + 1 < argc) resumeMax = std::atoi(argv[++i]);
        else if (a == "--seed" && i + 1 < argc) g_rng = std::strtoull(argv[++i], nullptr, 10) | 1u;
        else if (a == "--selfcap" && i + 2 < argc) { selfcap = argv[++i]; selfcapN = std::strtoull(argv[++i], nullptr, 10); }
        else { std::printf("unknown argument %s\n", a.c_str()); return 2; }
    }
    const char *lot = eenat::kHFns ? eenat::g_hfns[0].lot : "none";
    if (eenat::kHFns == 0) { std::printf("HARNESS FAIL %s no native functions in the table\n", lot); return 1; }
    g_ram = static_cast<uint8_t *>(std::calloc(kRam, 1));
    g_known.assign(kRam / 8, 0);
    ee1::g_drySpr = g_spr;
    ee1::g_dryHwSrc = hwSrc;
    std::vector<FnStat> st(eenat::kHFns);
    auto findFn = [&](uint32_t e) { for (int i = 0; i < eenat::kHFns; ++i) if (eenat::g_hfns[i].entry == e && (!only || only == e)) return i; return -1; };

    // ---- --selfcap <file> N: write N fuzz entries per function as capture records (the game's format, glue.h), each
    // with the bytes its plain dry run read: tests the replay / resume / coverage path without a game run ------------
    if (!selfcap.empty())
    {
        g_fuzz = true; fuzzFill(); DryLog::capW = 4096; DryLog::capC = 1024; DryLog::capK = 8192; // selfcap: fuzzed inputs, small caps
        std::FILE *o = std::fopen(selfcap.c_str(), "wb");
        if (!o) { std::printf("HARNESS FAIL %s cannot write %s\n", lot, selfcap.c_str()); return 1; }
        alignas(16) static R5900Context tmpl; std::memset(&tmpl, 0, sizeof(tmpl));
        static std::vector<uint8_t> rec;
        uint64_t nrec = 0;
        for (int fi = 0; fi < eenat::kHFns; ++fi)
            for (uint64_t n = 0, w = 0; w < selfcapN && n < selfcapN * 100; ++n)
            {
                alignas(16) static R5900Context in, b;
                fuzzCtx(in, tmpl, eenat::g_hfns[fi].entry);
                b = in; rec.clear(); uint32_t nreads = 0;
                ee1::g_dryObs = [](uint32_t addr, uint32_t size, const uint8_t *base) {
                    const size_t q = rec.size(); rec.resize(q + 8 + size);
                    std::memcpy(&rec[q], &addr, 4); std::memcpy(&rec[q + 4], &size, 4); std::memcpy(&rec[q + 8], base, size); };
                ee1::g_dry = &ee1::g_dryB; ee1::g_dryB.reset(); ee1::dryHwBegin();
                { ee1::DryRuntime dr; eenat::g_hfns[fi].plain(g_ram, &b, &dr); }
                ee1::g_dryObs = nullptr; ee1::g_dry = nullptr;
                if (ee1::g_dryB.skip) continue;
                for (size_t q = 0; q + 8 <= rec.size(); ++nreads) { uint32_t sz; std::memcpy(&sz, &rec[q + 4], 4); q += 8 + sz; }
                const uint32_t hdr[4] = {0x31434E45u, eenat::g_hfns[fi].entry, (uint32_t)sizeof(R5900Context), nreads};
                const uint32_t rb[2] = {(uint32_t)rec.size(), 0u};
                std::fwrite(hdr, 4, 4, o); std::fwrite(&n, 8, 1, o); std::fwrite(rb, 4, 2, o);
                std::fwrite(&in, sizeof(in), 1, o); std::fwrite(rec.data(), 1, rec.size(), o);
                ++w; ++nrec;
            }
        std::fclose(o);
        std::printf("[eenat] selfcap %s: %llu records\n", selfcap.c_str(), (unsigned long long)nrec);
        std::memset(g_ram, 0, kRam); std::memset(g_spr, 0, sizeof(g_spr)); g_fuzz = false;
        DryLog::capW = DryLog::kWrites; DryLog::capC = DryLog::kCalls; DryLog::capK = DryLog::kChecks;
    }

    // ---- replay of captured entries --------------------------------------------------------------------------
    std::vector<uint32_t> touched;
    for (const std::string &p : caps)
    {
        std::FILE *f = std::fopen(p.c_str(), "rb");
        if (!f) { std::printf("HARNESS FAIL %s cannot open %s\n", lot, p.c_str()); return 1; }
        std::vector<uint8_t> reads;
        for (;;)
        {
            uint32_t hdr[4]; uint64_t call; uint32_t rb[2];
            if (!readAll(f, hdr, 16)) break;
            if (hdr[0] != 0x31434E45u || !readAll(f, &call, 8) || !readAll(f, rb, 8)) { std::printf("HARNESS FAIL %s bad record in %s\n", lot, p.c_str()); return 1; }
            if (hdr[2] != sizeof(R5900Context)) { std::printf("HARNESS FAIL %s context size %u != %u (%s)\n", lot, hdr[2], (unsigned)sizeof(R5900Context), p.c_str()); return 1; }
            alignas(16) static R5900Context in;
            reads.resize(rb[0]);
            if (!readAll(f, &in, sizeof(in)) || !readAll(f, reads.data(), reads.size())) break;
            const int fi = findFn(hdr[1]);
            if (fi < 0) continue;
            for (uint32_t a : touched)
            {
                if (a < kRam) { g_ram[a] = 0; g_known[a >> 3] &= (uint8_t)~(1u << (a & 7)); }
                else { const uint32_t off = (a & 0x7FFFFFFFu) - PS2_SCRATCHPAD_BASE; g_spr[off] = 0; g_sprKnown[off >> 3] &= (uint8_t)~(1u << (off & 7)); }
            }
            touched.clear(); g_hw.clear();
            bool conflict = false;
            for (size_t o = 0; o + 8 <= reads.size();)
            {
                uint32_t addr, size; std::memcpy(&addr, &reads[o], 4); std::memcpy(&size, &reads[o + 4], 4); o += 8;
                if (isHw(addr) && size == 4u)
                {
                    uint32_t v; std::memcpy(&v, &reads[o], 4); bool seen = false;
                    for (const auto &h : g_hw) if (h.first == addr) { seen = true; if (h.second != v) conflict = true; }
                    if (!seen) g_hw.push_back({addr, v});
                    o += size; continue;
                }
                for (uint32_t b = 0; b < size; ++b)
                {
                    const uint32_t x = addr + b;
                    if (x < kRam)
                    {
                        // the same byte read twice with different values: RAM changed under the capture's dry run
                        // (another thread / DMA); the record is not replayable as one snapshot
                        if ((g_known[x >> 3] >> (x & 7) & 1u) && g_ram[x] != reads[o + b]) conflict = true;
                        g_ram[x] = reads[o + b]; g_known[x >> 3] |= (uint8_t)(1u << (x & 7));
                    }
                    else { const uint32_t off = (x & 0x7FFFFFFFu) - PS2_SCRATCHPAD_BASE; if (off >= PS2_SCRATCHPAD_SIZE) continue; g_spr[off] = reads[o + b]; g_sprKnown[off >> 3] |= (uint8_t)(1u << (off & 7)); }
                    touched.push_back(x);
                }
                o += size;
            }
            ++st[fi].entries;
            if (conflict) { ++st[fi].capconflict; continue; }
            testEntry(eenat::g_hfns[fi], st[fi], in, call, resumeMax);
        }
        std::fclose(f);
    }

    // ---- fuzz --------------------------------------------------------------------------------------------------
    if (fuzzN)
    {
        g_fuzz = true; fuzzFill();
        // fuzz cases: the old small caps (random data can loop to the cap; a capped case is "fuzzskip", not a result)
        DryLog::capW = 4096; DryLog::capC = 1024; DryLog::capK = 8192;
        alignas(16) static R5900Context tmpl; std::memset(&tmpl, 0, sizeof(tmpl));
        for (int fi = 0; fi < eenat::kHFns; ++fi)
        {
            const eenat::HFn &f = eenat::g_hfns[fi];
            if (only && only != f.entry) continue;
            for (uint64_t n = 0; n < fuzzN; ++n)
            {
                alignas(16) static R5900Context in;
                fuzzCtx(in, tmpl, f.entry);
                // resume PCs too: every 8th case enters at one of them
                if (f.npcs > 1 && (n & 7) == 7) in.pc = f.pcs[1 + rnd() % (f.npcs - 1)];
                Res r; int ev = 0;
                const int rc = runOne(f, in, -1, r, ev);
                if (rc == 2) { ++st[fi].fuzzSkip; continue; }
                ++st[fi].fuzz;
                if (rc == 1) { ++st[fi].fuzzMism; report(f, st[fi], in.pc == f.entry ? "fuzz" : "fuzz-resume", r, in, n, -1); }
            }
        }
    }

    // ---- verdict -----------------------------------------------------------------------------------------------
    bool pass = true; std::string why;
    for (int fi = 0; fi < eenat::kHFns; ++fi)
    {
        const eenat::HFn &f = eenat::g_hfns[fi]; const FnStat &s = st[fi];
        if (only && only != f.entry) continue;
        std::printf("[eenat] %s 0x%06X entries=%llu replayed=%llu resumes=%llu mismatches=%llu uncovered=%llu skipped=%llu capinconsistent=%llu fuzz=%llu/%llu fuzzskip=%llu\n",
                    f.lot, f.entry, (unsigned long long)s.entries, (unsigned long long)s.replayed, (unsigned long long)s.resumes,
                    (unsigned long long)s.mism, (unsigned long long)s.uncov, (unsigned long long)s.skipped, (unsigned long long)s.capincons,
                    (unsigned long long)s.fuzz, (unsigned long long)s.fuzzMism, (unsigned long long)s.fuzzSkip);
        int hit = 0;
        for (int k = 0; k < f.nsites; ++k) hit += s.sites.count(f.sites[k]) ? 1 : 0;
        if (!caps.empty())
        {
            if (f.nsites)
                std::printf("[eenat] %s 0x%06X body: resume points reached %d / %d (%d%%), max events per record %d\n", f.lot, f.entry, hit,
                            f.nsites, hit * 100 / f.nsites, s.maxEv);
            else
                std::printf("[eenat] %s 0x%06X body: leaf (no resume points), entry coverage %s\n", f.lot, f.entry, s.replayed ? "yes" : "NO");
        }
        char b[96];
        if (!caps.empty() && s.replayed && f.nsites && hit * 100 < minBody * f.nsites)
        { pass = false; std::snprintf(b, sizeof(b), " 0x%06X body %d/%d points<%d%%", f.entry, hit, f.nsites, minBody); why += b; }
        if (!caps.empty() && minBody > 0 && !f.nsites && !s.replayed)
        { pass = false; std::snprintf(b, sizeof(b), " 0x%06X leaf not entered", f.entry); why += b; }
        if (s.mism || s.fuzzMism) { pass = false; std::snprintf(b, sizeof(b), " 0x%06X mismatches", f.entry); why += b; }
        // capinconsistent / capconflict: the PLAIN oracle could not replay the record (its reads are not one snapshot):
        // unusable evidence, neither pass nor fail; counted, and --min / --min-body still need enough good records
        if (s.capconflict || s.capincons)
            std::printf("[eenat] %s 0x%06X unusable records: %llu conflicting reads, %llu plain-uncovered\n", f.lot, f.entry,
                        (unsigned long long)s.capconflict, (unsigned long long)s.capincons);
        if (s.uncov) { pass = false; std::snprintf(b, sizeof(b), " 0x%06X uncovered", f.entry); why += b; }
        if (!caps.empty() && s.replayed < minRep) { pass = false; std::snprintf(b, sizeof(b), " 0x%06X replayed<%llu", f.entry, (unsigned long long)minRep); why += b; }
        if (caps.empty() && fuzzN && s.fuzz == 0) { pass = false; std::snprintf(b, sizeof(b), " 0x%06X no fuzz case ran", f.entry); why += b; }
    }
    if (caps.empty() && !fuzzN) { pass = false; why = " nothing to do (--replay / --fuzz)"; }
    if (pass) std::printf("HARNESS PASS %s\n", lot); else std::printf("HARNESS FAIL %s%s\n", lot, why.c_str());
    return pass ? 0 : 1;
}
