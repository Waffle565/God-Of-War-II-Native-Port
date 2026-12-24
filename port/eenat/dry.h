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
#include <cstring>
#include <type_traits>

// the high 64 bits of a GPR stay in the context (only 128-bit operations use them) (gow2-ee1)
static PS2_FORCEINLINE uint64_t ee1Hi(const R5900Context *c, int r) { uint64_t v; std::memcpy(&v, reinterpret_cast<const unsigned char *>(&c->r[r]) + 8, 8); return v; }
static PS2_FORCEINLINE void ee1SetHi(R5900Context *c, int r, uint64_t v) { std::memcpy(reinterpret_cast<unsigned char *>(&c->r[r]) + 8, &v, 8); }

namespace ee1
{
    constexpr uint32_t kNoPc = 0u; // RealEnv: no guest pc to publish on the slow path (delay slots set ctx->pc by hand)

    struct DryWrite { uint32_t addr; uint32_t size; uint8_t data[16]; };
    struct DryCall { uint32_t target, source, fall, kind; uint64_t lo[32]; uint32_t pc; };
    struct DryLog
    {
        static constexpr int kWrites = 4096, kCalls = 1024, kChecks = 8192;
        DryWrite w[kWrites]; int nw = 0;
        DryCall c[kCalls]; int nc = 0;
        uint32_t chk[kChecks]; int nchk = 0;
        int nev = 0;        // calls + checkpoints so far (in order)
        int stopAt = -1;    // >= 0: the event with this index ends the dry run (harness resume test)
        bool stopped = false, lastWasCall = false; // the stop event was a call (resume at its fall-through) or a checkpoint
        bool skip = false;  // special address, mirror access or overflow: not comparable
        void reset() { nw = nc = nchk = nev = 0; stopAt = -1; stopped = lastWasCall = false; skip = false; }
    };
    static DryLog g_dryA, g_dryB;
    static DryLog *g_dry = nullptr; // the log the running dry function uses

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

    static inline void dryRead(const uint8_t *rdram, uint32_t addr, uint32_t size, void *out)
    {
        uint8_t *o = static_cast<uint8_t *>(out);
        const uint8_t *base;
        if (addr <= PS2_RAM_SIZE - size) base = rdram + addr;
        else if (dryIsSpr(addr, size) && drySprBase()) base = drySprBase() + ((addr & 0x7FFFFFFFu) - PS2_SCRATCHPAD_BASE);
        else { g_dry->skip = true; std::memset(o, 0, size); return; }
        std::memcpy(o, base, size);
        if (g_dryObs) g_dryObs(addr, size, base);
        for (int i = 0; i < g_dry->nw; ++i) // oldest to newest: the newest write of a byte wins
        {
            const DryWrite &w = g_dry->w[i];
            for (uint32_t b = 0; b < size; ++b)
                if (addr + b >= w.addr && addr + b < w.addr + w.size) o[b] = w.data[addr + b - w.addr];
        }
    }
    static inline void dryWrite(uint32_t addr, uint32_t size, const void *in)
    {
        const bool ok = addr <= PS2_RAM_SIZE - size || dryIsSpr(addr, size);
        if (!ok || g_dry->nw >= DryLog::kWrites) { g_dry->skip = true; return; }
        DryWrite &w = g_dry->w[g_dry->nw++];
        w.addr = addr; w.size = size; std::memset(w.data, 0, sizeof(w.data)); std::memcpy(w.data, in, size);
    }
    template <typename T> static inline T dryLoad(const uint8_t *rdram, uint32_t addr) { T v; dryRead(rdram, addr, sizeof(T), &v); return v; }
    template <typename T> static inline void dryStore(uint32_t addr, T v) { dryWrite(addr, sizeof(T), &v); }
    static inline bool dryCheckpoint(uint32_t cycles)
    {
        if (g_dry->nchk >= DryLog::kChecks) { g_dry->skip = true; return true; } // e.g. a poll loop: end the dry run ("due")
        g_dry->chk[g_dry->nchk++] = cycles;
        if (g_dry->nev++ == g_dry->stopAt) { g_dry->stopped = true; g_dry->lastWasCall = false; return true; }
        return false;
    }
    static inline bool dryDispatch(R5900Context *ctx, uint32_t target, uint32_t source, uint32_t fall, uint32_t kind)
    {
        if (g_dry->nc >= DryLog::kCalls) { g_dry->skip = true; ctx->pc = 0u; return false; } // stop the dry loop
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

        // anything else that leaves the function's own work: not comparable on a dry run
        template <class... A> void handleBreak(A &&...) { g_dry->skip = true; }
        template <class... A> void handleSyscall(A &&...) { g_dry->skip = true; }
        template <class... A> void SignalException(A &&...) { g_dry->skip = true; }
        template <class... A> void clearLLBit(A &&...) { g_dry->skip = true; }
        template <class... A> void executeVU0Microprogram(A &&...) { g_dry->skip = true; }
#define EE1_DRY_LS(N, T) \
        T Load##N(uint8_t *, R5900Context *, uint32_t) { g_dry->skip = true; return T{}; } \
        void Store##N(uint8_t *, R5900Context *, uint32_t, T) { g_dry->skip = true; }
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
        bool checkpoint(uint32_t cycles) { return dryCheckpoint(cycles); }
        bool dispatch(uint32_t target, uint32_t source, uint32_t fall, PS2Runtime::GuestBranchKind kind, const char *)
        { return dryDispatch(ctx, target, source, fall, (uint32_t)kind); }
        bool call(uint32_t target, uint32_t source, uint32_t fall)
        { return dryDispatch(ctx, target, source, fall, (uint32_t)PS2Runtime::GuestBranchKind::DirectCall); }
        bool callr(uint32_t target, uint32_t source, uint32_t fall)
        { return dryDispatch(ctx, target, source, fall, (uint32_t)PS2Runtime::GuestBranchKind::IndirectCall); }
        void brk() { g_dry->skip = true; } // as DryRuntime::handleBreak: not comparable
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
// a 128-bit producer: the whole register into ctx at once, its low half into the local
#define EENAT_SETQ(ri, l, val) do { const __m128i _q = (val); ctx->r[ri] = _q; l = ::eenat::lo64(_q); } while (0)
