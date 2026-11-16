// gow2-gpu11: exhaustive check of the raw-vertex shader's Z conversion (kVsRawSource zUnit, written here with the
// same 32-bit integer operations) against the CPU conversion of addVertexC: float(min(double(z & mask) / zmax, 1.0)).
// usage: ztest [n ...] (default 16 24 32): prints the mismatches per Z format
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
static int findMSB(uint32_t z) { return 31 - __builtin_clz(z); }
static float bitsf(uint32_t b) { float f; memcpy(&f, &b, 4); return f; }
// the shader's zInt: the integer a double holds (GSVertex z: 0..2^32-1), from its two 32-bit words
static uint32_t zInt(uint32_t lo, uint32_t hi)
{
    const uint32_t e = (hi >> 20) & 0x7FFu;
    if (e < 1023u) return 0u;
    const uint32_t sh = e - 1023u, top = hi & 0xFFFFFu; // 2^sh * 1.m, sh 0..31; top = the first 20 bits of m
    const uint32_t frac = sh == 0u ? 0u : sh <= 20u ? top >> (20u - sh) : (top << (sh - 20u)) | (lo >> (52u - sh));
    return (1u << sh) | frac;
}
// the shader's function, line by line
static float zUnit(uint32_t z, uint32_t n)
{
    const uint32_t zmax = n == 32u ? 0xFFFFFFFFu : (1u << n) - 1u;
    if (n != 32u) z &= zmax;
    if (z == 0u) return 0.0f;
    if (n == 32u)
    {
        // the CPU's zmax is the float 4294967295.0f = 2^32: z * 2^-32 rounded to nearest even
        const uint32_t L = (uint32_t)findMSB(z);
        uint32_t m = L <= 23u ? z << (23u - L) : z >> (L - 23u), up = 0u;
        if (L > 23u)
        {
            const uint32_t sh = L - 23u, rem = z & ((1u << sh) - 1u), half = 1u << (sh - 1u);
            up = (rem > half || (rem == half && (m & 1u) != 0u)) ? 1u : 0u;
        }
        return bitsf(((127u + L - 33u) << 23) + m + up);
    }
    if (z >= zmax) return 1.0f;
    // the expansion of z / (2^n - 1) is z repeated in n-bit blocks; hi:lo = its first 64 bits after the point
    uint32_t hi, lo;
    if (n == 32u) { hi = z; lo = z; }
    else if (n == 24u) { hi = (z << 8) | (z >> 16); lo = (z << 16) | (z >> 8); }
    else { hi = (z << 16) | z; lo = hi; }
    const uint32_t L = (uint32_t)findMSB(z), p1 = n - L;   // leading one at position p1 (1-based after the point)
    const uint32_t s = 40u - p1;                            // bit index of position p1 + 24 (the round bit) in hi:lo
    const uint32_t t = s >= 32u ? hi >> (s - 32u) : (hi << (32u - s)) | (lo >> s);
    const uint32_t m = (t >> 1) & 0x7FFFFFu, r = t & 1u;
    return bitsf(((127u - p1) << 23) + m + r);
}
static float cpu(uint32_t z, uint32_t n)
{
    const float zmax = n == 16 ? 65535.0f : n == 24 ? 16777215.0f : 4294967295.0f;
    double zq = (double)z;
    if (zmax < 4294967295.0f) zq = (double)((uint64_t)zq & (zmax < 70000.0f ? 0xFFFFull : 0xFFFFFFull));
    return (float)(zq / zmax < 1.0 ? zq / zmax : 1.0);
}
int main(int argc, char **argv)
{
    int ns[3] = {16, 24, 32}, cnt = 3;
    if (argc > 1) { cnt = argc - 1; for (int i = 0; i < cnt; ++i) ns[i] = atoi(argv[i + 1]); }
    for (int k = 0; k < cnt; ++k)
    {
        const uint32_t n = (uint32_t)ns[k];
        uint64_t bad = 0, end = n == 32 ? (1ull << 32) : (1ull << n) + 5000; // past the mask too
        for (uint64_t z = 0; z < end; ++z)
        {
            const double d = (double)(uint32_t)z;
            uint32_t w[2];
            memcpy(w, &d, 8);
            const float a = zUnit(zInt(w[0], w[1]), n), b = cpu((uint32_t)z, n);
            if (memcmp(&a, &b, 4) != 0 && ++bad <= 10)
                printf("n=%u z=%llu shader %.9g cpu %.9g\n", n, (unsigned long long)z, a, b);
        }
        printf("n=%u: %llu mismatches of %llu\n", n, (unsigned long long)bad, (unsigned long long)end);
    }
    return 0;
}
