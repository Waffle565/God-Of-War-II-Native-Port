// gpu-mile3 (copy of port/part2/svtest.cpp + svAddF / svSubF vs vu1n add / sub). gpu-part2 (gow2-part2): the GLSL integer VU arithmetic (gs_mesh_kinds.cpp, "sv-begin" .. "sv-end") compiled as C++ and
// compared with vu1n (the worker's own operations) under the worker's MXCSR (RZ + FTZ + DAZ). build / run: svtest.sh
#include "runtime/ps2_vu1_native.h"
#include <bit>
#include <cstdio>
#include <random>
using uint = uint32_t;
struct uvec2
{
    uint x, y;
    uvec2() = default;
    uvec2(uint a, uint b) : x(a), y(b) {}
};
struct uvec3
{
    uint x, y, z;
    uvec3() = default;
    uvec3(uint a, uint b, uint c) : x(a), y(b), z(c) {}
};
static int findMSB(uint v) { return v ? static_cast<int>(std::bit_width(v)) - 1 : -1; }
#include "sv_gen.inc"

static float fb(uint b) { float f; std::memcpy(&f, &b, 4); return f; }
static uint bf(float f) { uint b; std::memcpy(&b, &f, 4); return b; }
static uint lane0(__m128 v) { return bf(_mm_cvtss_f32(v)); }
static uint refMul(uint a, uint b) { return lane0(vu1n::clampv(_mm_mul_ps(vu1n::nrm(_mm_set1_ps(fb(a))), vu1n::nrm(_mm_set1_ps(fb(b)))))); }
static uint refAdd(uint a, uint b) { return lane0(vu1n::clampv(_mm_add_ps(vu1n::nrm(_mm_set1_ps(fb(a))), vu1n::nrm(_mm_set1_ps(fb(b)))))); }
static uint refSub(uint a, uint b) { return lane0(vu1n::clampv(_mm_sub_ps(vu1n::nrm(_mm_set1_ps(fb(a))), vu1n::nrm(_mm_set1_ps(fb(b)))))); }
static uint refDiv(uint a, uint b) { return bf(vu1n::divv(fb(a), fb(b))); }
template <bool Sub, int M>
static uint refMadd(uint x, uint s, uint t)
{
    __m128 raw;
    return lane0(vu1n::maddcM<Sub, M>(_mm_set1_ps(fb(x)), vu1n::nrm(_mm_set1_ps(fb(s))), vu1n::nrm(_mm_set1_ps(fb(t))), raw));
}
// 4 lanes, DEST M (SSE order): the lanes of maddcM<Sub, M> from svFmac (any bad lane in M: every lane its exact value)
template <bool Sub, int M>
static bool lanesOk(const uint *x, const uint *s, const uint *t, uint64_t &badN)
{
    alignas(16) uint ax[4], as[4], at[4], out[4];
    for (int l = 0; l < 4; ++l)
        ax[l] = x[l], as[l] = s[l], at[l] = t[l];
    __m128 raw;
    const __m128 r = vu1n::maddcM<Sub, M>(_mm_load_ps(reinterpret_cast<float *>(ax)), vu1n::nrm(_mm_load_ps(reinterpret_cast<float *>(as))),
                                          vu1n::nrm(_mm_load_ps(reinterpret_cast<float *>(at))), raw);
    _mm_store_ps(reinterpret_cast<float *>(out), r);
    uvec3 f[4];
    bool any = false;
    for (int l = 0; l < 4; ++l)
        if (M & (1 << l))
            f[l] = svFmac(x[l], Sub ? s[l] ^ 0x80000000u : s[l], t[l]), any = any || f[l].z != 0u;
    bool ok = true;
    for (int l = 0; l < 4; ++l)
        if (M & (1 << l))
        {
            const uint g = any ? f[l].y : f[l].x;
            if (g != out[l])
            {
                ok = false;
                if (++badN <= 8)
                    std::printf("BAD lanes M%d lane %d %08x %08x %08x: sv %08x vu1n %08x (any %d)\n", M, l, x[l], s[l], t[l], g, out[l], any ? 1 : 0);
            }
        }
    return ok;
}
int main(int argc, char **argv)
{
    _mm_setcsr((_mm_getcsr() & ~0x6000u) | 0x6000u | 0x8000u | 0x0040u);
    const uint64_t n = argc > 1 ? std::strtoull(argv[1], nullptr, 0) : 20000000ull;
    std::mt19937_64 rng(argc > 2 ? std::strtoull(argv[2], nullptr, 0) : 12345ull);
    // operands: random bits, exponents biased to the edges (0, 1, 2, 125-129, 252-255), mantissas with runs of 0 / 1
    const auto pick = [&](int mode) -> uint
    {
        uint64_t r = rng();
        uint s = static_cast<uint>(r >> 63) << 31, m = static_cast<uint>(r) & 0x7FFFFFu;
        switch ((r >> 40) & 7u)
        {
        case 0: m = 0; break;
        case 1: m = 0x7FFFFFu; break;
        case 2: m &= 0x7F0000u; break;
        case 3: m |= 0x7FFF00u; break;
        default: break;
        }
        uint e;
        static const uint edge[] = {0, 1, 2, 3, 125, 126, 127, 128, 129, 252, 253, 254, 255};
        if (mode == 0 || ((r >> 32) & 3u) == 0u)
            e = static_cast<uint>((r >> 23) & 0xFFu);
        else if (((r >> 32) & 3u) == 1u)
            e = edge[((r >> 44) & 0xFFu) % 13u];
        else // near a centre exponent (the products / sums that underflow or cancel)
            e = static_cast<uint>(std::clamp<int>(static_cast<int>(mode) + static_cast<int>((r >> 48) & 63u) - 32, 0, 255));
        return s | e << 23 | m;
    };
    uint64_t bad[5] = {}, cnt[5] = {}, addN = 0, addBad = 0;
    const auto rep = [&](int k, const char *what, uint a, uint b, uint c, uint got, uint want)
    {
        if (++bad[k] <= 8)
            std::printf("BAD %s %08x %08x %08x: sv %08x vu1n %08x\n", what, a, b, c, got, want);
    };
    for (uint64_t i = 0; i < n; ++i)
    {
        const int mode = static_cast<int>(i % 5u);
        // centres: 0 random; 1 products around FLT_MIN (s, t around 63, acc around 1-3); 2 acc ~ -product (cancellation);
        // 3 around 127 (the axes' projection: projOff.z ~ FLT_MIN * w); 4 huge
        uint s, t, x;
        if (mode == 0)
            s = pick(0), t = pick(0), x = pick(0);
        else if (mode == 1)
            s = pick(63), t = pick(63), x = pick(2);
        else if (mode == 2)
        {
            s = pick(100), t = pick(100);
            const uint p = refMul(s, t);
            x = (p ^ 0x80000000u) + static_cast<uint>(static_cast<int>(rng() % 9u) - 4);
            if (rng() & 1u)
                x = pick(70);
        }
        else if (mode == 3)
            s = pick(127 - 20), t = pick(127 - 100), x = pick(1 + (rng() & 7u));
        else
            s = pick(200), t = pick(190), x = pick(254);
        ++cnt[0];
        if (const uint g = svMadd(x, s, t), w = refMadd<false, 15>(x, s, t); g != w)
            rep(0, "madd", x, s, t, g, w);
        ++cnt[1];
        if (const uint g = svMadd(x, s ^ 0x80000000u, t), w = refMadd<true, 1>(x, s, t); g != w)
            rep(1, "msub", x, s, t, g, w);
        ++cnt[2];
        if (const uint g = svMul(s, t), w = refMul(s, t); g != w)
            rep(2, "mul", s, t, 0, g, w);
        ++cnt[3];
        if (const uint g = svDiv(s, t), w = refDiv(s, t); g != w)
            rep(3, "div", s, t, 0, g, w);
        ++cnt[4];
        if (const uint g = svMadd(x, s, t), w = refMadd<false, 1>(x, s, t); g != w)
            rep(4, "madd1", x, s, t, g, w);
        ++addN;
        if (const uint g = svAddF(x, s), w = refAdd(x, s); g != w && ++addBad <= 8)
            std::printf("BAD add %08x %08x: sv %08x vu1n %08x\n", x, s, g, w);
        const uint y = mode == 2 ? (x ^ 0x80000000u) + static_cast<uint>(static_cast<int>(rng() % 5u) - 2) : t;
        if (const uint g = svSubF(x, y), w = refSub(x, y); g != w && ++addBad <= 8)
            std::printf("BAD sub %08x %08x: sv %08x vu1n %08x\n", x, y, g, w);
        // vectors: lane 0 this one, lanes 1-3 the previous iterations' (a denormal-product lane beside normal ones)
        static uint vx[4], vs[4], vt[4];
        vx[3] = vx[2], vs[3] = vs[2], vt[3] = vt[2], vx[2] = vx[1], vs[2] = vs[1], vt[2] = vt[1], vx[1] = vx[0], vs[1] = vs[0], vt[1] = vt[0];
        vx[0] = x, vs[0] = s, vt[0] = t;
        ++cnt[4];
        lanesOk<false, 7>(vx, vs, vt, bad[4]);
        lanesOk<true, 15>(vx, vs, vt, bad[4]);
        lanesOk<false, 14>(vx, vs, vt, bad[4]);
    }
    std::printf("madd %llu/%llu msub %llu/%llu mul %llu/%llu div %llu/%llu madd(M1) %llu/%llu bad\n", (unsigned long long)bad[0],
                (unsigned long long)cnt[0], (unsigned long long)bad[1], (unsigned long long)cnt[1], (unsigned long long)bad[2],
                (unsigned long long)cnt[2], (unsigned long long)bad[3], (unsigned long long)cnt[3], (unsigned long long)bad[4],
                (unsigned long long)cnt[4]);
    std::printf("add/sub %llu/%llu bad\n", (unsigned long long)addBad, (unsigned long long)addN * 2u);
    return (addBad | bad[0] | bad[1] | bad[2] | bad[3] | bad[4]) ? 1 : 0;
}
