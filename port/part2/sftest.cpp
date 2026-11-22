// gpu-sprite (gow2-part2): the GLSL integer IEEE arithmetic (gs_mesh_kinds.cpp, "sf-begin" .. "sf-end") compiled as C++ and
// compared with the CPU's own add / mul / div / sqrt under both modes the GS threads run in (nearest and toward zero, both
// with FTZ + DAZ). build / run: sftest.sh [count] [seed]
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <xmmintrin.h>
using uint = uint32_t;
#include "sf_gen.inc"

static float fb(uint b) { float f; std::memcpy(&f, &b, 4); return f; }
static uint bf(float f) { uint b; std::memcpy(&b, &f, 4); return b; }
int main(int argc, char **argv)
{
    const uint64_t n = argc > 1 ? std::strtoull(argv[1], nullptr, 0) : 20000000ull;
    std::mt19937_64 rng(argc > 2 ? std::strtoull(argv[2], nullptr, 0) : 777ull);
    // operands: random finite bits (edge exponents, mantissa runs), multiples of 1 / 16 below 8192 (pixel / texel
    // coordinates), small integers, and near-equal pairs for the subtractions
    const auto pick = [&]() -> uint
    {
        const uint64_t r = rng();
        const uint s = static_cast<uint>(r >> 63) << 31;
        switch ((r >> 56) & 7u)
        {
        case 0:
        case 1: return s | bf(static_cast<float>(static_cast<uint>(r) & 0x1FFFFu) / 16.0f);
        case 2: return s | bf(static_cast<float>(static_cast<uint>(r) & 0xFFu));
        default: break;
        }
        uint m = static_cast<uint>(r) & 0x7FFFFFu, e = static_cast<uint>(r >> 24) & 0xFFu;
        switch ((r >> 40) & 7u)
        {
        case 0: m = 0; break;
        case 1: m = 0x7FFFFFu; break;
        case 2: m &= 0x7F0000u; break;
        case 3: m |= 0x7FFF00u; break;
        default: break;
        }
        switch ((r >> 44) & 7u)
        {
        case 0: e = (r >> 48) & 3u; break;
        case 1: e = 252u + ((r >> 48) & 3u); break;
        case 2: case 3: e = 110u + ((r >> 48) & 31u); break;
        default: break;
        }
        if (e == 255u)
            e = 254u;
        return s | e << 23 | m;
    };
    uint64_t bad[2][4] = {};
    for (int mode = 0; mode < 2; ++mode)
    {
        const bool rn = mode == 0;
        _mm_setcsr((_mm_getcsr() & ~0x6000u) | (rn ? 0u : 0x6000u) | 0x8000u | 0x0040u);
        for (uint64_t i = 0; i < n; ++i)
        {
            uint a = pick(), b = pick();
            if ((i & 3u) == 0u) // near-equal operands
                b = (a ^ ((rng() & 1u) << 31)) + static_cast<uint>(rng() % 9u) - 4u;
            if (((b >> 23) & 0xFFu) == 255u)
                b = a;
            volatile float x = fb(a), y = fb(b);
            const uint want[4] = {bf(x + y), bf(x * y), bf(y == 0.0f ? x : x / y), bf(std::sqrt(std::fabs(x)))};
            const uint got[4] = {sfAdd(a, b, rn), sfMul(a, b, rn), y == 0.0f ? a : sfDiv(a, b, rn), sfSqrt(a & 0x7FFFFFFFu, rn)};
            for (int k = 0; k < 4; ++k)
                if (want[k] != got[k] && !(std::isnan(fb(want[k])) && std::isnan(fb(got[k]))))
                    if (++bad[mode][k] <= 6)
                        std::printf("BAD %s %s %08x %08x: sf %08x cpu %08x\n", rn ? "rn" : "rz", k == 0 ? "add" : k == 1 ? "mul" : k == 2 ? "div" : "sqrt",
                                    a, b, got[k], want[k]);
        }
    }
    std::printf("sftest %llu per mode: rn add %llu mul %llu div %llu sqrt %llu | rz add %llu mul %llu div %llu sqrt %llu bad\n", (unsigned long long)n,
                (unsigned long long)bad[0][0], (unsigned long long)bad[0][1], (unsigned long long)bad[0][2], (unsigned long long)bad[0][3],
                (unsigned long long)bad[1][0], (unsigned long long)bad[1][1], (unsigned long long)bad[1][2], (unsigned long long)bad[1][3]);
    return 0;
}
