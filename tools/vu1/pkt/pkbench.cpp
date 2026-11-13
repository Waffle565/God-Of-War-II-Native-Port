// gow2-pktt: speed of the packet path's two forms on a recorded VIF1 stream (.vifr): at every MSCAL the pending run is
// timed through the typed decoder (path 1, kinds 2 / 3 / 11 / 12) and through its family (path 2) on copies of the carried
// state (vu1pktBench), the packets of the two compared, then the run is applied normally (vu1pktRun).
// usage: pkbench <in.vifr> [max runs] [reps]   -> per kind: runs, typed ns / run, family ns / run, packet mismatches
#include "runtime/ps2_vu1.h"
#include <cstdio>
#include <cstdlib>
#include <chrono>
#include <cstring>
#include <map>
#include <memory>
#include <vector>

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);
void *vu1pktCreate(const uint32_t *vifRegs23, const uint8_t *mem16k, const uint8_t *code16k);
bool vu1pktFeed(void *sp, const uint8_t *p, size_t n);
int vu1pktRun(void *sp, std::vector<uint8_t> &packets, uint32_t &reason, uint32_t &top, uint32_t &itop, uint32_t &pc, int &kind,
              int &path);
void vu1pktSyncCarried(void *sp, const uint8_t *memAfter);
double vu1pktBench(void *sp, int path, int reps, int &kind, std::vector<uint8_t> &pk);

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: pkbench <in.vifr> [max runs] [reps]\n"), 1;
    FILE *f = std::fopen(argv[1], "rb");
    if (!f)
        return 1;
    const long maxRuns = argc > 2 ? std::atol(argv[2]) : 1L << 40;
    const int reps = argc > 3 ? std::atoi(argv[3]) : 5;
    uint32_t hdr[4];
    if (std::fread(hdr, 4, 4, f) != 4 || hdr[0] != 0x52464956u)
        return std::fprintf(stderr, "not a VIFR file\n"), 1;
    const uint32_t S = hdr[2], R = hdr[3];
    if (S != sizeof(VU1State) || R != 92u)
        return std::fprintf(stderr, "state size %u (here %zu) / regs %u\n", S, sizeof(VU1State), R), 1;
    std::vector<uint8_t> payload, pkT, pkF, pk;
    void *sess = nullptr;
    long run = 0;
    struct K { unsigned long long runs = 0, typed = 0, mism = 0; double tns = 0, fnsT = 0, fns = 0; };
    std::map<int, K> by;
    auto mem = std::make_unique<uint8_t[]>(16384);
    double feedNs = 0; // parser + UNPACKs into the carried state (vu1pktFeed of the stream's VIF data)
    for (;;)
    {
        uint32_t kh[2];
        if (std::fread(kh, 4, 2, f) != 2)
            break;
        payload.resize(kh[1]);
        if (kh[1] && std::fread(payload.data(), 1, kh[1], f) != kh[1])
            break;
        if (kh[0] == 1u)
        {
            if (sess)
            {
                const auto t0 = std::chrono::steady_clock::now();
                vu1pktFeed(sess, payload.data(), payload.size());
                feedNs += std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - t0).count();
            }
            continue;
        }
        if (kh[0] != 2u)
            continue;
        VU1State st;
        std::memcpy(&st, payload.data() + 16, S);
        const uint32_t *vr = reinterpret_cast<const uint32_t *>(payload.data() + 16 + S);
        const uint8_t *code = payload.data() + 16 + S + R, *data = code + 16384;
        if (!sess)
        {
            sess = vu1pktCreate(vr, data, code);
            std::memcpy(mem.get(), data, 16384);
            VU1State s0 = st;
            int k0;
            if (vu1natRunFamily(s0, mem.get(), code, pk, k0))
                vu1pktSyncCarried(sess, mem.get());
            ++run;
            continue;
        }
        if (!vu1pktFeed(sess, nullptr, 0))
            return std::fprintf(stderr, "run %ld: no MSCAL parsed\n", run), 1;
        int kind = -1;
        // PKB_TYPED_ONLY=1 (gow2-nat24): no family timing (a perf profile of the typed path only; family_us reads 0)
        static const int onlyKind = std::getenv("PKB_KIND") ? std::atoi(std::getenv("PKB_KIND")) : -1;
        static const bool famOnly = std::getenv("PKB_FAMILY_ONLY") && std::atoi(std::getenv("PKB_FAMILY_ONLY"));
        static const bool typedOnly = std::getenv("PKB_TYPED_ONLY") && std::atoi(std::getenv("PKB_TYPED_ONLY"));
        double fns = typedOnly ? (vu1pktBench(sess, 2, 0, kind, pkF), 0.0) : vu1pktBench(sess, 2, 0, kind, pkF);
        if (!typedOnly && (onlyKind < 0 || kind == onlyKind))
            fns = vu1pktBench(sess, 2, reps, kind, pkF);
        K &k = by[kind];
        ++k.runs;
        if (fns >= 0)
            k.fns += fns;
        // PKB_KIND=<k> (gow2-nat24): time only kind k (a perf profile of one kind); PKB_FAMILY_ONLY=1: no typed timing
        if (kind >= 2 && kind <= 35 && !famOnly && (onlyKind < 0 || kind == onlyKind)) // the typed decoders' kinds (vu1pkt::typedKind)
        {
            int k2;
            const double tns = vu1pktBench(sess, 1, reps, k2, pkT);
            if (tns >= 0)
            {
                ++k.typed, k.tns += tns, k.fnsT += fns;
                k.mism += pkT != pkF;
            }
        }
        uint32_t reason, a, b, c;
        int kn, path;
        vu1pktRun(sess, pk, reason, a, b, c, kn, path);
        if (++run >= maxRuns)
            break;
    }
    double totF = 0, totT = 0, totFT = 0;
    std::printf("kind runs family_us typed_runs typed_us family_us_same_runs mismatches\n");
    for (auto &e : by)
    {
        const K &k = e.second;
        totF += k.fns, totT += k.tns, totFT += k.fnsT;
        std::printf("%d %llu %.2f %llu %.2f %.2f %llu\n", e.first, k.runs, k.runs ? k.fns / k.runs / 1000.0 : 0.0, k.typed,
                    k.typed ? k.tns / k.typed / 1000.0 : 0.0, k.typed ? k.fnsT / k.typed / 1000.0 : 0.0, k.mism);
    }
    std::printf("parse + unpack (vu1pktFeed): %.1f ms, %.2f us / run\n", feedNs / 1e6, feedNs / 1e3 / (run ? run : 1));
    std::printf("total runs %ld: family %.1f ms; typed-able runs: typed %.1f ms vs family %.1f ms\n", run, totF / 1e6, totT / 1e6,
                totFT / 1e6);
    return 0;
}
