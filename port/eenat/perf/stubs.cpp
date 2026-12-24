// bench: a fake runtime (calls return at once with ctx->pc = fall, checkpoints quiet, special addresses read 0)
#include <stdexcept>
#include <cstring>
#include "ps2_runtime_macros.h"
#include "ps2_runtime.h"
bool g_ps2EeVuAccOn = false;
static uint64_t g_calls, g_full;
static const uint64_t kCallLimit = 4000;
bool PS2Runtime::dispatchGuestBranch(uint8_t *, R5900Context *ctx, uint32_t target, uint32_t, uint32_t fall, GuestBranchKind kind, const char *)
{
    ++g_calls;
    const bool call = kind == GuestBranchKind::DirectCall || kind == GuestBranchKind::IndirectCall;
    ctx->pc = call ? fall : target;
    return call && g_calls < kCallLimit;
}
bool PS2Runtime::dispatchDirectCall(uint8_t *rdram, R5900Context *ctx, RecompiledFunction, uint32_t target, uint32_t source, uint32_t fall)
{ return dispatchGuestBranch(rdram, ctx, target, source, fall, GuestBranchKind::DirectCall, "JAL"); }
bool PS2Runtime::eeCheckpointDueFull(uint32_t) { return ++g_full > 4; }
uint8_t PS2Runtime::Load8(uint8_t *, R5900Context *, uint32_t) { return 0; }
uint16_t PS2Runtime::Load16(uint8_t *, R5900Context *, uint32_t) { return 0; }
uint32_t PS2Runtime::Load32(uint8_t *, R5900Context *, uint32_t) { return 0; }
uint64_t PS2Runtime::Load64(uint8_t *, R5900Context *, uint32_t) { return 0; }
__m128i PS2Runtime::Load128(uint8_t *, R5900Context *, uint32_t) { return _mm_setzero_si128(); }
void PS2Runtime::Store8(uint8_t *, R5900Context *, uint32_t, uint8_t) {}
void PS2Runtime::Store16(uint8_t *, R5900Context *, uint32_t, uint16_t) {}
void PS2Runtime::Store32(uint8_t *, R5900Context *, uint32_t, uint32_t) {}
void PS2Runtime::Store64(uint8_t *, R5900Context *, uint32_t, uint64_t) {}
void PS2Runtime::Store128(uint8_t *, R5900Context *, uint32_t, __m128i) {}
namespace bench {
    struct ClockTag { using type = EeCheckpointClock PS2Runtime::*; friend type clockMember(ClockTag); };
    template <typename Tag, typename Tag::type M> struct ClockRob { friend typename Tag::type clockMember(Tag) { return M; } };
    template struct ClockRob<ClockTag, &PS2Runtime::m_eeClock>;
}
extern "C" {
alignas(64) static unsigned char g_rtbuf[sizeof(PS2Runtime)];
void *bench_runtime()
{
    PS2Runtime *rt = reinterpret_cast<PS2Runtime *>(g_rtbuf);
    EeCheckpointClock &c = rt->*clockMember(bench::ClockTag{});
    c.quietCycles = ~0ull >> 2; c.limitsChanged.store(false); c.checkpointPending.store(false);
    return rt;
}
void bench_reset() { g_calls = 0; g_full = 0; }
uint64_t bench_ncalls() { return g_calls; }
uint32_t bench_ctxsize() { return (uint32_t)sizeof(R5900Context); }
void bench_setspr(uint8_t *p) { ps2SetScratchpadHostPtr(p); }
}
