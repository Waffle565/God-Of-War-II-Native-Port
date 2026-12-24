// bench driver (aarch64-linux, run under qemu-aarch64): replays a lot's capture records through bench_fns
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <vector>
#include <time.h>
struct R5900Context;
struct PS2Runtime;
extern "C" {
struct BFn { uint32_t entry; void (*fn)(uint8_t *, R5900Context *, PS2Runtime *); };
extern BFn bench_fns[]; extern int bench_nfns;
void *bench_runtime(); void bench_reset(); uint64_t bench_ncalls(); uint32_t bench_ctxsize(); void bench_setspr(uint8_t *);
}
static double now() { timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec * 1e-9; }
int main(int argc, char **argv)
{
    const int reps = atoi(argv[1]), maxrec = atoi(argv[2]);
    uint8_t *ram = (uint8_t *)aligned_alloc(64, 32u << 20); memset(ram, 0, 32u << 20);
    alignas(64) static uint8_t spr[16384]; bench_setspr(spr);
    PS2Runtime *rt = (PS2Runtime *)bench_runtime();
    const uint32_t cs = bench_ctxsize();
    std::vector<uint8_t> ctx(cs + 64); uint8_t *cx = (uint8_t *)(((uintptr_t)ctx.data() + 63) & ~(uintptr_t)63);
    double tsum[16] = {}; long nrec[16] = {}; uint64_t ncall[16] = {};
    for (int a = 3; a < argc; ++a)
    {
        FILE *f = fopen(argv[a], "rb"); if (!f) { perror(argv[a]); return 1; }
        uint32_t h[4]; uint64_t k; uint32_t rb[2];
        std::vector<uint8_t> c(cs), rd;
        while (fread(h, 4, 4, f) == 4 && fread(&k, 8, 1, f) == 1 && fread(rb, 4, 2, f) == 2)
        {
            if (h[0] != 0x31434E45u || h[2] != cs) { fprintf(stderr, "bad record (ctx size %u vs %u)\n", h[2], cs); return 1; }
            fread(c.data(), 1, cs, f); rd.resize(rb[0]); fread(rd.data(), 1, rb[0], f);
            int fi = -1; for (int i = 0; i < bench_nfns; ++i) if (bench_fns[i].entry == h[1]) fi = i;
            if (fi < 0 || nrec[fi] >= maxrec) continue;
            for (int r = 0; r < reps; ++r)
            {
                for (size_t o = 0; o < rd.size();)
                {
                    uint32_t ad, sz; memcpy(&ad, &rd[o], 4); memcpy(&sz, &rd[o + 4], 4);
                    if (ad < (32u << 20)) memcpy(ram + ad, &rd[o + 8], sz);
                    else if ((ad & 0x7FFFFFFFu) - 0x70000000u < 16384u) memcpy(spr + ((ad & 0x7FFFFFFFu) - 0x70000000u), &rd[o + 8], sz);
                    o += 8 + sz;
                }
                memcpy(cx, c.data(), cs); bench_reset();
                const double t0 = now();
                bench_fns[fi].fn(ram, (R5900Context *)cx, rt);
                tsum[fi] += now() - t0; ncall[fi] += bench_ncalls();
            }
            ++nrec[fi];
        }
        fclose(f);
    }
    double tot = 0;
    for (int i = 0; i < bench_nfns; ++i)
    {
        if (!nrec[i]) continue;
        printf("0x%06X records %4ld  us/run %8.3f  dispatches/run %7.1f\n", bench_fns[i].entry, nrec[i], 1e6 * tsum[i] / (nrec[i] * reps), (double)ncall[i] / (nrec[i] * reps));
        tot += tsum[i];
    }
    printf("total s %.3f\n", tot);
}
