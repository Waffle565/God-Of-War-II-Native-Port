// gow2-pkt2: the native packet path (ps2_vu1_pkt.inl) on replay records (.rec, tools/vu1/harness): for every record of
// the kinds the packet path covers, the run through vu1pktRunRec (the carried state and the input slot from the record's
// memory: exact for the header-only kinds, whose slot holds nothing carried) against the VU-memory family on the same
// record: GIF packets and the stores into the carried state (930..943 excluded: dead).
// usage: reccheck <rec> [kinds, comma separated, default 2] [max runs]   (PKT_SHOW=<n>: first n differences in detail)
#include "runtime/ps2_memory.h"
#include "runtime/ps2_vu1.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <set>
#include <vector>

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);
int vu1pktRunRec(int kind, const VU1State &st, const uint8_t *code, const uint8_t *mem, uint8_t *memOut, std::vector<uint8_t> &packets,
                 uint32_t &reason);

struct Rec
{
    uint32_t magic, maxCycles;
    uint64_t hash;
    VU1State state;
    uint8_t code[PS2_VU1_CODE_SIZE];
    uint8_t data[16384];
};

// the packet path's carried state (ps2_vu1_pkt.inl MainState): the slots, the header buffers, 930.w / 967.w (928 / 929 and the rest of 930..943: run scratch)
static bool isCarried(uint32_t q)
{
    return q < 928u || q == 930u || q == 967u; // (930 / 967: .w only; 928 / 929 written before they are read: gow2-nat20 carrymap)
}

// header qword 84's x / y / w (0x0798 sq vf6, 84: without the sphere test they are a register the previous run left) are
// dead: the only read (0x1030, scaleRows4) uses 84.z. Compared without them.
static bool qwDiffers(const uint8_t *a, const uint8_t *b, uint32_t q)
{
    if (q == 246u + 84u || q == 587u + 84u)
        return std::memcmp(a + q * 16u + 8u, b + q * 16u + 8u, 4u) != 0;
    if (q == 930u || q == 967u) // gow2-nat20: .w read by kinds 3 / 31 (carrymap.cpp), never written in the recordings
        return std::memcmp(a + q * 16u + 12u, b + q * 16u + 12u, 4u) != 0;
    if (q == 929u) // gow2-pkt3: 929.y dead (clipPath's save of the previous run's vi9; pktcheck.cpp qwDiff)
        return std::memcmp(a + q * 16u, b + q * 16u, 4u) != 0 || std::memcmp(a + q * 16u + 8u, b + q * 16u + 8u, 8u) != 0;
    return std::memcmp(a + q * 16u, b + q * 16u, 16u) != 0;
}

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: reccheck <rec> [kinds] [max runs]\n"), 1;
    FILE *fr = std::fopen(argv[1], "rb");
    if (!fr)
        return 1;
    std::set<int> kinds;
    for (const char *p = argc > 2 ? argv[2] : "2"; *p;)
    {
        kinds.insert(std::atoi(p));
        while (*p && *p != ',')
            ++p;
        if (*p)
            ++p;
    }
    const bool allKinds = argc > 2 && !std::strcmp(argv[2], "all"); // gow2-pkt3: every kind (with GOW_VU1PKT_FAMILY)
    const long maxRuns = argc > 3 ? std::atol(argv[3]) : 1L << 40;
    const int show = std::getenv("PKT_SHOW") ? std::atoi(std::getenv("PKT_SHOW")) : 3;
    auto rec = std::make_unique<Rec>();
    auto memF = std::make_unique<uint8_t[]>(16384), memN = std::make_unique<uint8_t[]>(16384);
    std::vector<uint8_t> pkF, pkN;
    struct K { unsigned long long runs = 0, famOk = 0, nat = 0, differ = 0, postDiffer = 0; std::map<uint32_t, unsigned> decl; };
    std::map<int, K> by;
    int shown = 0;
    for (long k = 0; k < maxRuns && std::fread(rec.get(), sizeof(Rec), 1, fr) == 1; ++k)
    {
        std::memcpy(memF.get(), rec->data, 16384);
        VU1State s = rec->state;
        int kind = -1;
        const bool ok = vu1natRunFamily(s, memF.get(), rec->code, pkF, kind);
        if (!allKinds && !kinds.count(kind))
            continue;
        K &e = by[kind];
        ++e.runs;
        if (const char *dc = std::getenv("PKT_DUMPCODE")) // PKT_DUMPCODE=<from>,<to> (bytes from the entry): the first record's code
        {
            static bool once = false;
            if (!once)
            {
                once = true;
                uint32_t e69;
                std::memcpy(&e69, rec->data + (((rec->state.itop + 69u) & 0x3FFu) * 16u) + 4u, 4);
                const uint32_t entry = (e69 & 0x7FFu) * 8u;
                const int from = std::atoi(dc), to = std::strchr(dc, ',') ? std::atoi(std::strchr(dc, ',') + 1) : from + 64;
                for (int o = from; o < to; o += 8)
                {
                    uint32_t lo, up;
                    std::memcpy(&lo, rec->code + ((entry + o) & 0x3FFFu), 4), std::memcpy(&up, rec->code + ((entry + o + 4) & 0x3FFFu), 4);
                    std::printf("code %04x (entry %+d): lower %08x upper %08x\n", (entry + o) & 0x3FFFu, o, lo, up);
                }
            }
        }
        if (!ok)
            continue;
        ++e.famOk;
        std::memcpy(memN.get(), rec->data, 16384);
        uint32_t reason = 0;
        if (vu1pktRunRec(kind, rec->state, rec->code, rec->data, memN.get(), pkN, reason) != 1)
        {
            ++e.decl[reason];
            if (std::getenv("PKT_SHOWDECL") && e.decl[reason] <= 3u)
            {
                const uint32_t top = rec->state.top & 0x3FFu, pc = rec->state.pc, itop = rec->state.itop & 0x3FFu;
                const uint32_t base = (top + (pc == 0 ? 0u : pc == 0x18u ? 341u : 683u)) & 0x3FFu;
                std::printf("record %ld kind %d declined %u: top %u itop %u pc %x tags", k, kind, reason, top, itop, pc);
                for (uint32_t t = 0; t < 16u; ++t)
                {
                    uint32_t w[4];
                    std::memcpy(w, rec->data + ((base + t) & 0x3FFu) * 16u, 16);
                    std::printf(" [%08x %08x %08x %08x]", w[0], w[1], w[2], w[3]);
                    if (w[0] & 0x8000u)
                        break;
                }
                std::printf("\n");
            }
            continue;
        }
        ++e.nat;
        const bool bad = pkN != pkF;
        bool postBad = false;
        for (uint32_t q = 0; q < 1024u; ++q)
        {
            const bool carried = isCarried(q);
            if (carried && qwDiffers(memN.get(), memF.get(), q))
                postBad = true;
        }
        e.differ += bad, e.postDiffer += postBad;
        if ((bad || postBad) && shown < show)
        {
            ++shown;
            std::printf("record %ld kind %d pc %x top %u itop %u: packets %zu / %zu bytes%s%s\n", k, kind, rec->state.pc,
                        rec->state.top, rec->state.itop, pkN.size(), pkF.size(), bad ? " DIFFER" : "", postBad ? " carried-state differs" : "");
            int lines = 0;
            for (size_t i = 0; bad && i < std::max(pkN.size(), pkF.size()) && lines < 12; i += 16)
            {
                if (i + 16 <= pkN.size() && i + 16 <= pkF.size() && !std::memcmp(&pkN[i], &pkF[i], 16))
                    continue;
                ++lines;
                std::printf("  qw %zu native", i / 16);
                for (int c = 0; c < 4; ++c)
                    if (i + 16 <= pkN.size()) { uint32_t w; std::memcpy(&w, &pkN[i + c * 4], 4); std::printf(" %08x", w); }
                std::printf(" | family");
                for (int c = 0; c < 4; ++c)
                    if (i + 16 <= pkF.size()) { uint32_t w; std::memcpy(&w, &pkF[i + c * 4], 4); std::printf(" %08x", w); }
                std::printf("\n");
            }
            for (uint32_t q = 0; postBad && q < 1024u; ++q)
                if ((isCarried(q)) &&
                    qwDiffers(memN.get(), memF.get(), q))
                {
                    uint32_t a[4], b[4], o[4];
                    std::memcpy(a, memN.get() + q * 16u, 16), std::memcpy(b, memF.get() + q * 16u, 16), std::memcpy(o, rec->data + q * 16u, 16);
                    std::printf("  carried qw %u differs: native %08x %08x %08x %08x | family %08x %08x %08x %08x | before %08x %08x %08x %08x\n",
                                q, a[0], a[1], a[2], a[3], b[0], b[1], b[2], b[3], o[0], o[1], o[2], o[3]);
                }
        }
    }
    for (auto &p : by)
    {
        std::printf("kind %d: records %llu, family ok %llu, native %llu, packets differ %llu, carried differ %llu; declined",
                    p.first, p.second.runs, p.second.famOk, p.second.nat, p.second.differ, p.second.postDiffer);
        for (auto &d : p.second.decl)
            std::printf(" r%u:%u", d.first, d.second);
        std::printf("\n");
    }
    return 0;
}
