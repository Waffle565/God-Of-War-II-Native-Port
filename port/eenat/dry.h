// eenat-L00 (2026-12-24, docs/ee-native-plan.md L00 item 3): the dry-run environment of the native EE functions, moved
// out of port/ee1/gow2_ee_native.cpp (gow2-ee1 / gow2-ee2) so the game (check mode, capture) and the CPU-only harness
// (tools/eenat/replay.cpp) share one copy. Builds copy it next to the runner files as `eenat_dry.h`.
// Dry run: memory writes go into an overlay (reads see the newest overlay byte first), a dispatched call is a no-op that
// records target / source / fall-through / kind / all 32 GPRs / pc and returns to the fall-through, checkpoints are
// recorded and never due. New against gow2-ee1:
// - scratchpad overlay: aligned scratchpad accesses (the real code's Ps2ScratchpadFastPtr case) read the scratchpad
//   (g_drySpr, else the runtime's host copy) under the overlay instead of skipping the dry run;
// - read observer g_dryObs (capture: record every byte read; harness: coverage of the captured bytes);
// - stop point DryLog::stopAt: the k-th event (call or checkpoint, counted together) ends the dry run as a due
//   checkpoint / a call the dispatcher takes over would (harness resume test);
// - larger logs (4096 writes, 1024 calls).
// Must be included after ps2_runtime.h / ps2_runtime_macros.h, at namespace scope.
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <type_traits>
#include <vector>
// port/eenat/eegen.py drops the PS2X_STRICT_RETURN_DIAGNOSTICS arm of every JR $ra (the plain code's #else arm,
// `ctx->pc = jumpTarget; return;`, is what every PC / Switch build compiles: the CMake option is OFF). A build with it
// on would run lot code that differs from its plain oracle, so refuse it.
#if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
#error "eenat lots are translated from the non-diagnostic return path: build with PS2X_STRICT_RETURN_DIAGNOSTICS=OFF"
#endif

// eenat-PERF (docs/ee-native-plan.md "Console slowdown"): the lots' sync / reload lambdas are forced inline
// (`[&]() EENAT_INL { ... }`): an out-of-line lambda takes the address of every local it names, so GCC kept all guest
// registers on the stack (67 of een1's 117 natives). MSVC (the PC oracle, the harness) has no lambda attribute: empty.
#ifndef EENAT_INL
#if defined(__GNUC__) || defined(__clang__)
#define EENAT_INL __attribute__((always_inline))
#else
#define EENAT_INL
#endif
#endif
// eenat-PERF: env.callf's function argument (a direct call, as comb10's dispatchDirectCall): the generated function
// itself; the harness (no generated code linked) passes none, its DryEnv records the DirectCall as env.call does
#ifndef EENAT_DFN
#if defined(EENAT_HARNESS)
#define EENAT_DFN(f) nullptr
#else
#define EENAT_DFN(f) (&f)
#endif
#endif

// the high 64 bits of a GPR stay in the context (only 128-bit operations use them) (gow2-ee1)
static PS2_FORCEINLINE uint64_t ee1Hi(const R5900Context *c, int r) { uint64_t v; std::memcpy(&v, reinterpret_cast<const unsigned char *>(&c->r[r]) + 8, 8); return v; }
static PS2_FORCEINLINE void ee1SetHi(R5900Context *c, int r, uint64_t v) { std::memcpy(reinterpret_cast<unsigned char *>(&c->r[r]) + 8, &v, 8); }

namespace ee1
{
    constexpr uint32_t kNoPc = 0u; // RealEnv: no guest pc to publish on the slow path (delay slots set ctx->pc by hand)

    struct DryWrite { uint32_t addr; uint32_t size; uint8_t data[16]; };
    struct DryCall { uint32_t target, source, fall, kind; uint64_t lo[32]; uint32_t pc; };
    // Grows on demand (heap, kept across resets) up to the caps: the long bodies (0x170DB8: thousands of writes /
    // calls per entry) fit now; the old fixed 4096 / 1024 / 8192 arrays made every long run "skip", so only early
    // exits were ever captured or compared (L02b, 2026-12-24).
    struct DryLog
    {
        static constexpr int kWrites = 1 << 18, kCalls = 1 << 16, kChecks = 1 << 18;
        // the caps in force (the harness lowers them for fuzz cases: random data can make a loop run to the cap)
        static inline int capW = kWrites, capC = kCalls, capK = kChecks;
        std::vector<DryWrite> w; int nw = 0;
        std::vector<DryCall> c; int nc = 0;
        std::vector<uint32_t> chk; int nchk = 0;
        int nev = 0;        // calls + checkpoints so far (in order)
        int stopAt = -1;    // >= 0: the event with this index ends the dry run (harness resume test)
        bool stopped = false, lastWasCall = false; // the stop event was a call (resume at its fall-through) or a checkpoint
        bool skip = false;  // special address, mirror access or overflow: not comparable
        // eenat-CAP: the first reason (1 read outside RAM / fast scratchpad, 2 write outside, 3 write cap, 4 checkpoint cap,
        // 5 call cap, 6 runtime Load / Store, 7 BREAK, 8 SYSCALL, 9 VU0 microprogram, 10 DMA / GS register, 11 timer,
        // 12 exception / LL) and its address (capture statistics)
        uint8_t skipKind = 0; uint32_t skipAddr = 0;
        // which 64-byte blocks (hashed) hold a write: a read of untouched blocks skips the overlay scan
        static constexpr uint32_t kBlkBits = 1u << 20;
        std::vector<uint8_t> blk = std::vector<uint8_t>(kBlkBits / 8, 0);
        static uint32_t blkOf(uint32_t a) { return (a >> 6) & (kBlkBits - 1u); }
        void mark(uint32_t a, uint32_t size) { for (uint32_t b = blkOf(a), e = blkOf(a + size - 1u);; b = (b + 1u) & (kBlkBits - 1u)) { blk[b >> 3] |= (uint8_t)(1u << (b & 7)); if (b == e) break; } }
        bool marked(uint32_t a, uint32_t size) const { for (uint32_t b = blkOf(a), e = blkOf(a + size - 1u);; b = (b + 1u) & (kBlkBits - 1u)) { if (blk[b >> 3] & (1u << (b & 7))) return true; if (b == e) return false; } }
        // eenat-CAP (2026-12-24): the overlay's newest byte per address in an open-addressing table of 16-byte chunks
        // (key = chunk + 1, 0 = empty; grows at half load; reset clears only the used slots). The old newest-to-oldest
        // scan of all writes made a read of an unwritten byte in a written 64-byte block cost O(writes): with the 256k
        // caps a stack-heavy loop ran for minutes (capture C0b: 0x161AF0 > 12 s, the game stalled). Same result:
        // every write updates the chunk bytes in order, so each byte holds its newest write.
        std::vector<uint32_t> shKey; std::vector<uint8_t> shD; std::vector<uint16_t> shV; std::vector<uint32_t> shUsed; uint32_t shMask = 0;
        uint32_t shFind(uint32_t ch) const
        {
            if (!shMask) return 0xFFFFFFFFu;
            for (uint32_t i = (ch * 2654435761u) & shMask;; i = (i + 1u) & shMask) { if (shKey[i] == ch + 1u) return i; if (!shKey[i]) return 0xFFFFFFFFu; }
        }
        uint32_t shInsert(uint32_t ch)
        {
            if ((shUsed.size() + 1u) * 2u > (size_t)shMask + 1u || !shMask) shGrow();
            uint32_t i = (ch * 2654435761u) & shMask;
            for (;; i = (i + 1u) & shMask) { if (shKey[i] == ch + 1u) return i; if (!shKey[i]) break; }
            shKey[i] = ch + 1u; shV[i] = 0; shUsed.push_back(i); return i;
        }
        void shGrow()
        {
            const uint32_t n = shMask ? (shMask + 1u) * 2u : 4096u;
            std::vector<uint32_t> ok(std::move(shKey)); std::vector<uint8_t> od(std::move(shD)); std::vector<uint16_t> ov(std::move(shV)); std::vector<uint32_t> ou(std::move(shUsed));
            shKey.assign(n, 0u); shD.assign((size_t)n * 16u, 0u); shV.assign(n, 0u); shUsed.clear(); shMask = n - 1u;
            for (uint32_t s : ou)
            {
                uint32_t i = ((ok[s] - 1u) * 2654435761u) & shMask;
                while (shKey[i]) i = (i + 1u) & shMask;
                shKey[i] = ok[s]; shV[i] = ov[s]; std::memcpy(&shD[(size_t)i * 16u], &od[(size_t)s * 16u], 16); shUsed.push_back(i);
            }
        }
        void shPut(uint32_t a, uint32_t size, const uint8_t *in)
        {
            for (uint32_t b = 0; b < size;)
            {
                const uint32_t x = a + b, i = shInsert(x >> 4), off = x & 15u, n = (16u - off) < (size - b) ? (16u - off) : (size - b);
                std::memcpy(&shD[(size_t)i * 16u + off], in + b, n); shV[i] |= (uint16_t)(((1u << n) - 1u) << off); b += n;
            }
        }
        void shGet(uint32_t a, uint32_t size, uint8_t *o) const
        {
            for (uint32_t b = 0; b < size;)
            {
                const uint32_t x = a + b, i = shFind(x >> 4), off = x & 15u, n = (16u - off) < (size - b) ? (16u - off) : (size - b);
                if (i != 0xFFFFFFFFu) for (uint32_t k = 0; k < n; ++k) if (shV[i] >> (off + k) & 1u) o[b + k] = shD[(size_t)i * 16u + off + k];
                b += n;
            }
        }
        void reset()
        {
            for (int i = 0; i < nw; ++i) for (uint32_t b = blkOf(w[i].addr), e = blkOf(w[i].addr + w[i].size - 1u);; b = (b + 1u) & (kBlkBits - 1u)) { blk[b >> 3] = 0; if (b == e) break; }
            for (uint32_t s : shUsed) { shKey[s] = 0u; shV[s] = 0u; }
            shUsed.clear();
            nw = nc = nchk = nev = 0; stopAt = -1; stopped = lastWasCall = false; skip = false; skipKind = 0; skipAddr = 0;
        }
    };
    static DryLog g_dryA, g_dryB;
    static DryLog *g_dry = nullptr; // the log the running dry function uses
    static inline void drySkip(int kind, uint32_t addr) { if (!g_dry->skip) { g_dry->skipKind = (uint8_t)kind; g_dry->skipAddr = addr; } g_dry->skip = true; }

    // base memory of the dry runs: guest RAM = the rdram argument; scratchpad = g_drySpr if set, else the runtime's
    using DryObserver = void (*)(uint32_t addr, uint32_t size, const uint8_t *base);
    static DryObserver g_dryObs = nullptr; // called with the base bytes of every dry read (before the overlay)
    static const uint8_t *g_drySpr = nullptr;
    static inline const uint8_t *drySprBase()
    {
#ifdef EENAT_HARNESS
        return g_drySpr;
#else
        return g_drySpr ? g_drySpr : ps2GetScratchpadHostPtr();
#endif
    }
    // the real code's scratchpad fast case (Ps2ScratchpadFastPtr): aligned and inside the 16 KB
    static inline bool dryIsSpr(uint32_t addr, uint32_t size)
    {
        const uint32_t off = (addr & 0x7FFFFFFFu) - PS2_SCRATCHPAD_BASE;
        return off < PS2_SCRATCHPAD_SIZE && (addr & (size - 1u)) == 0u && off + size <= PS2_SCRATCHPAD_SIZE;
    }

    // eenat-CAP: the real READn / WRITEn macros send an address above RAM that is not special (PS2Runtime::
    // isSpecialAddress: not kseg2/3, not a physical I/O / scratchpad / BIOS region; e.g. kseg0 / kseg1 / the uncached
    // mirrors, or a garbage pointer such as a float 0x3F000000) to FAST_READn / FAST_WRITEn = RAM at addr & PS2_RAM_MASK.
    // The dry runs do the same (they skipped it: whole functions were never captured, e.g. 0x11FA40 reading 0x3F000000);
    // a wrapping access (the masked offset runs past the end of RAM) still skips.
    static inline bool dryMirror(uint32_t &addr, uint32_t size)
    {
        if (::PS2Runtime::isSpecialAddress(addr)) return false;
        const uint32_t off = addr & PS2_RAM_MASK;
        if (off > PS2_RAM_SIZE - size) return false;
        addr = off; return true;
    }
    static inline void dryRead(const uint8_t *rdram, uint32_t addr, uint32_t size, void *out)
    {
        uint8_t *o = static_cast<uint8_t *>(out);
        const uint8_t *base;
        if (addr <= PS2_RAM_SIZE - size) base = rdram + addr;
        else if (dryIsSpr(addr, size) && drySprBase()) base = drySprBase() + ((addr & 0x7FFFFFFFu) - PS2_SCRATCHPAD_BASE);
        else if (dryMirror(addr, size)) base = rdram + addr; // addr now the RAM offset (observer and overlay use it)
        else { drySkip(1, addr); std::memset(o, 0, size); return; }
        std::memcpy(o, base, size);
        if (g_dryObs) g_dryObs(addr, size, base);
        if (!g_dry->nw || !g_dry->marked(addr, size)) return;
        g_dry->shGet(addr, size, o); // the newest write of each byte (eenat-CAP chunk table)
    }
    static inline void dryWrite(uint32_t addr, uint32_t size, const void *in)
    {
        const bool ok = addr <= PS2_RAM_SIZE - size || dryIsSpr(addr, size) || dryMirror(addr, size);
        if (!ok || g_dry->nw >= DryLog::capW) { drySkip(ok ? 3 : 2, addr); return; }
        if (g_dry->nw == (int)g_dry->w.size()) g_dry->w.resize(g_dry->w.empty() ? 4096 : g_dry->w.size() * 2);
        g_dry->mark(addr, size);
        DryWrite &w = g_dry->w[g_dry->nw++];
        w.addr = addr; w.size = size; std::memset(w.data, 0, sizeof(w.data)); std::memcpy(w.data, in, size);
        g_dry->shPut(addr, size, static_cast<const uint8_t *>(in));
    }
    template <typename T> static inline T dryLoad(const uint8_t *rdram, uint32_t addr) { T v; dryRead(rdram, addr, sizeof(T), &v); return v; }
    template <typename T> static inline void dryStore(uint32_t addr, T v) { dryWrite(addr, sizeof(T), &v); }
#ifdef EENAT_HARNESS
    // harness body coverage (eenat-L00b): while set, every checkpoint appends the resume pc the code stored in this
    // context (ctx->pc is set before eeCheckpointDue) to g_dryChkPcs; not part of the compared log
    static const R5900Context *g_dryChkCtx = nullptr;
    static std::vector<uint32_t> g_dryChkPcs;
#endif
    static inline bool dryCheckpoint(uint32_t cycles)
    {
#ifdef EENAT_HARNESS
        if (g_dryChkCtx) g_dryChkPcs.push_back(g_dryChkCtx->pc);
#endif
        if (g_dry->nchk >= DryLog::capK) { drySkip(4, 0u); return true; } // e.g. a poll loop: end the dry run ("due")
        if (g_dry->nchk == (int)g_dry->chk.size()) g_dry->chk.resize(g_dry->chk.empty() ? 4096 : g_dry->chk.size() * 2);
        g_dry->chk[g_dry->nchk++] = cycles;
        if (g_dry->nev++ == g_dry->stopAt) { g_dry->stopped = true; g_dry->lastWasCall = false; return true; }
        return false;
    }
    // ---- EE hardware registers (eenat-L00b): the timers, env.hwread / hwwrite = runtime->memory().eeTimerLoad / Store ----
    // A dry pair (native + plain of one entry) must read the same register values: the first read of a register in a
    // pair asks g_dryHwSrc (game: the live runtime's eeTimerLoad; harness: the captured value) and is cached until
    // dryHwBegin(); every read goes to the observer as a 4-byte read at its address (so a capture records it). A write
    // is recorded in the write log like a RAM store (compared); a read of a register written earlier in the same run
    // is not comparable (the read-back is the runtime's timer model): the run skips.
    using DryHwSrc = bool (*)(uint32_t addr, uint32_t &v);
    static DryHwSrc g_dryHwSrc = nullptr;
    struct DryHwVal { uint32_t addr, v; };
    static DryHwVal g_dryHwCache[32];
    static int g_dryHwN = 0;
    static inline void dryHwBegin() { g_dryHwN = 0; }
    static inline uint32_t dryHwRead(uint32_t addr)
    {
        for (int i = 0; i < g_dry->nw; ++i) if (g_dry->w[i].addr == addr) { drySkip(11, addr); return 0u; }
        uint32_t v = 0u; int i = 0;
        for (; i < g_dryHwN; ++i) if (g_dryHwCache[i].addr == addr) { v = g_dryHwCache[i].v; break; }
        if (i == g_dryHwN)
        {
            if (!g_dryHwSrc || !g_dryHwSrc(addr, v) || g_dryHwN == (int)(sizeof(g_dryHwCache) / sizeof(g_dryHwCache[0]))) { drySkip(11, addr); return 0u; }
            g_dryHwCache[g_dryHwN++] = {addr, v};
        }
        if (g_dryObs) { uint8_t b[4]; std::memcpy(b, &v, 4); g_dryObs(addr, 4u, b); }
        return v;
    }
    static inline void dryHwWrite(uint32_t addr, uint32_t v)
    {
        if (g_dry->nw >= DryLog::capW) { drySkip(3, addr); return; }
        if (g_dry->nw == (int)g_dry->w.size()) g_dry->w.resize(g_dry->w.empty() ? 4096 : g_dry->w.size() * 2);
        g_dry->mark(addr, 4u);
        DryWrite &w = g_dry->w[g_dry->nw++];
        w.addr = addr; w.size = 4u; std::memset(w.data, 0, sizeof(w.data)); std::memcpy(w.data, &v, 4);
    }
    // the plain code's runtime->memory() on a dry run: the timers as above, anything else (DMA / GS registers) skips
    struct DryMem
    {
        uint32_t eeTimerLoad(uint32_t a) { return dryHwRead(a); }
        bool eeTimerStore(uint32_t a, uint32_t v) { dryHwWrite(a, v); return true; }
        template <class... A> uint32_t eeDmaLoad(A &&...) { drySkip(10, 0u); return 0u; }
        template <class... A> bool eeDmaStore(A &&...) { drySkip(10, 0u); return true; }
        template <class... A> uint64_t gsStatusLoad(A &&...) { drySkip(10, 0u); return 0u; }
        template <class... A> void gsDisplayStore(A &&...) { drySkip(10, 0u); }
    };
    static DryMem g_dryMem;

    static inline bool dryDispatch(R5900Context *ctx, uint32_t target, uint32_t source, uint32_t fall, uint32_t kind)
    {
        if (g_dry->nc >= DryLog::capC) { drySkip(5, target); ctx->pc = 0u; return false; } // stop the dry loop
        if (g_dry->nc == (int)g_dry->c.size()) g_dry->c.resize(g_dry->c.empty() ? 256 : g_dry->c.size() * 2);
        DryCall &c = g_dry->c[g_dry->nc++];
        std::memset(&c, 0, sizeof(c));
        c.target = target; c.source = source; c.fall = fall; c.kind = kind; c.pc = ctx->pc;
        for (int r = 0; r < 32; ++r) c.lo[r] = GPR_U64(ctx, r);
        if (g_dry->nev++ == g_dry->stopAt) { g_dry->stopped = true; g_dry->lastWasCall = true; return false; } // the dispatcher takes over here
        ctx->pc = fall; // the called function as a no-op
        return true;
    }

    // The recompiled function's context for its dry run: only what the generated code calls on `runtime`.
    struct DryRuntime
    {
        using GuestBranchKind = ::PS2Runtime::GuestBranchKind;
        static bool isSpecialAddress(uint32_t a) { return ::PS2Runtime::isSpecialAddress(a); }
        bool dispatchGuestBranch(uint8_t *, R5900Context *ctx, uint32_t target, uint32_t source, uint32_t fall,
                                 GuestBranchKind kind, const char *) { return dryDispatch(ctx, target, source, fall, (uint32_t)kind); }
        // gow2-ee2: direct_calls (PS2Runtime::dispatchDirectCall): recorded as the DirectCall dispatchGuestBranch it replaces
        template <class F> bool dispatchDirectCall(uint8_t *, R5900Context *ctx, F, uint32_t target, uint32_t source, uint32_t fall)
        { return dryDispatch(ctx, target, source, fall, (uint32_t)GuestBranchKind::DirectCall); }
        bool eeCheckpointDue(uint32_t cycles = 32u) { return dryCheckpoint(cycles); }
        bool isStopRequested() const { return false; }
        DryMem &memory() { return g_dryMem; }

        // anything else that leaves the function's own work: not comparable on a dry run
        template <class... A> void handleBreak(A &&...) { drySkip(7, 0u); }
        template <class... A> void handleSyscall(A &&...) { drySkip(8, 0u); }
        template <class... A> void SignalException(A &&...) { drySkip(12, 0u); }
        template <class... A> void clearLLBit(A &&...) { drySkip(12, 0u); }
        template <class... A> void executeVU0Microprogram(A &&...) { drySkip(9, 0u); }
#define EE1_DRY_LS(N, T) \
        T Load##N(uint8_t *, R5900Context *, uint32_t a) { drySkip(6, a); return T{}; } \
        void Store##N(uint8_t *, R5900Context *, uint32_t a, T) { drySkip(6, a); }
        EE1_DRY_LS(8, uint8_t) EE1_DRY_LS(16, uint16_t) EE1_DRY_LS(32, uint32_t) EE1_DRY_LS(64, uint64_t) EE1_DRY_LS(128, __m128i)
#undef EE1_DRY_LS
    };
    using DryFn = void (*)(uint8_t *, R5900Context *, DryRuntime *);
    // dry runs: never quiet, so every checkpoint is the full (recorded) one (found by ADL for a DryRuntime *)
    static inline bool ee1Quiet(DryRuntime *, uint32_t) { return false; }
    static inline bool ps2RlQuiet(DryRuntime *, uint32_t) { return false; } // the recompiler's register-locals functions (gow2-ee2)

    // The native functions' dry environment (the `env` of port/eenat/INTERFACE.md s. 3).
    struct DryEnv
    {
        uint8_t *rdram; R5900Context *ctx;
        // a 128-bit access is LQ / SQ: the low 4 address bits cleared (as READ128 / WRITE128 and RealEnv)
        template <typename T, typename S> T rd(uint32_t addr, uint32_t, S &&)
        { if constexpr (std::is_same_v<T, __m128i>) addr &= ~0xFu; return dryLoad<T>(rdram, addr); }
        template <typename T, typename S> void wr(uint32_t addr, T v, uint32_t, S &&)
        { if constexpr (std::is_same_v<T, __m128i>) addr &= ~0xFu; dryStore<T>(addr, v); }
        template <typename S> __m128i lq(uint32_t addr, uint32_t pc, S &&s) { return rd<__m128i>(addr & ~0xFu, pc, s); }
        template <typename S> void sq(uint32_t addr, __m128i v, uint32_t pc, S &&s) { wr<__m128i>(addr & ~0xFu, v, pc, s); }
        // eenat-PERF rule (a): eegen proved the address in RAM; checked here (dry runs only)
        static void spCheck(uint32_t addr, uint32_t size)
        {
            if (addr <= PS2_RAM_SIZE - size) return;
            std::fprintf(stderr, "[eenat] FATAL sp fast path outside RAM: 0x%08x\n", addr); std::abort();
        }
        template <typename T> T rdsp(uint32_t addr) { spCheck(addr, sizeof(T)); return dryLoad<T>(rdram, addr); }
        template <typename T> void wrsp(uint32_t addr, T v) { spCheck(addr, sizeof(T)); dryStore<T>(addr, v); }
        bool checkpoint(uint32_t cycles) { return dryCheckpoint(cycles); }
        // eenat-PERF: RealEnv writes the locals back only when the checkpoint is due; a dry checkpoint may stop the run
        // (harness resume), so it always writes them back (the same records and context as `sync(); checkpoint()`)
        template <typename S> bool checkpointq(uint32_t cycles, S &&sync) { sync(); return dryCheckpoint(cycles); }
        bool dispatch(uint32_t target, uint32_t source, uint32_t fall, PS2Runtime::GuestBranchKind kind, const char *)
        { return dryDispatch(ctx, target, source, fall, (uint32_t)kind); }
        bool call(uint32_t target, uint32_t source, uint32_t fall)
        { return dryDispatch(ctx, target, source, fall, (uint32_t)PS2Runtime::GuestBranchKind::DirectCall); }
        bool callr(uint32_t target, uint32_t source, uint32_t fall)
        { return dryDispatch(ctx, target, source, fall, (uint32_t)PS2Runtime::GuestBranchKind::IndirectCall); }
        template <typename F> bool callf(uint32_t target, uint32_t source, uint32_t fall, F)
        { return dryDispatch(ctx, target, source, fall, (uint32_t)PS2Runtime::GuestBranchKind::DirectCall); }
        void brk() { drySkip(7, 0u); } // as DryRuntime::handleBreak: not comparable
        // EE timer registers (runtime->memory().eeTimerLoad / eeTimerStore of the generated code), see dryHwRead
        uint32_t hwread(uint32_t addr) { return dryHwRead(addr); }
        bool hwwrite(uint32_t addr, uint32_t v) { dryHwWrite(addr, v); return true; }
        void ovf() { drySkip(12, 0u); } // as DryRuntime::SignalException: not comparable
    };

    static inline uint64_t s32(uint32_t v) { return (uint64_t)(int64_t)(int32_t)v; }
    static inline void setLo(R5900Context *ctx, int r, uint64_t v) { Ps2SetGprLow64Bits(ctx, r, v); }
} // namespace ee1

// ---- the helpers of port/eenat/eegen.py's output (canonical converter; lots may also write by hand with them) ---------
// In namespace eenat: lot code (inside eenat::<lot>) finds them unqualified; a lot's own helper of the same name wins.
namespace eenat
{
    static PS2_FORCEINLINE uint64_t s32(uint32_t v) { return (uint64_t)(int64_t)(int32_t)v; }
    static PS2_FORCEINLINE void setLo(R5900Context *c, int r, uint64_t v) { Ps2SetGprLow64Bits(c, r, v); }
    // the 128-bit value of GPR r whose low half is the local `lo` (high half from ctx)
    static PS2_FORCEINLINE __m128i q128(const R5900Context *c, int r, uint64_t lo) { __m128i v = c->r[r]; std::memcpy(&v, &lo, 8); return v; }
    static PS2_FORCEINLINE uint64_t lo64(__m128i v) { uint64_t x; std::memcpy(&x, &v, 8); return x; }
    static PS2_FORCEINLINE uint32_t fbits(float f) { uint32_t b; std::memcpy(&b, &f, 4); return b; }
    static PS2_FORCEINLINE float bitsf(uint32_t b) { float f; std::memcpy(&f, &b, 4); return f; }
} // namespace eenat
// memory through env with the generated macros' semantics (a 128-bit access = LQ / SQ, low 4 address bits cleared);
// need `env` and `sync` in scope
#define EENAT_RD(T, a, pc) env.template rd<T>((uint32_t)(a), (pc), sync)
#define EENAT_WR(T, a, v, pc) env.template wr<T>((uint32_t)(a), (T)(v), (pc), sync)
#define EENAT_LQ(a, pc) env.lq((uint32_t)(a), (pc), sync)
#define EENAT_SQ(a, v, pc) env.sq((uint32_t)(a), (v), (pc), sync)
// eenat-PERF rule (a): an sp-relative access of a function whose sp range eegen proved (nat_X<Env, true>): RealEnv
// without the RAM range check; DryEnv checks it (a violation aborts the harness)
#define EENAT_RDSP(T, a, pc) (SPOK ? env.template rdsp<T>((uint32_t)(a)) : EENAT_RD(T, a, pc))
#define EENAT_WRSP(T, a, v, pc) (SPOK ? env.template wrsp<T>((uint32_t)(a), (T)(v)) : EENAT_WR(T, a, v, pc))
#define EENAT_LQSP(a, pc) (SPOK ? env.template rdsp<__m128i>((uint32_t)(a) & ~0xFu) : EENAT_LQ(a, pc))
#define EENAT_SQSP(a, v, pc) (SPOK ? env.template wrsp<__m128i>((uint32_t)(a) & ~0xFu, (v)) : EENAT_SQ(a, v, pc))
// sp (a local) leaves [lo, RAM - hi] for every access the function can make from here
#define EENAT_SPIN(sp, lo, hi) ((uint32_t)(sp) - (lo) <= (uint32_t)PS2_RAM_SIZE - (lo) - (hi))
// a 128-bit producer: the whole register into ctx at once, its low half into the local
#define EENAT_SETQ(ri, l, val) do { const __m128i _q = (val); ctx->r[ri] = _q; l = ::eenat::lo64(_q); } while (0)
