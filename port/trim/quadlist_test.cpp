// gow2-trim: exhaustive check of vu1pkt::tv::meshu::quadList (ps2_vu1_pkt_mesh_unlit.inl) against the per-vertex loop it
// replaced (quadHit on the first / last qword of each vertex, the QuadTab of ps2_vu1_pkt_mesh.inl). quadlist_test.sh
// extracts the function's text from the inl into quadlist_fn.inc, so the real code is what is tested.
#include <bit>
#include <cstdint>
#include <cstdio>
constexpr uint32_t kMaxVerts = 256;
static uint8_t tab[1024];
static bool quadHit(uint32_t a) { return (tab[a & 1023u] & 1u) != 0u; }
#include "quadlist_fn.inc"
int main()
{
    for (uint32_t q = 0; q < 1024u; ++q)
        tab[q] = ((q >= 565u && q <= 571u) || (q >= 795u && q <= 801u)) ? 1u : 0u;
    uint64_t cases = 0, bad = 0, hits = 0;
    uint32_t a[kMaxVerts], b[kMaxVerts];
    for (uint32_t S = 1; S <= 32u; ++S)
        for (uint32_t a0 = 0; a0 < 1024u; ++a0)
            for (uint32_t n = 0; n <= kMaxVerts; ++n)
            {
                uint32_t k = 0;
                for (uint32_t j = 0; j < n; ++j)
                    if (quadHit(a0 + S * j) || quadHit(a0 + S * j + S - 1u))
                        a[k++] = j;
                const uint32_t m = quadList(a0, S, n, b);
                ++cases, hits += k;
                bool ok = m == k;
                for (uint32_t i = 0; ok && i < k; ++i)
                    ok = a[i] == b[i];
                if (!ok && bad++ < 5)
                    std::printf("BAD S=%u a0=%u n=%u: %u vs %u\n", S, a0, n, k, m);
            }
    std::printf("quadlist: cases %llu, hit vertices %llu, bad %llu\n", (unsigned long long)cases, (unsigned long long)hits, (unsigned long long)bad);
    return bad != 0;
}
