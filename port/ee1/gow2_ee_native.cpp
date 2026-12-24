// gow2-ee1 (docs/ee-native.md): hand-written native C++ for hot EE game functions of God of War II (SCUS-97481).
// Each rewrite gives the same guest-visible results as the recompiled function (registers, memory writes in order,
// checkpoint cycles, dispatched calls) and keeps the guest registers in host locals between the points where the
// runtime can look at them (dispatch, checkpoints, the special-address slow path of a memory access).
//
// GOW_EE_NATIVE=0 runs the recompiled functions (A/B), 1 (default) the native ones, 2 = check mode: on every fresh
// entry both the native and the recompiled function first run "dry" on copies of the context (memory writes into an
// overlay, called functions replaced by no-ops that record the call state, checkpoints never due) and every write,
// call, checkpoint and the final context are compared; then the native one runs for real. `[ee-native]` lines every
// 5 s (check mode) with calls / checked / mismatches / skipped (a special address or an overflow in the dry run).
// GOW_EE_PACE=1: `[ee-pace]` every 5 s from 0x18ADD0 (called once per frame by vid::WaitForDMAComplete's 0x25EDE0):
// target fps word 0x2D80B8, clock flags 0x2D80E0, the frame step 0x2D80D8 in fields and the scaled step 0x2D80DC.
#include <stdexcept>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <chrono>
#include <type_traits>
#include "ps2_runtime_macros.h"
#include "ps2_runtime.h"
#include "runtime/ee_scheduler.h"
#include "game_overrides.h"
#include <ps2_recompiled_functions.h>
#include <ps2_recompiled_stubs.h>
#include "ps2_syscalls.h"
#include "ps2_stubs.h"
#if __has_include("ps2_register_locals.h") // gow2-ee2: register locals in the recompiler (before PS2Runtime is renamed for the dry runs)
#include "ps2_register_locals.h"
#endif

// register-locals versions (gen_xf.py / gprcache.py): the generated SET_GPR_* on host locals
#define EE1_SET_S32(l, v) do { l = (uint64_t)(int64_t)(int32_t)(v); } while (0)
#define EE1_SET_ZE32(l, v) do { l = (uint64_t)(uint32_t)(v); } while (0)
#define EE1_SET_U64(l, v) do { l = (uint64_t)(v); } while (0)
// eenat-L00: ee1Hi / ee1SetHi (the high 64 bits of a GPR stay in the context) and the dry-run environment (overlay,
// records, DryRuntime, DryEnv, s32 / setLo) live in port/eenat/dry.h, copied next to the runner files as eenat_dry.h
// (shared with the harness tools/eenat/replay.cpp)
#include "eenat_dry.h"
#define EE1_HI(r) ee1Hi(ctx, (r))
// The checkpoint's quiet fast path inline (PS2Runtime::eeCheckpointDue = !m_eeClock.advanceQuiet(c) && full): a failed
// advanceQuiet changes nothing, so eeCheckpointDue after it runs the same full checkpoint. m_eeClock is private: the
// explicit-instantiation access idiom reads the member pointer without changing ps2_runtime.h (which every generated
// file includes).
namespace ee1
{
    struct ClockTag { using type = EeCheckpointClock PS2Runtime::*; friend type clockMember(ClockTag); };
    template <typename Tag, typename Tag::type M> struct ClockRob { friend typename Tag::type clockMember(Tag) { return M; } };
    template struct ClockRob<ClockTag, &PS2Runtime::m_eeClock>;
}
// READn of the register-locals functions: the generated macro's semantics without a lambda
template <typename T> PS2_NOINLINE static T ee1RdSlow(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime, uint32_t addr, uint32_t pc)
{
    if (PS2Runtime::isSpecialAddress(addr))
    {
        if (const uint8_t *p = Ps2ScratchpadFastPtr(addr, sizeof(T))) { T v; std::memcpy(&v, p, sizeof(T)); return v; }
        if (pc != 0xFFFFFFFFu) ctx->pc = pc;
        if constexpr (sizeof(T) == 1) return runtime->Load8(rdram, ctx, addr);
        else if constexpr (sizeof(T) == 2) return runtime->Load16(rdram, ctx, addr);
        else if constexpr (sizeof(T) == 4) return runtime->Load32(rdram, ctx, addr);
        else if constexpr (sizeof(T) == 8) return runtime->Load64(rdram, ctx, addr);
        else return runtime->Load128(rdram, ctx, addr);
    }
    if constexpr (sizeof(T) == 1) return Ps2FastRead8(rdram, addr);
    else if constexpr (sizeof(T) == 2) return Ps2FastRead16(rdram, addr);
    else if constexpr (sizeof(T) == 4) return Ps2FastRead32(rdram, addr);
    else if constexpr (sizeof(T) == 8) return Ps2FastRead64(rdram, addr);
    else return Ps2FastRead128(rdram, addr);
}
template <typename T> static PS2_FORCEINLINE T ee1Rd(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime, uint32_t addr, uint32_t pc)
{
    if (PS2_RAM_DIRECT(addr, T)) { T v; std::memcpy(&v, rdram + addr, sizeof(T)); return v; }
    return ee1RdSlow<T>(rdram, ctx, runtime, addr, pc);
}
static PS2_FORCEINLINE bool ee1Quiet(PS2Runtime *rt, uint32_t cycles) { return (rt->*clockMember(ee1::ClockTag{})).advanceQuiet(cycles); }
#define EE1_SET_VEC(l, r, v) do { const __m128i _ee1v = (v); l = (uint64_t)PS2_EXTRACT_EPI64_0(_ee1v); ee1SetHi(ctx, (r), (uint64_t)PS2_EXTRACT_EPI64_1(_ee1v)); } while (0)
#define EE1_SET_R0(z, v) do { } while (0)

namespace ee1
{

    // ---- statistics ------------------------------------------------------------------------------------------------
    struct Stats { const char *name; uint64_t calls = 0, checked = 0, mismatches = 0, skipped = 0; std::chrono::steady_clock::time_point last{}; };
    static int g_mode = 1; // set once in applyEe1 (a plain variable: no guard load per call)
    static int mode() { return g_mode; }
    static void report(Stats &s)
    {
        const auto now = std::chrono::steady_clock::now();
        if (s.last.time_since_epoch().count() == 0) s.last = now;
        if (std::chrono::duration<double>(now - s.last).count() < 5.0) return;
        s.last = now;
        std::fprintf(stderr, "[ee-native] %s calls=%llu checked=%llu mismatches=%llu skipped=%llu\n", s.name,
                     (unsigned long long)s.calls, (unsigned long long)s.checked, (unsigned long long)s.mismatches,
                     (unsigned long long)s.skipped);
    }
    // Compares the two dry runs; prints the first mismatches in detail.
    static void compare(Stats &s, const R5900Context &a, const R5900Context &b, const R5900Context &in)
    {
        if (g_dryA.skip || g_dryB.skip) { ++s.skipped; return; }
        ++s.checked;
        const char *what = nullptr; int idx = -1;
        if (g_dryA.nw != g_dryB.nw) what = "write count";
        else for (int i = 0; i < g_dryA.nw && !what; ++i)
            if (g_dryA.w[i].addr != g_dryB.w[i].addr || g_dryA.w[i].size != g_dryB.w[i].size ||
                std::memcmp(g_dryA.w[i].data, g_dryB.w[i].data, 16) != 0) { what = "write"; idx = i; }
        if (!what && g_dryA.nc != g_dryB.nc) what = "call count";
        else for (int i = 0; i < g_dryA.nc && !what; ++i)
            if (std::memcmp(&g_dryA.c[i], &g_dryB.c[i], sizeof(DryCall)) != 0) { what = "call state"; idx = i; }
        if (!what && (g_dryA.nchk != g_dryB.nchk || (g_dryA.nchk && std::memcmp(g_dryA.chk.data(), g_dryB.chk.data(), sizeof(uint32_t) * g_dryA.nchk) != 0)))
            what = "checkpoints";
        if (!what && std::memcmp(&a, &b, sizeof(R5900Context)) != 0)
        {
            what = "context";
            const uint8_t *pa = reinterpret_cast<const uint8_t *>(&a), *pb = reinterpret_cast<const uint8_t *>(&b);
            for (size_t i = 0; i < sizeof(R5900Context); ++i) if (pa[i] != pb[i]) { idx = (int)i; break; }
        }
        if (!what) return;
        ++s.mismatches;
        if (s.mismatches <= 10)
            std::fprintf(stderr, "[ee-native] MISMATCH %s: %s idx=%d (native writes %d calls %d checks %d / recompiled %d %d %d) a0=%08x a1=%08x sp=%08x\n",
                         s.name, what, idx, g_dryA.nw, g_dryA.nc, g_dryA.nchk, g_dryB.nw, g_dryB.nc, g_dryB.nchk,
                         (unsigned)GPR_U32((&in), 4), (unsigned)GPR_U32((&in), 5), (unsigned)GPR_U32((&in), 29));
    }

    // Both recompiled forms of one function (the original and its register-locals version) on dry copies.
    PS2_NOINLINE static void checkPair(Stats &s, uint8_t *rdram, R5900Context *ctx, DryFn orig, DryFn xf)
    {
        ++s.calls;
        static R5900Context a, b; // EE executor thread only
        a = *ctx; b = *ctx;
        DryRuntime dr;
        g_dry = &g_dryA; g_dryA.reset(); xf(rdram, &a, &dr);
        g_dry = &g_dryB; g_dryB.reset(); orig(rdram, &b, &dr);
        g_dry = nullptr;
        compare(s, a, b, *ctx);
        report(s);
    }

    // ---- memory access of the native functions ----------------------------------------------------------------------
    // Real: the generated macros' semantics (RAM direct, else special address -> runtime with the guest pc published,
    // else the wrapped / mirrored fast path); `sync` first writes the host locals back so the runtime sees the same
    // context as with the generated code.
    // eenat-PERF (2026-12-24, docs/ee-native-plan.md "Console slowdown"): every member is forced inline and the slow
    // path is a free function (no `this`), so neither the env object nor the lot's sync lambda escape: the guest
    // registers stay host registers and rdram / ctx / runtime are not reloaded after every guest store. Before, GCC
    // kept rd / wr and the lambdas out of line in 67 of een1's 117 natives, which put every local on the stack.
    template <typename T> PS2_NOINLINE T realSlowRd(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime, uint32_t addr, uint32_t pc);
    template <typename T> PS2_NOINLINE void realSlowWr(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime, uint32_t addr, T v, uint32_t pc);
    struct RealEnv
    {
        uint8_t *rdram; R5900Context *ctx; PS2Runtime *runtime;
        template <typename T, typename S> PS2_FORCEINLINE T rd(uint32_t addr, uint32_t pc, S &&sync)
        {
            if constexpr (std::is_same_v<T, __m128i>) addr &= ~0xFu; // eenat: a 128-bit access is LQ / SQ (READ128 masks)
            if (PS2_RAM_DIRECT(addr, T)) { T v; std::memcpy(&v, rdram + addr, sizeof(T)); return v; }
            sync();
            const T v = realSlowRd<T>(rdram, ctx, runtime, addr, pc);
            ctx->in_delay_slot = false; // eenat-PERF rule (c): a delay-slot access sets it in its sync (outside one it is false)
            return v;
        }
        template <typename T, typename S> PS2_FORCEINLINE void wr(uint32_t addr, T v, uint32_t pc, S &&sync)
        {
            if constexpr (std::is_same_v<T, __m128i>) addr &= ~0xFu;
            if (PS2_RAM_DIRECT(addr, T)) { std::memcpy(rdram + addr, &v, sizeof(T)); return; }
            sync();
            realSlowWr<T>(rdram, ctx, runtime, addr, v, pc);
            ctx->in_delay_slot = false;
        }
        // eenat-PERF rule (a): an sp-relative access eegen proved inside RAM (EENAT_RDSP / WRSP): no range check
        template <typename T> PS2_FORCEINLINE T rdsp(uint32_t addr) { T v; std::memcpy(&v, rdram + addr, sizeof(T)); return v; }
        template <typename T> PS2_FORCEINLINE void wrsp(uint32_t addr, T v) { std::memcpy(rdram + addr, &v, sizeof(T)); }
        PS2_FORCEINLINE bool checkpoint(uint32_t cycles) { return runtime->eeCheckpointDue(cycles); }
        // eenat-PERF: the checkpoint with the locals written back only when it is due (as the recompiler's register
        // locals, ps2RlQuiet): a failed quiet advance changes nothing, eeCheckpointDue then runs the full checkpoint
        template <typename S> PS2_FORCEINLINE bool checkpointq(uint32_t cycles, S &&sync)
        {
            if (PS2_LIKELY(runtime->eeCheckpointQuiet(cycles))) return false;
            sync();
            return runtime->eeCheckpointDue(cycles);
        }
        PS2_FORCEINLINE bool dispatch(uint32_t target, uint32_t source, uint32_t fall, PS2Runtime::GuestBranchKind kind, const char *name)
        { return runtime->dispatchGuestBranch(rdram, ctx, target, source, fall, kind, name); }
        // eenat (port/eenat/INTERFACE.md s. 3): LQ / SQ (low 4 address bits cleared), JAL / JALR through the dispatcher
        template <typename S> PS2_FORCEINLINE __m128i lq(uint32_t addr, uint32_t pc, S &&s) { return rd<__m128i>(addr & ~0xFu, pc, s); }
        template <typename S> PS2_FORCEINLINE void sq(uint32_t addr, __m128i v, uint32_t pc, S &&s) { wr<__m128i>(addr & ~0xFu, v, pc, s); }
        PS2_FORCEINLINE bool call(uint32_t target, uint32_t source, uint32_t fall)
        { return runtime->dispatchGuestBranch(rdram, ctx, target, source, fall, PS2Runtime::GuestBranchKind::DirectCall, "JAL"); }
        PS2_FORCEINLINE bool callr(uint32_t target, uint32_t source, uint32_t fall)
        { return runtime->dispatchGuestBranch(rdram, ctx, target, source, fall, PS2Runtime::GuestBranchKind::IndirectCall, "JALR"); }
        // eenat-PERF: JAL of a generated function, the function as an immediate (as the generated direct calls:
        // dispatchGuestBranch(DirectCall) without the table / call-cache load; an overridden target takes the table)
        PS2_FORCEINLINE bool callf(uint32_t target, uint32_t source, uint32_t fall, PS2Runtime::RecompiledFunction fn)
        { return runtime->dispatchDirectCall(rdram, ctx, fn, target, source, fall); }
        // BREAK (the GCC divide-by-zero guard `beql $tX, $zero; break 0, 7`): as the generated runtime->handleBreak
        PS2_FORCEINLINE void brk() { runtime->handleBreak(rdram, ctx); }
        // eenat-L00b: the EE timer registers as the generated runtime->memory().eeTimerLoad / eeTimerStore, and the
        // integer-overflow exception of ADD / ADDI / SUB / DADD... as the generated runtime->SignalException
        PS2_FORCEINLINE uint32_t hwread(uint32_t addr) { return runtime->memory().eeTimerLoad(addr); }
        PS2_FORCEINLINE bool hwwrite(uint32_t addr, uint32_t v) { return runtime->memory().eeTimerStore(addr, v); }
        PS2_FORCEINLINE void ovf() { runtime->SignalException(ctx, EXCEPTION_INTEGER_OVERFLOW); }
    };
#define EE1_SLOW(N, T)                                                                                            \
    template <> PS2_NOINLINE T realSlowRd<T>(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime, uint32_t addr, uint32_t pc) \
    {                                                                                                               \
        if (PS2Runtime::isSpecialAddress(addr))                                                                     \
        {                                                                                                           \
            if (const uint8_t *p = Ps2ScratchpadFastPtr(addr, sizeof(T))) { T v; std::memcpy(&v, p, sizeof(T)); return v; } \
            if (pc) ctx->pc = pc;                                                                                   \
            return runtime->Load##N(rdram, ctx, addr);                                                              \
        }                                                                                                           \
        return Ps2FastRead##N(rdram, addr);                                                                         \
    }                                                                                                               \
    template <> PS2_NOINLINE void realSlowWr<T>(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime, uint32_t addr, T v, uint32_t pc) \
    {                                                                                                               \
        if (PS2Runtime::isSpecialAddress(addr))                                                                     \
        {                                                                                                           \
            if (!Ps2WriteScratchpad<T>(addr, v)) { if (pc) ctx->pc = pc; runtime->Store##N(rdram, ctx, addr, v); } \
            return;                                                                                                 \
        }                                                                                                           \
        Ps2FastWrite##N(rdram, addr, v);                                                                            \
    }
    EE1_SLOW(8, uint8_t) EE1_SLOW(16, uint16_t) EE1_SLOW(32, uint32_t) EE1_SLOW(64, uint64_t) EE1_SLOW(128, __m128i)
#undef EE1_SLOW

} // namespace ee1

#define EE1_XF_REAL
#include "ee1xf_all.inc"
#undef EE1_XF_REAL
// eenat (port/eenat/gen_all.py, docs/ee-native-plan.md): the lots' native code, their plain oracles (dry) and glue
#if __has_include("eenat_all.inc")
#define EENAT_HAVE_LOTS 1
#define EENAT_ALL_REAL
#include "eenat_all.inc"
#undef EENAT_ALL_REAL
#endif

// ---- the recompiled originals, compiled a second time against the dry environment ---------------------------------
#pragma push_macro("READ8")
#pragma push_macro("READ16")
#pragma push_macro("READ32")
#pragma push_macro("READ64")
#pragma push_macro("READ128")
#pragma push_macro("WRITE8")
#pragma push_macro("WRITE16")
#pragma push_macro("WRITE32")
#pragma push_macro("WRITE64")
#pragma push_macro("WRITE128")
#pragma push_macro("FAST_READ8")
#pragma push_macro("FAST_READ16")
#pragma push_macro("FAST_READ32")
#pragma push_macro("FAST_READ64")
#pragma push_macro("FAST_READ128")
#pragma push_macro("FAST_WRITE8")
#pragma push_macro("FAST_WRITE16")
#pragma push_macro("FAST_WRITE32")
#pragma push_macro("FAST_WRITE64")
#pragma push_macro("FAST_WRITE128")
#pragma push_macro("PS2Runtime")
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
#define sub_0027CB48_0x27cb48 ee1DryOrig_0027CB48
#include "sub_0027CB48_0x27cb48.cpp"
#undef sub_0027CB48_0x27cb48
#define sub_0027CC00_0x27cc00 ee1DryOrig_0027CC00
#include "sub_0027CC00_0x27cc00.cpp"
#undef sub_0027CC00_0x27cc00
#define EE1_XF_DRY
#define EE1_DRY_MACROS
#define PS2_RL_DRY
#include "ee1xf_all.inc"
#undef PS2_RL_DRY
#undef EE1_DRY_MACROS
#undef EE1_XF_DRY
#ifdef EENAT_HAVE_LOTS
#define EENAT_ALL_DRY
#include "eenat_all.inc"
#undef EENAT_ALL_DRY
#endif
#pragma pop_macro("PS2Runtime")
#pragma pop_macro("FAST_WRITE128")
#pragma pop_macro("FAST_WRITE64")
#pragma pop_macro("FAST_WRITE32")
#pragma pop_macro("FAST_WRITE16")
#pragma pop_macro("FAST_WRITE8")
#pragma pop_macro("FAST_READ128")
#pragma pop_macro("FAST_READ64")
#pragma pop_macro("FAST_READ32")
#pragma pop_macro("FAST_READ16")
#pragma pop_macro("FAST_READ8")
#pragma pop_macro("WRITE128")
#pragma pop_macro("WRITE64")
#pragma pop_macro("WRITE32")
#pragma pop_macro("WRITE16")
#pragma pop_macro("WRITE8")
#pragma pop_macro("READ128")
#pragma pop_macro("READ64")
#pragma pop_macro("READ32")
#pragma pop_macro("READ16")
#pragma pop_macro("READ8")

namespace ee1
{
    // ---- 0x27CB48: walk a listener list and call each listener's handler (rank 3 in fights, profile.md 15) ---------
    // obj = a0 + 0x48: depth byte obj[0x80] += 1, a1 stored at obj[(int8)depth * 4]; node = *(a1 + 0x80) until node ==
    // a1 + 0x80; for each node whose entry id ((e[0] >> 16) & 0xFFF, e = *(node + 8)) differs from a1's id
    // (*(u16 *)(a1 + 2) & 0xFFF): listener = table 0x362C48[e[0] & 0xFFFF], handler = listener->vt (+0x20): call
    // vt[0x84] with a0 = listener + (s16)vt[0x80]. The loop's state lives in the guest frame (sp + 0 / sp + 4) as in
    // the original, so a handler that edits the list behaves the same.
    template <class Env>
    static void fn27CB48(Env &env, R5900Context *ctx)
    {
        using K = PS2Runtime::GuestBranchKind;
        uint64_t v0 = GPR_U64(ctx, 2), v1 = GPR_U64(ctx, 3), a0 = GPR_U64(ctx, 4), a1 = GPR_U64(ctx, 5),
                 a2 = GPR_U64(ctx, 6), s0 = GPR_U64(ctx, 16), sp = GPR_U64(ctx, 29), ra = GPR_U64(ctx, 31);
        auto sync = [&] {
            setLo(ctx, 2, v0); setLo(ctx, 3, v1); setLo(ctx, 4, a0); setLo(ctx, 5, a1); setLo(ctx, 6, a2);
            setLo(ctx, 16, s0); setLo(ctx, 29, sp); setLo(ctx, 31, ra);
        };
        auto reload = [&] {
            v0 = GPR_U64(ctx, 2); v1 = GPR_U64(ctx, 3); a0 = GPR_U64(ctx, 4); a1 = GPR_U64(ctx, 5); a2 = GPR_U64(ctx, 6);
            s0 = GPR_U64(ctx, 16); sp = GPR_U64(ctx, 29); ra = GPR_U64(ctx, 31);
        };
        if (ctx->pc == 0x27cb90u) goto loop;
        if (ctx->pc == 0x27cbd4u) goto next;
        ctx->pc = 0x27cb48u;
        sp = s32((uint32_t)sp - 0x30u);
        a0 = s32((uint32_t)a0 + 0x48u);
        env.template wr<__m128i>(((uint32_t)sp + 0x20u) & ~0xFu, GPR_VEC(ctx, 16), 0x27cb50u, sync);
        env.template wr<uint64_t>((uint32_t)sp + 0x10u, ra, 0x27cb54u, sync);
        v0 = env.template rd<uint8_t>((uint32_t)a0 + 0x80u, 0x27cb58u, sync);
        v0 = s32((uint32_t)v0 + 1u);
        a2 = s32((uint32_t)a1 + 0x80u);
        env.template wr<uint8_t>((uint32_t)a0 + 0x80u, (uint8_t)v0, 0x27cb64u, sync);
        v1 = s32((uint32_t)v0 << 24);
        env.template wr<uint32_t>((uint32_t)sp, (uint32_t)a2, 0x27cb6cu, sync);
        v1 = s32((uint32_t)((int32_t)(uint32_t)v1 >> 22));
        a0 = s32((uint32_t)a0 + (uint32_t)v1);
        v1 = s32(env.template rd<uint32_t>((uint32_t)a1 + 0x80u, 0x27cb78u, sync));
        env.template wr<uint32_t>((uint32_t)a0, (uint32_t)a1, 0x27cb7cu, sync);
        env.template wr<uint32_t>((uint32_t)sp + 4u, (uint32_t)v1, 0x27cb80u, sync);
        v0 = (uint32_t)env.template rd<uint16_t>((uint32_t)a1 + 2u, 0x27cb84u, sync);
        {
            const bool taken = v1 == a2;
            s0 = v0 & 0xFFFu;
            if (taken) goto exit;
        }
    loop:
        v0 = s32(env.template rd<uint32_t>((uint32_t)sp + 4u, 0x27cb90u, sync));
        a1 = s32(env.template rd<uint32_t>((uint32_t)v0 + 8u, 0x27cb94u, sync));
        v1 = s32(env.template rd<uint32_t>((uint32_t)a1, 0x27cb98u, sync));
        v0 = s32((uint32_t)v1 >> 16) & 0xFFFu;
        {
            const bool taken = v0 == s0;
            v1 &= 0xFFFFu;
            if (taken) goto next;
        }
        v0 = s32(0x362C48u);
        v1 = s32((uint32_t)v1 << 2);
        v1 = s32((uint32_t)v1 + (uint32_t)v0);
        v1 = s32(env.template rd<uint32_t>((uint32_t)v1, 0x27cbbcu, sync));
        v0 = s32(env.template rd<uint32_t>((uint32_t)v1 + 32u, 0x27cbc0u, sync));
        a0 = s32((uint32_t)(int32_t)(int16_t)env.template rd<uint16_t>((uint32_t)v0 + 128u, 0x27cbc4u, sync));
        v0 = s32(env.template rd<uint32_t>((uint32_t)v0 + 132u, 0x27cbc8u, sync));
        {
            const uint32_t target = (uint32_t)v0;
            ra = 0x27CBD4u;
            a0 = s32((uint32_t)v1 + (uint32_t)a0);
            sync();
            ctx->pc = target;
            if (!env.dispatch(target, 0x27CBCCu, 0x27CBD4u, K::IndirectCall, "JALR")) return;
            ctx->pc = 0x27CBD4u;
            reload();
        }
    next:
        v0 = s32(env.template rd<uint32_t>((uint32_t)sp + 4u, 0x27cbd8u, sync));
        v1 = s32(env.template rd<uint32_t>((uint32_t)sp, 0x27cbdcu, sync));
        v0 = s32(env.template rd<uint32_t>((uint32_t)v0, 0x27cbe0u, sync));
        {
            const bool taken = v0 != v1;
            ctx->pc = 0x27CBE8u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x27CBE4u;
            env.template wr<uint32_t>((uint32_t)sp + 4u, (uint32_t)v0, 0u, sync);
            ctx->in_delay_slot = false;
            if (taken)
            {
                ctx->pc = 0x27CB90u;
                sync(); // the scheduler may look at the context in a due checkpoint
                if (env.checkpoint(23u)) return;
                goto loop;
            }
        }
    exit:
        {
            const __m128i s0q = env.template rd<__m128i>(((uint32_t)sp + 0x20u) & ~0xFu, 0x27cbecu, sync);
            ra = env.template rd<uint64_t>((uint32_t)sp + 0x10u, 0x27cbf0u, sync);
            sync();
            ctx->r[16] = s0q;
            ctx->pc = 0x27CBF4u;
            const uint32_t target = (uint32_t)ra;
            setLo(ctx, 29, s32((uint32_t)sp + 0x30u));
            ctx->pc = target;
        }
    }

    static Stats g_st27CB48{"0x27CB48"};
    static PS2Runtime::RecompiledFunction g_orig27CB48 = nullptr;
    PS2_NOINLINE static void check27CB48(uint8_t *rdram, R5900Context *ctx)
    {
        ++g_st27CB48.calls;
        if (ctx->pc == 0x27cb48u)
        {
            static R5900Context a, b; // EE executor thread only
            a = *ctx; b = *ctx;
            g_dry = &g_dryA; g_dryA.reset();
            { DryEnv env{rdram, &a}; fn27CB48(env, &a); }
            g_dry = &g_dryB; g_dryB.reset();
            { DryRuntime dr; ee1DryOrig_0027CB48(rdram, &b, &dr); }
            g_dry = nullptr;
            compare(g_st27CB48, a, b, *ctx);
        }
        report(g_st27CB48);
    }
    static void native27CB48(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        if (PS2_UNLIKELY(mode() == 2)) check27CB48(rdram, ctx);
        RealEnv env{rdram, ctx, runtime};
        fn27CB48(env, ctx);
    }

    // ---- 0x27CC00: the pop of 0x27CB48 (rank 9 in fights): obj = a0 + 0x48, s0 = obj[(int8)depth * 4] (0 if the
    // depth byte is negative), depth -= 1; walk s0's list as 0x27CB48 and call vt[0x8C] (a0 = listener + (s16)vt[0x88])
    // of every listener whose id (*(u16 *)(e + 2) & 0xFFF, e = *(node + 8); table 0x362C48[id]) differs from s0's;
    // returns v0 = s0.
    template <class Env>
    static void fn27CC00(Env &env, R5900Context *ctx)
    {
        using K = PS2Runtime::GuestBranchKind;
        uint64_t v0 = GPR_U64(ctx, 2), v1 = GPR_U64(ctx, 3), a0 = GPR_U64(ctx, 4), s0 = GPR_U64(ctx, 16),
                 s1 = GPR_U64(ctx, 17), sp = GPR_U64(ctx, 29), ra = GPR_U64(ctx, 31);
        auto sync = [&] {
            setLo(ctx, 2, v0); setLo(ctx, 3, v1); setLo(ctx, 4, a0); setLo(ctx, 16, s0); setLo(ctx, 17, s1);
            setLo(ctx, 29, sp); setLo(ctx, 31, ra);
        };
        auto reload = [&] {
            v0 = GPR_U64(ctx, 2); v1 = GPR_U64(ctx, 3); a0 = GPR_U64(ctx, 4); s0 = GPR_U64(ctx, 16); s1 = GPR_U64(ctx, 17);
            sp = GPR_U64(ctx, 29); ra = GPR_U64(ctx, 31);
        };
        if (ctx->pc == 0x27cc60u) goto loop;
        if (ctx->pc == 0x27cc9cu) goto next;
        ctx->pc = 0x27cc00u;
        sp = s32((uint32_t)sp - 0x40u);
        a0 = s32((uint32_t)a0 + 0x48u);
        env.template wr<__m128i>(((uint32_t)sp + 0x30u) & ~0xFu, GPR_VEC(ctx, 16), 0x27cc08u, sync);
        env.template wr<__m128i>(((uint32_t)sp + 0x20u) & ~0xFu, GPR_VEC(ctx, 17), 0x27cc0cu, sync);
        env.template wr<uint64_t>((uint32_t)sp + 0x10u, ra, 0x27cc10u, sync);
        v0 = s32((uint32_t)(int32_t)(int8_t)env.template rd<uint8_t>((uint32_t)a0 + 0x80u, 0x27cc14u, sync));
        {
            const bool taken = (int64_t)v0 < 0;
            v0 = s32((uint32_t)v0 << 2);
            if (taken) goto zero;
        }
        v0 = s32((uint32_t)a0 + (uint32_t)v0);
        ctx->pc = 0x27CC28u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x27CC24u;
        s0 = s32(env.template rd<uint32_t>((uint32_t)v0, 0u, sync));
        ctx->in_delay_slot = false;
        goto have;
    zero:
        s0 = 0u;
    have:
        v0 = (uint32_t)env.template rd<uint8_t>((uint32_t)a0 + 0x80u, 0x27cc34u, sync);
        v1 = s32((uint32_t)s0 + 0x80u);
        v0 = s32((uint32_t)v0 - 1u);
        env.template wr<uint8_t>((uint32_t)a0 + 0x80u, (uint8_t)v0, 0x27cc40u, sync);
        v0 = (uint32_t)env.template rd<uint16_t>((uint32_t)s0 + 2u, 0x27cc44u, sync);
        env.template wr<uint32_t>((uint32_t)sp, (uint32_t)v1, 0x27cc48u, sync);
        s1 = v0 & 0xFFFu;
        v0 = s32(env.template rd<uint32_t>((uint32_t)s0 + 0x80u, 0x27cc50u, sync));
        {
            const bool taken = v0 == v1;
            ctx->pc = 0x27CC58u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x27CC54u;
            env.template wr<uint32_t>((uint32_t)sp + 4u, (uint32_t)v0, 0u, sync);
            ctx->in_delay_slot = false;
            if (taken) goto exit;
        }
    loop:
        v0 = s32(env.template rd<uint32_t>((uint32_t)sp + 4u, 0x27cc60u, sync));
        v0 = s32(env.template rd<uint32_t>((uint32_t)v0 + 8u, 0x27cc64u, sync));
        v0 = (uint32_t)env.template rd<uint16_t>((uint32_t)v0 + 2u, 0x27cc68u, sync);
        v1 = v0 & 0xFFFu;
        {
            const bool taken = v1 == s1;
            v0 = s32(0x360000u);
            if (taken) goto next;
        }
        v1 = s32((uint32_t)v1 << 2);
        v0 = s32((uint32_t)v0 + 11336u);
        v1 = s32((uint32_t)v1 + (uint32_t)v0);
        v1 = s32(env.template rd<uint32_t>((uint32_t)v1, 0x27cc84u, sync));
        v0 = s32(env.template rd<uint32_t>((uint32_t)v1 + 32u, 0x27cc88u, sync));
        a0 = s32((uint32_t)(int32_t)(int16_t)env.template rd<uint16_t>((uint32_t)v0 + 136u, 0x27cc8cu, sync));
        v0 = s32(env.template rd<uint32_t>((uint32_t)v0 + 140u, 0x27cc90u, sync));
        {
            const uint32_t target = (uint32_t)v0;
            ctx->pc = 0x27CC94u;
            ra = 0x27CC9Cu;
            a0 = s32((uint32_t)v1 + (uint32_t)a0);
            sync();
            ctx->pc = target;
            if (!env.dispatch(target, 0x27CC94u, 0x27CC9Cu, K::IndirectCall, "JALR")) return;
            ctx->pc = 0x27CC9Cu;
            reload();
        }
    next:
        v0 = s32(env.template rd<uint32_t>((uint32_t)sp + 4u, 0x27cca0u, sync));
        v1 = s32(env.template rd<uint32_t>((uint32_t)sp, 0x27cca4u, sync));
        v0 = s32(env.template rd<uint32_t>((uint32_t)v0, 0x27cca8u, sync));
        {
            const bool taken = v0 != v1;
            ctx->pc = 0x27CCB0u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x27CCACu;
            env.template wr<uint32_t>((uint32_t)sp + 4u, (uint32_t)v0, 0u, sync);
            ctx->in_delay_slot = false;
            if (taken)
            {
                ctx->pc = 0x27CC60u;
                sync(); // the scheduler may look at the context in a due checkpoint
                if (env.checkpoint(21u)) return;
                goto loop;
            }
        }
    exit:
        {
            v0 = s0;
            const __m128i s1q = env.template rd<__m128i>(((uint32_t)sp + 0x20u) & ~0xFu, 0x27ccb8u, sync);
            setLo(ctx, 2, v0); // the context as at 0x27ccbc for a slow path of the next load
            ctx->r[17] = s1q;
            s1 = GPR_U64(ctx, 17);
            const __m128i s0q = env.template rd<__m128i>(((uint32_t)sp + 0x30u) & ~0xFu, 0x27ccbcu, sync);
            ctx->r[16] = s0q;
            s0 = GPR_U64(ctx, 16);
            ra = env.template rd<uint64_t>((uint32_t)sp + 0x10u, 0x27ccc0u, sync);
            sync();
            ctx->pc = 0x27CCC4u;
            const uint32_t target = (uint32_t)ra;
            setLo(ctx, 29, s32((uint32_t)sp + 0x40u));
            ctx->pc = target;
        }
    }

    static Stats g_st27CC00{"0x27CC00"};
    PS2_NOINLINE static void check27CC00(uint8_t *rdram, R5900Context *ctx)
    {
        ++g_st27CC00.calls;
        if (ctx->pc == 0x27cc00u)
        {
            static R5900Context a, b; // EE executor thread only
            a = *ctx; b = *ctx;
            g_dry = &g_dryA; g_dryA.reset();
            { DryEnv env{rdram, &a}; fn27CC00(env, &a); }
            g_dry = &g_dryB; g_dryB.reset();
            { DryRuntime dr; ee1DryOrig_0027CC00(rdram, &b, &dr); }
            g_dry = nullptr;
            compare(g_st27CC00, a, b, *ctx);
        }
        report(g_st27CC00);
    }
    static void native27CC00(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        if (PS2_UNLIKELY(mode() == 2)) check27CC00(rdram, ctx);
        RealEnv env{rdram, ctx, runtime};
        fn27CC00(env, ctx);
    }

    // ---- 0x18ADD0: wait while the GS FINISH flag word 0x2D8104 is 1 (busy), a 20000-iteration countdown between
    // polls. As gow2_overrides' gow2CountdownSkip (0x186E08): the countdown iterations whose checkpoint fast path
    // passes anyway are taken in one step (EeScheduler::advanceQuietRepeated), so the poll / the next full checkpoint
    // comes at the same guest cycle with the same registers; the host sleeps at the scheduler's deadline instead of
    // spinning (rank 14 in fights, 58 % of it the checkpoint clock).
    static void paceProbe(uint8_t *rdram)
    {
        static const bool on = [] { const char *v = std::getenv("GOW_EE_PACE"); return v && v[0] == '1'; }();
        if (!on) return;
        static auto last = std::chrono::steady_clock::now();
        static double sumFields = 0.0; static uint64_t n = 0; static float minF = 1e9f, maxF = 0.0f;
        float step, scaled; uint32_t sb, sc;
        std::memcpy(&sb, rdram + 0x2D80D8u, 4); std::memcpy(&step, &sb, 4);
        std::memcpy(&sc, rdram + 0x2D80DCu, 4); std::memcpy(&scaled, &sc, 4);
        const float fields = step * 60.0f;
        sumFields += fields; ++n; if (fields < minF) minF = fields; if (fields > maxF) maxF = fields;
        const auto now = std::chrono::steady_clock::now();
        if (std::chrono::duration<double>(now - last).count() < 5.0) return;
        last = now;
        uint32_t target, flags; std::memcpy(&target, rdram + 0x2D80B8u, 4); std::memcpy(&flags, rdram + 0x2D80E0u, 4);
        std::fprintf(stderr, "[ee-pace] target_fps=%u flags=0x%x step_fields avg=%.3f min=%.3f max=%.3f scaled_step=%.5f polls=%llu\n",
                     target, flags, n ? sumFields / n : 0.0, minF, maxF, scaled, (unsigned long long)n);
        sumFields = 0.0; n = 0; minF = 1e9f; maxF = 0.0f;
    }
    static void native18ADD0(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        switch (ctx->pc) {
            case 0x18ade8u: goto label_18ade8;
            case 0x18adecu: goto label_18adec;
            default: break;
        }
        ctx->pc = 0x18add0u;
        paceProbe(rdram);
        SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)46 << 16));
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x2D8104u));
        {
            const bool branch_taken_0x18addc = (GPR_U64(ctx, 2) != GPR_U64(ctx, 3));
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 20000));
            if (branch_taken_0x18addc) goto label_18ae20;
        }
    label_18ade8:
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 0)));
    label_18adec:
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        {
            const bool branch_taken_0x18ae00 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x18ae00) {
                ctx->pc = 0x18ADECu;
                { // gow2-ee1: the countdown skip
                    const uint32_t pending = GPR_U32(ctx, 2);
                    const uint64_t taken = runtime->eeScheduler().advanceQuietRepeated(7u, pending - 1u);
                    SET_GPR_S32(ctx, 2, static_cast<int32_t>(pending - static_cast<uint32_t>(taken)));
                }
                if (runtime->eeCheckpointDue(7u)) return;
                goto label_18adec;
            }
        }
        { constexpr uint32_t ps2_gen_pc = 0x18ae0cu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 4294934788))); }
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        {
            const bool branch_taken_0x18ae14 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 2));
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 20000));
            if (branch_taken_0x18ae14) {
                ctx->pc = 0x18ADE8u;
                if (runtime->eeCheckpointDue(13u)) return;
                goto label_18ade8;
            }
        }
    label_18ae20:
        ctx->pc = 0x18AE20u;
        ctx->pc = GPR_U32(ctx, 31);
    }

} // namespace ee1
#define EE1_XF_GLUE
#include "ee1xf_all.inc"
#undef EE1_XF_GLUE
#ifdef EENAT_HAVE_LOTS
#define EENAT_ALL_GLUE
#include "eenat_all.inc"
#undef EENAT_ALL_GLUE
#endif
namespace ee1
{
    static void applyEe1(PS2Runtime &runtime)
    {
        const char *v = std::getenv("GOW_EE_NATIVE");
        const int m = g_mode = v ? std::atoi(v) : 1;
        std::fprintf(stderr, "[ee-native] GOW_EE_NATIVE=%d (0 recompiled, 1 native, 2 check)\n", m);
#ifdef EENAT_HAVE_LOTS
        eenat::applyLots(runtime, m); // the lots' natives (not with m == 0) and the capture wrappers (GOW_EENAT_CAPTURE)
#endif
        if (m == 0) return;
        if ((g_orig27CB48 = runtime.lookupFunction(0x0027CB48u)) != nullptr)
            for (const uint32_t a : {0x0027CB48u, 0x0027CB90u, 0x0027CBD4u}) runtime.replaceFunction(a, native27CB48);
        if (runtime.lookupFunction(0x0027CC00u) != nullptr)
            for (const uint32_t a : {0x0027CC00u, 0x0027CC60u, 0x0027CC9Cu}) runtime.replaceFunction(a, native27CC00);
        const char *xf = std::getenv("GOW_EE_XF");
        if (!(xf && xf[0] == '0')) applyXf(runtime);
        if (!std::getenv("GOW_DL_DIAG")) // GOW_DL_DIAG wraps 0x18ADD0 itself (gow2_overrides.cpp)
            for (const uint32_t a : {0x0018ADD0u, 0x0018ADE8u, 0x0018ADECu}) runtime.replaceFunction(a, native18ADD0);
    }
} // namespace ee1

PS2_REGISTER_GAME_OVERRIDE("God of War II (SCUS-97481) EE native (gow2-ee1)", "SCUS_974.81", 0x00100008u, 0u, ee1::applyEe1)
