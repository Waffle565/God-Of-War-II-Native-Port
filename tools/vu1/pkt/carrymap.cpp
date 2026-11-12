// gow2-nat20: which VU1 data qwords a run reads from earlier runs (step 4: the carried state as typed per-slot fields).
// On a recorded VIF1 stream (.vifr, as pktcheck): at every MSCAL the snapshot (memory after the run's UNPACKs) is run
// through the family (the oracle). A qword is "carried" for a run when its UNPACKs left it as the run before left it
// (snapshot == oracle memory after the previous run) and the run's result (ok, packets, memory except the qword itself,
// dead words aside) changes when it is poisoned (all bits inverted, or xor 0x00800001). Groups of 16 qw first, then
// single qwords, then lanes. Output per kind: offset (S+n: from the run's slot TOP + 0 / 341 / 683, H+n: from ITOP, O n: another
// input region, absolute; A n: absolute), runs, lane mask,
// last writer (U: an UNPACK, R: a run's store; d = runs back).
// usage: carrymap <in.vifr> [max runs]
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

static bool qwDiff(const uint8_t *a, const uint8_t *b, uint32_t q)
{
    if (q == 246u + 84u || q == 587u + 84u)
        return std::memcmp(a + 8, b + 8, 4) != 0;
    if (q == 929u)
        return std::memcmp(a, b, 4) != 0 || std::memcmp(a + 8, b + 8, 8) != 0;
    if (q >= 930u && q < 944u)
        return false;
    return std::memcmp(a, b, 16) != 0;
}

struct Hit
{
    unsigned runs = 0, lanes = 0;
    std::map<std::string, unsigned> writer;
};

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: carrymap <in.vifr> [max runs]\n"), 1;
    FILE *f = std::fopen(argv[1], "rb");
    if (!f)
        return 1;
    const long maxRuns = argc > 2 ? std::atol(argv[2]) : 1L << 40;
    uint32_t hdr[4];
    if (std::fread(hdr, 4, 4, f) != 4 || hdr[0] != 0x52464956u)
        return 1;
    const uint32_t S = hdr[2], R = hdr[3];
    if (S != sizeof(VU1State) || R != 92u)
        return 1;
    std::vector<uint8_t> payload, pkO, pk2;
    std::vector<uint8_t> prevAfter(16384), mem(16384), m2(16384);
    bool havePrev = false;
    long run = 0;
    // last writer per qword: run index, 'U' / 'R', kind of that run
    std::vector<long> wRun(1024, -1);
    std::vector<char> wType(1024, '?');
    std::vector<int> wKind(1024, -1);
    std::map<int, std::map<std::string, Hit>> byKind;
    std::map<int, unsigned> kindRuns, kindCarry;
    for (;;)
    {
        uint32_t kh[2];
        if (std::fread(kh, 4, 2, f) != 2)
            break;
        payload.resize(kh[1]);
        if (kh[1] && std::fread(payload.data(), 1, kh[1], f) != kh[1])
            break;
        if (kh[0] != 2u)
            continue;
        VU1State st;
        std::memcpy(&st, payload.data() + 16, S);
        const uint8_t *code = payload.data() + 16 + S + R, *data = code + 16384;
        const uint32_t top = st.top & 0x3FFu, itop = st.itop & 0x3FFu;
        // the run's UNPACK writes
        std::vector<bool> nu(1024, false);
        for (uint32_t q = 0; q < 1024u; ++q)
        {
            nu[q] = havePrev && !qwDiff(data + q * 16u, prevAfter.data() + q * 16u, q);
            if (havePrev && !nu[q])
                wRun[q] = run, wType[q] = 'U', wKind[q] = -2;
        }
        std::memcpy(mem.data(), data, 16384);
        VU1State so = st;
        int kind = -1;
        const bool okO = vu1natRunFamily(so, mem.data(), code, pkO, kind);
        ++kindRuns[kind];
        auto hitWith = [&](uint32_t lo, uint32_t n, uint32_t laneMask, uint32_t pat) {
            std::memcpy(m2.data(), data, 16384);
            bool any = false;
            for (uint32_t q = lo; q < lo + n; ++q)
                if (nu[q])
                {
                    any = true;
                    for (int c = 0; c < 4; ++c)
                        if (laneMask & (1u << c))
                        {
                            uint32_t w;
                            std::memcpy(&w, &m2[q * 16 + c * 4], 4), w ^= pat, std::memcpy(&m2[q * 16 + c * 4], &w, 4);
                        }
                }
            if (!any)
                return false;
            VU1State s2 = st;
            int k2;
            const bool ok2 = vu1natRunFamily(s2, m2.data(), code, pk2, k2);
            if (ok2 != okO || pk2 != pkO)
                return true;
            for (uint32_t q = 0; q < 1024u; ++q)
                if (!(q >= lo && q < lo + n && nu[q]) && qwDiff(m2.data() + q * 16u, mem.data() + q * 16u, q))
                    return true;
            return false;
        };
        auto hit = [&](uint32_t lo, uint32_t n, uint32_t lanes) { return hitWith(lo, n, lanes, ~0u) || hitWith(lo, n, lanes, 0x00800001u); };
        bool carried = false;
        if (havePrev && okO)
            for (uint32_t g = 0; g < 1024u; g += 16u)
            {
                if (!hit(g, 16, 15))
                    continue;
                for (uint32_t q = g; q < g + 16u; ++q)
                {
                    if (!nu[q] || !hit(q, 1, 15))
                        continue;
                    uint32_t lanes = 0;
                    for (int c = 0; c < 4; ++c)
                        if (hit(q, 1, 1u << c))
                            lanes |= 1u << c;
                    char key[32];
                    const uint32_t slot = st.pc == 0x00u ? 0u : st.pc == 0x18u ? 341u : 683u;
                    const uint32_t rt = (q - top - slot) & 0x3FFu, ri = (q - itop) & 0x3FFu;
                    if (ri < 95u)
                        std::snprintf(key, sizeof key, "H+%u", ri);
                    else if (rt < 246u)
                        std::snprintf(key, sizeof key, "S+%u", rt);
                    else if (q < 246u || (q >= 341u && q < 587u) || (q >= 682u && q < 928u))
                        std::snprintf(key, sizeof key, "O %u", q); // another input region
                    else
                        std::snprintf(key, sizeof key, "A %u", q);
                    Hit &h = byKind[kind][key];
                    ++h.runs, h.lanes |= lanes, carried = true;
                    char wk[32];
                    std::snprintf(wk, sizeof wk, "%c%ld/k%d", wType[q], wRun[q] < 0 ? -1L : run - wRun[q], wKind[q]);
                    ++h.writer[wk];
                }
            }
        kindCarry[kind] += carried;
        // the run's stores
        if (okO)
            for (uint32_t q = 0; q < 1024u; ++q)
                if (qwDiff(mem.data() + q * 16u, data + q * 16u, q))
                    wRun[q] = run, wType[q] = 'R', wKind[q] = kind;
        if (okO)
            std::memcpy(prevAfter.data(), mem.data(), 16384), havePrev = true;
        else
            havePrev = false;
        if (++run >= maxRuns)
            break;
    }
    std::printf("runs %ld\n", run);
    for (auto &k : byKind)
    {
        std::printf("kind %d: runs %u, with carried reads %u\n", k.first, kindRuns[k.first], kindCarry[k.first]);
        for (auto &e : k.second)
        {
            std::printf("  %-7s %6u runs lanes %x  writers", e.first.c_str(), e.second.runs, e.second.lanes);
            int n = 0;
            for (auto &w : e.second.writer)
                if (n++ < 4)
                    std::printf(" %s:%u", w.first.c_str(), w.second);
            std::printf("\n");
        }
    }
    for (auto &k : kindRuns)
        if (!byKind.count(k.first))
            std::printf("kind %d: runs %u, no carried reads\n", k.first, k.second);
    return 0;
}
