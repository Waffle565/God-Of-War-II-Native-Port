// gow2-pkt (docs/vu1.md "Native packet path"): carried-state map of one family on a consecutive recording
// (tools/vu1/vifr2rec.py output: <p>.rec + <p>.mask). For every run of the family: which 32-bit words of VU memory
// that this run's VIF writes do not supply change its result when poisoned (GIF packets, or VU memory apart from the
// poisoned word itself), and who wrote each such word last (a VIF unpack or a run's store, how many runs back, which kind).
// usage: deps <p.rec> <p.mask> <kind> [max runs]   (kind: nrun kind, 2 = 3d0d1206, 4 = 93febeec, 255 particle ...)
#include "runtime/ps2_memory.h"
#include "runtime/ps2_vu1.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <string>
#include <vector>

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);

struct Rec
{
    uint32_t magic, maxCycles;
    uint64_t hash;
    VU1State state;
    uint8_t code[PS2_VU1_CODE_SIZE];
    uint8_t data[16384];
};

struct Writer
{
    int run = -1; // -1: before the recording
    int type = 0; // 0 VIF, 1 store
    int kind = -1;
};

int main(int argc, char **argv)
{
    if (argc < 4)
        return std::fprintf(stderr, "usage: deps <p.rec> <p.mask> <kind> [max runs]\n"), 1;
    FILE *fr = std::fopen(argv[1], "rb"), *fm = std::fopen(argv[2], "rb");
    if (!fr || !fm)
        return std::fprintf(stderr, "cannot open inputs\n"), 1;
    const int target = std::atoi(argv[3]);
    const int maxRuns = argc > 4 ? std::atoi(argv[4]) : 1 << 30;
    const bool memCmp = !std::getenv("DEPS_PKONLY"); // DEPS_PKONLY=1: only the GIF packets count
    auto rec = std::make_unique<Rec>();
    auto out = std::make_unique<Rec>(), prevOut = std::make_unique<Rec>(), tmp = std::make_unique<Rec>();
    uint8_t mask[2048];
    std::vector<Writer> wr(4096);
    std::vector<int> runKind;
    std::vector<uint8_t> pk, pk2;
    int k = 0;
    unsigned long long inconsistent = 0, targetRuns = 0, targetFail = 0, depWords = 0;
    // key: (region, offset*4+comp) -> count; region 0 = ITOP-relative, 1 = slot-relative (TOP + vi1)
    std::map<std::pair<int, int>, unsigned> depCount;
    std::map<std::pair<int, int>, std::map<std::string, unsigned>> depWho;
    std::map<int, unsigned> perRun, itops;
    for (; k < maxRuns && std::fread(rec.get(), sizeof(Rec), 1, fr) == 1 && std::fread(mask, 1, 2048, fm) == 2048; ++k)
    {
        auto inMask = [&](int w) { return (mask[w >> 1] & (w & 1 ? 0xF0 : 0x0F)) != 0; }; // bit b = byte b
        if (k > 0)
            for (int w = 0; w < 4096; ++w)
                if (!inMask(w) && std::memcmp(rec->data + w * 4, prevOut->data + w * 4, 4))
                    ++inconsistent;
        for (int w = 0; w < 4096; ++w)
            if (inMask(w))
                wr[w] = Writer{k, 0, -1};
        std::memcpy(out.get(), rec.get(), sizeof(Rec));
        int kind = -1;
        const bool ok = vu1natRunFamily(out->state, out->data, rec->code, pk, kind);
        runKind.push_back(kind);
        if (ok && kind == target)
        {
            ++targetRuns;
            ++itops[rec->state.itop & 0x3FFu];
            const uint32_t vi1 = rec->state.pc == 0x18u ? 341u : rec->state.pc == 0x30u ? 683u : 0u;
            const uint32_t base = ((rec->state.top & 0x3FFu) + vi1) & 0x3FFu;
            int nd = 0;
            for (int w = 0; w < 4096; ++w)
            {
                if (inMask(w))
                    continue;
                bool dep = false;
                for (uint32_t poison : {0x00800001u, 0x7F7FFFF1u})
                {
                    std::memcpy(tmp.get(), rec.get(), sizeof(Rec));
                    uint32_t v;
                    std::memcpy(&v, tmp->data + w * 4, 4);
                    v = poison == 0x00800001u ? v ^ poison : (v == poison ? 0u : poison);
                    std::memcpy(tmp->data + w * 4, &v, 4);
                    int k2;
                    const bool ok2 = vu1natRunFamily(tmp->state, tmp->data, rec->code, pk2, k2);
                    if (!ok2 || pk2 != pk)
                        dep = true;
                    else if (memCmp)
                    {
                        std::memcpy(tmp->data + w * 4, out->data + w * 4, 4);
                        if (std::memcmp(tmp->data, out->data, 16384))
                            dep = true;
                    }
                    if (dep)
                        break;
                }
                if (!dep)
                    continue;
                ++nd;
                const int q = w >> 2, c = w & 3;
                // keyed relative to ITOP when within [ITOP - 16, ITOP + 112), else relative to the run's slot (TOP + vi1)
                const int irel = ((q - static_cast<int>(rec->state.itop & 0x3FFu) + 16) & 1023) - 16;
                const int rel = (q - static_cast<int>(base)) & 1023;
                const std::pair<int, int> key = irel < 112 ? std::make_pair(0, irel * 4 + c) : std::make_pair(1, rel * 4 + c);
                ++depCount[key];
                const Writer &x = wr[w];
                char who[64];
                if (x.run < 0)
                    std::snprintf(who, sizeof who, "init");
                else
                    std::snprintf(who, sizeof who, "%s-%d k%d", x.type ? "st" : "vif", k - x.run,
                                  x.type ? x.kind : runKind[x.run]);
                ++depWho[key][who];
            }
            depWords += nd;
            ++perRun[nd];
        }
        else if (kind == target)
            ++targetFail;
        for (int w = 0; w < 4096; ++w)
            if (std::memcmp(out->data + w * 4, rec->data + w * 4, 4))
                wr[w] = Writer{k, 1, kind};
        std::swap(prevOut, out);
    }
    std::printf("runs %d target kind %d: %llu ran, %llu declined; carried dependent words %llu (avg %.1f); "
                "words outside the VIF mask unlike the previous run's output: %llu\n",
                k, target, targetRuns, targetFail, depWords, targetRuns ? double(depWords) / targetRuns : 0.0, inconsistent);
    std::printf("per run (dependent words:runs):");
    for (auto &p : perRun)
        std::printf(" %d:%u", p.first, p.second);
    std::printf("\n");
    std::printf("ITOP (value:runs):");
    for (auto &p : itops)
        std::printf(" %d:%u", p.first, p.second);
    std::printf("\n");
    for (auto &p : depCount)
    {
        const int region = p.first.first, o = p.first.second;
        std::printf("%s qw %4d.%c runs %5u ", region ? "slot" : "itop", o >> 2, "xyzw"[o & 3], p.second);
        std::vector<std::pair<unsigned, std::string>> v;
        for (auto &q : depWho[p.first])
            v.push_back({q.second, q.first});
        std::sort(v.rbegin(), v.rend());
        for (size_t i = 0; i < v.size() && i < 5; ++i)
            std::printf(" [%s %u]", v[i].second.c_str(), v[i].first);
        std::printf("\n");
    }
    return 0;
}
