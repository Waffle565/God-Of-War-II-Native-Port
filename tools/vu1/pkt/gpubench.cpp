// gow2-gpu2: worker-side cost of the GPU-vertex path (docs/history/gpu-vertex.md) on a recorded VIF1 stream (.vifr): the stream
// replayed as the game does (vu1pktFeed = parser + UNPACKs, vu1pktRun = the typed path / families), timed per part,
// the whole stream `reps` times (the session is made again for each pass). Run once with GOW_GPU_VTX=0 and once with 1.
// usage: gpubench <in.vifr> [reps]   -> feed ms / run ms per pass (best of reps)
#include "runtime/ps2_vu1.h"
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <vector>

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);
void *vu1pktCreate(const uint32_t *vifRegs23, const uint8_t *mem16k, const uint8_t *code16k);
bool vu1pktFeed(void *sp, const uint8_t *p, size_t n);
int vu1pktRun(void *sp, std::vector<uint8_t> &packets, uint32_t &reason, uint32_t &top, uint32_t &itop, uint32_t &pc, int &kind,
              int &path);
void vu1pktSyncCarried(void *sp, const uint8_t *memAfter);
void vu1pktGpuTimes(unsigned long long o[3]); // GOW_GPU_VTX_TIME=1

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: gpubench <in.vifr> [reps]\n"), 1;
    const int reps = argc > 2 ? std::atoi(argv[2]) : 3;
    // the stream into memory once
    FILE *f = std::fopen(argv[1], "rb");
    if (!f)
        return 1;
    uint32_t hdr[4];
    if (std::fread(hdr, 4, 4, f) != 4 || hdr[0] != 0x52464956u)
        return std::fprintf(stderr, "not a VIFR file\n"), 1;
    const uint32_t S = hdr[2], R = hdr[3];
    if (S != sizeof(VU1State) || R != 92u)
        return std::fprintf(stderr, "state size %u (here %zu) / regs %u\n", S, sizeof(VU1State), R), 1;
    struct Chunk
    {
        uint32_t kind;
        std::vector<uint8_t> p;
    };
    std::vector<Chunk> cs;
    for (;;)
    {
        uint32_t kh[2];
        if (std::fread(kh, 4, 2, f) != 2)
            break;
        Chunk c{kh[0], std::vector<uint8_t>(kh[1])};
        if (kh[1] && std::fread(c.p.data(), 1, kh[1], f) != kh[1])
            break;
        cs.push_back(std::move(c));
    }
    std::fclose(f);
    double bestFeed = 1e300, bestRun = 1e300;
    std::vector<uint8_t> pk;
    auto mem = std::make_unique<uint8_t[]>(16384);
    for (int rep = 0; rep < reps; ++rep)
    {
        void *sess = nullptr;
        double feedNs = 0, runNs = 0;
        long runs = 0;
        for (const Chunk &c : cs)
        {
            if (c.kind == 1u)
            {
                if (sess)
                {
                    const auto t0 = std::chrono::steady_clock::now();
                    vu1pktFeed(sess, c.p.data(), c.p.size());
                    feedNs += std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - t0).count();
                }
                continue;
            }
            if (c.kind != 2u)
                continue;
            if (!sess)
            {
                VU1State st;
                std::memcpy(&st, c.p.data() + 16, S);
                const uint32_t *vr = reinterpret_cast<const uint32_t *>(c.p.data() + 16 + S);
                const uint8_t *code = c.p.data() + 16 + S + R, *data = code + 16384;
                sess = vu1pktCreate(vr, data, code);
                std::memcpy(mem.get(), data, 16384);
                int k0;
                if (vu1natRunFamily(st, mem.get(), code, pk, k0))
                    vu1pktSyncCarried(sess, mem.get());
                continue;
            }
            const auto t0 = std::chrono::steady_clock::now();
            if (!vu1pktFeed(sess, nullptr, 0))
                return std::fprintf(stderr, "no MSCAL parsed\n"), 1;
            uint32_t reason, a, b, cc;
            int kn, path;
            pk.clear();
            vu1pktRun(sess, pk, reason, a, b, cc, kn, path);
            runNs += std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - t0).count();
            ++runs;
        }
        unsigned long long gt[3];
        vu1pktGpuTimes(gt);
        std::printf("pass %d: runs %ld feed %.2f ms run %.2f ms; GPU path: unpack tracking %.2f run start %.2f tags %.2f ms\n", rep,
                    runs, feedNs * 1e-6, runNs * 1e-6, gt[0] * 1e-6, gt[1] * 1e-6, gt[2] * 1e-6);
        bestFeed = std::min(bestFeed, feedNs), bestRun = std::min(bestRun, runNs);
    }
    std::printf("best: feed %.2f ms run %.2f ms total %.2f ms\n", bestFeed * 1e-6, bestRun * 1e-6, (bestFeed + bestRun) * 1e-6);
    return 0;
}
