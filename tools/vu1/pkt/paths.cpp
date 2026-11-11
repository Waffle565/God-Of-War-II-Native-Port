// gow2-pkt: which runLit paths the runs of one nrun kind take on a recording (pc sequence of runLit's state machine,
// repeats collapsed), with run count, packet bytes and the batch header flags. usage: paths <rec> <kind> [max runs]
#include "runtime/ps2_memory.h"
#include "runtime/ps2_vu1.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <string>
#include <vector>

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);
void vu1natSetPcTrace(std::vector<uint32_t> *t);

struct Rec
{
    uint32_t magic, maxCycles;
    uint64_t hash;
    VU1State state;
    uint8_t code[PS2_VU1_CODE_SIZE];
    uint8_t data[16384];
};

int main(int argc, char **argv)
{
    if (argc < 3)
        return 1;
    FILE *fr = std::fopen(argv[1], "rb");
    const int target = std::atoi(argv[2]);
    const int maxRuns = argc > 3 ? std::atoi(argv[3]) : 1 << 30;
    auto rec = std::make_unique<Rec>();
    std::vector<uint8_t> pk;
    std::vector<uint32_t> tr;
    struct Agg { unsigned n = 0; uint64_t bytes = 0; int first = -1; };
    std::map<std::string, Agg> agg;
    vu1natSetPcTrace(&tr);
    for (int k = 0; k < maxRuns && std::fread(rec.get(), sizeof(Rec), 1, fr) == 1; ++k)
    {
        tr.clear();
        int kind = -1;
        const uint32_t itop = rec->state.itop & 0x3FFu;
        uint32_t flags;
        std::memcpy(&flags, rec->data + ((itop + 69u) & 0x3FFu) * 16u, 4);
        const bool ok = vu1natRunFamily(rec->state, rec->data, rec->code, pk, kind);
        if (kind != target)
            continue;
        char b[64];
        std::snprintf(b, sizeof b, "%s fl %04x |", ok ? "ok" : "DECL", flags & 0xFFFFu);
        std::string sig = b;
        uint32_t last = ~0u;
        for (uint32_t pc : tr)
            if (pc != last)
                std::snprintf(b, sizeof b, " %x", pc), sig += b, last = pc;
        Agg &a = agg[sig];
        if (a.first < 0)
            a.first = k;
        ++a.n, a.bytes += pk.size();
    }
    for (auto &p : agg)
        std::printf("%5u runs avg %6llu B first %5d: %s\n", p.second.n, (unsigned long long)(p.second.bytes / p.second.n),
                    p.second.first, p.first.c_str());
    return 0;
}
