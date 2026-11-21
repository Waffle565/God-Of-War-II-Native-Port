// gow2-pkt: check of the native packet path (ps2_vu1_pkt.inl) on a recorded VIF1 stream (GOW_VIF1_REC .vifr, format in
// tools/vu1/vifr2rec.py). The stream is fed to a native session (parser + explicit carried state); at every MSCAL the
// recorded snapshot (VU state + memory) is the oracle:
//   - the parser's TOP / ITOP / start pc against the snapshot's,
//   - the carried state (header buffers, shared words) after the run's UNPACKs against the snapshot's memory,
//   - for the runs the native path takes: its GIF packets against the VU-memory family's on the snapshot, and its
//     carried-state stores against that family's memory after the run.
// Runs the native path declines run on the VU-memory family; their stores into the carried state are copied over
// (vu1pktSyncCarried, transitional). usage: pktcheck <in.vifr> [max runs]   (PKT_SHOW=<n>: first n differences in detail)
#include "runtime/ps2_memory.h"
#include "runtime/ps2_vu1.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <vector>
// gow2-gpu1 (docs/history/gpu-vertex.md): with GOW_GPU_VTX=1 the typed path leaves GPU vertices raw + marked in its packets;
// gpuResolve runs the vertex stage's model (gs_vu1pos_model.h) on them, compares with the family's packet at the same
// offsets (XYZ ints, STQ bits, colour bytes, XYZ w) and then puts the family's qwords in, so the packet compare below
// still checks everything else
#if __has_include("runtime/gs/gs_vu1pos_model.h")
#include "runtime/gs/gs_vu1pos_model.h"
#include "runtime/gs/gs_vu1ref.h"
void vu1pktGpuStats(unsigned long long o[10]);
static unsigned long long g_gpuVerts = 0, g_gpuBad = 0;
static void gpuResolve(std::vector<uint8_t> &pn, const std::vector<uint8_t> &po)
{
    if (!gs_vu1ref::familyMask() || pn.size() != po.size())
        return;
    uint8_t *fp = pn.data();
    const uint8_t *ep = po.data();
    const size_t sz = pn.size();
    for (size_t off = 0; off + 16u <= sz;)
    {
        uint64_t tlo, thi;
        std::memcpy(&tlo, fp + off, 8), std::memcpy(&thi, fp + off + 8, 8);
        const uint32_t nloop = static_cast<uint32_t>(tlo & 0x7FFFu), flg = static_cast<uint32_t>((tlo >> 58) & 3u);
        uint32_t nreg = static_cast<uint32_t>((tlo >> 60) & 0xFu);
        nreg = nreg ? nreg : 16u;
        const uint32_t n = flg == 0u ? nloop * nreg : flg == 1u ? (nloop * nreg + 1u) / 2u : nloop;
        if (flg == 0u && nreg == 4u && ((thi & 0xFFFFu) == 0x51F2u))
            for (uint32_t v = 0; v < nloop && off + 16u + 64u * (v + 1u) <= sz; ++v)
            {
                const size_t q = off + 16u + 64u * v; // ST, NOP, RGBAQ, XYZ2
                uint32_t nw;
                std::memcpy(&nw, fp + q + 16 + 12, 4);
                if ((nw >> 20) != gs_vu1ref::kPosMagic)
                    continue;
                int32_t rst[4], rn[4], rc[4], rx[4];
                std::memcpy(rst, fp + q, 16), std::memcpy(rn, fp + q + 16, 16), std::memcpy(rc, fp + q + 32, 16), std::memcpy(rx, fp + q + 48, 16);
                const uint32_t code = nw & 0xFFFFFu;
                ++g_gpuVerts;
                bool bad = true;
                if (!(code & gs_vu1ref::kPosCheckBit))
                {
                    alignas(16) float cf[gs_vu1pos::kConsts * 4];
                    std::memcpy(cf, reinterpret_cast<const float *>(gs_vu1ref::rec(code & gs_vu1ref::kMask).w) + 4, sizeof cf);
                    const int32_t nrm[3] = {static_cast<int16_t>(rn[0]), static_cast<int16_t>(rn[1]), static_cast<int16_t>(rn[2])};
                    const int32_t rgba[4] = {rc[0] & 0xFF, rc[1] & 0xFF, rc[2] & 0xFF, rc[3] & 0xFF};
                    const gs_vu1pos::Out o = gs_vu1pos::skin(cf, rx, static_cast<uint32_t>(rx[3]), rst, nrm, rgba);
                    uint32_t ex[4], es[4], ec[4];
                    std::memcpy(ex, ep + q + 48, 16), std::memcpy(es, ep + q, 16), std::memcpy(ec, ep + q + 32, 16);
                    const uint32_t eb = (ec[0] & 0xFFu) | (ec[1] & 0xFFu) << 8 | (ec[2] & 0xFFu) << 16 | (ec[3] & 0xFFu) << 24;
                    bad = static_cast<uint32_t>(o.xyz[0]) != ex[0] || static_cast<uint32_t>(o.xyz[1]) != ex[1] ||
                          static_cast<uint32_t>(o.xyz[2]) != ex[2] || o.stq[0] != es[0] || o.stq[1] != es[1] || o.stq[2] != es[2] ||
                          o.rgba != eb || static_cast<uint32_t>(rx[3]) != ex[3];
                    if (bad && g_gpuBad < 16u)
                        std::printf("[gpu-vtx-pk] off %zu: model %d %d %d col %08x / family %d %d %d col %08x w %08x / %08x\n", q,
                                    o.xyz[0], o.xyz[1], o.xyz[2], o.rgba, static_cast<int>(ex[0]), static_cast<int>(ex[1]),
                                    static_cast<int>(ex[2]), eb, static_cast<uint32_t>(rx[3]), ex[3]);
                }
                g_gpuBad += bad;
                std::memcpy(fp + q, ep + q, 64);
            }
        off += 16u + 16u * n;
    }
}
static struct GpuReport
{
    ~GpuReport()
    {
        if (gs_vu1ref::familyMask())
        {
            unsigned long long o[10];
            vu1pktGpuStats(o);
            std::printf("[gpu-vtx-pk] GPU vertices %llu, mismatching %llu; calls %llu gpu %llu cpu %llu blocks %llu materialized %llu dead %llu; skin tag verts: run excluded %llu short %llu layout %llu taken %llu\n",
                        g_gpuVerts, g_gpuBad, o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9]);
        }
    }
} g_gpuReport;
#else
static void gpuResolve(std::vector<uint8_t> &, const std::vector<uint8_t> &) {}
#endif

bool vu1natRunFamily(VU1State &s, uint8_t *mem, const uint8_t *code, std::vector<uint8_t> &packets, int &kind);
void *vu1pktCreate(const uint32_t *vifRegs23, const uint8_t *mem16k, const uint8_t *code16k);
bool vu1pktFeed(void *sp, const uint8_t *p, size_t n);
int vu1pktRun(void *sp, std::vector<uint8_t> &packets, uint32_t &reason, uint32_t &top, uint32_t &itop, uint32_t &pc, int &kind,
              int &path);
const uint8_t *vu1pktCode(void *sp);
uint32_t vu1pktEntry(void *sp);
void vu1pktSyncCarried(void *sp, const uint8_t *memAfter);
bool vu1pktCarried(void *sp, uint32_t qw, uint8_t *out16);
void vu1pktPrintStats();
void vu1pktSetCode(void *sp, const uint8_t *code);

// dead words (compared without them): header qword 84's x / y / w (a register the previous run left, reccheck.cpp) and
// 929.y (gow2-pkt3: clipPath's save of vi9, the previous run's leftover, restored into vi9, which 0x03a0 rewrites first)
static bool qwDiff(const uint8_t *a, const uint8_t *b, uint32_t q)
{
    if (q == 246u + 84u || q == 587u + 84u)
        return std::memcmp(a + 8, b + 8, 4) != 0;
    if (q == 929u)
        return std::memcmp(a, b, 4) != 0 || std::memcmp(a + 8, b + 8, 8) != 0;
    if (q == 930u || q == 967u) // gow2-nat20: only .w is carried (kinds 3 / 31 read it; tools/vu1/pkt/carrymap.cpp)
        return std::memcmp(a + 12, b + 12, 4) != 0;
    return std::memcmp(a, b, 16) != 0;
}

int main(int argc, char **argv)
{
    if (argc < 2)
        return std::fprintf(stderr, "usage: pktcheck <in.vifr> [max runs]\n"), 1;
    FILE *f = std::fopen(argv[1], "rb");
    if (!f)
        return 1;
    const long maxRuns = argc > 2 ? std::atol(argv[2]) : 1L << 40;
    const int show = std::getenv("PKT_SHOW") ? std::atoi(std::getenv("PKT_SHOW")) : 5;
    uint32_t hdr[4];
    if (std::fread(hdr, 4, 4, f) != 4 || hdr[0] != 0x52464956u)
        return std::fprintf(stderr, "not a VIFR file\n"), 1;
    const uint32_t S = hdr[2], R = hdr[3];
    if (S != sizeof(VU1State) || R != 92u)
        return std::fprintf(stderr, "state size %u (here %zu) / regs %u\n", S, sizeof(VU1State), R), 1;
    std::vector<uint8_t> payload;
    void *sess = nullptr;
    long run = 0;
    unsigned long long codeDiff = 0, kindDiff = 0, famDecl = 0, byPath[3] = {}, regDesync = 0, carriedPre = 0, carriedPreRuns = 0, natRuns = 0, natDiffer = 0, natPostDiff = 0;
    std::map<int, std::pair<unsigned long long, unsigned long long>> byKind; // kind -> runs, native
    std::map<uint32_t, unsigned> preQw, postQw;
    std::map<int, std::map<uint32_t, unsigned>> postKindQw; // gow2-pkt3: kind -> qw -> runs
    std::map<int, unsigned> pkDiffKind;
    std::map<int, unsigned> poisonHit, poisonRegs;
    std::vector<uint8_t> pkO, pkN;
    auto mem = std::make_unique<uint8_t[]>(16384);
    int shown = 0;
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
                vu1pktFeed(sess, payload.data(), payload.size());
            continue;
        }
        if (kh[0] != 2u)
            continue;
        uint32_t startPC, top, itop;
        std::memcpy(&startPC, payload.data(), 4), std::memcpy(&top, payload.data() + 4, 4), std::memcpy(&itop, payload.data() + 8, 4);
        VU1State st;
        std::memcpy(&st, payload.data() + 16, S);
        const uint32_t *vr = reinterpret_cast<const uint32_t *>(payload.data() + 16 + S);
        const uint8_t *code = payload.data() + 16 + S + R, *data = code + 16384;
        if (!sess)
        {
            sess = vu1pktCreate(vr, data, code);
            // the first run is not in the stream: its outputs into the carried state from the family (as a declined run)
            std::memcpy(mem.get(), data, 16384);
            VU1State s0 = st;
            int k0;
            if (vu1natRunFamily(s0, mem.get(), code, pkO, k0))
                vu1pktSyncCarried(sess, mem.get());
            ++run;
            continue;
        }
        if (!vu1pktFeed(sess, nullptr, 0))
        {
            std::fprintf(stderr, "run %ld: no MSCAL parsed before the snapshot\n", run);
            return 1;
        }
        // carried state before the run
        bool preBad = false;
        for (uint32_t q = 0; q < 1024u; ++q)
        {
            uint8_t c[16];
            if (!(q >= 931u && q < 944u) && vu1pktCarried(sess, q, c) && qwDiff(c, data + q * 16u, q))
            {
                ++carriedPre, ++preQw[q], preBad = true;
                static int showQ = std::getenv("PKT_SHOWPREQ") ? std::atoi(std::getenv("PKT_SHOWPREQ")) : 0;
                if (showQ > 0)
                {
                    --showQ;
                    uint32_t a[4], b[4];
                    std::memcpy(a, c, 16), std::memcpy(b, data + q * 16u, 16);
                    std::printf("run %ld pc %x: carried qw %u before: session %08x %08x %08x %08x | snapshot %08x %08x %08x %08x\n", run, st.pc,
                                q, a[0], a[1], a[2], a[3], b[0], b[1], b[2], b[3]);
                }
            }
        }
        carriedPreRuns += preBad;
        if (preBad && std::getenv("PKT_SHOWPRE"))
            std::printf("run %ld pc %x top %u itop %u: carried state differs before the run\n", run, st.pc, st.top, st.itop);
        // oracle
        std::memcpy(mem.get(), data, 16384);
        VU1State so = st;
        int kind = -1;
        const bool okO = vu1natRunFamily(so, mem.get(), code, pkO, kind);
        ++byKind[kind].first;
        // PKT_POISON=<lo>-<hi> (qw, hi inclusive): does any run's result depend on those qwords at its start?
        if (const char *pe = std::getenv("PKT_POISON"))
        {
            static unsigned lo = std::atoi(pe), hi = std::atoi(std::strchr(pe, '-') ? std::strchr(pe, '-') + 1 : pe);
            auto m2 = std::make_unique<uint8_t[]>(16384);
            std::memcpy(m2.get(), data, 16384);
            for (unsigned q = lo; q <= hi; ++q)
                for (int c = 0; c < 16; c += 4) { uint32_t w; std::memcpy(&w, &m2[q * 16 + c], 4); w ^= 0x00800001u; std::memcpy(&m2[q * 16 + c], &w, 4); }
            VU1State s2 = st;
            int k2;
            std::vector<uint8_t> pk2;
            const bool ok2 = vu1natRunFamily(s2, m2.get(), code, pk2, k2);
            for (unsigned q = lo; q <= hi; ++q)
                std::memcpy(&m2[q * 16], &mem[q * 16], 16);
            bool regsDiffer = std::memcmp(s2.vf, so.vf, sizeof so.vf) || std::memcmp(s2.vi, so.vi, sizeof so.vi);
            if (ok2 != okO || pk2 != pkO || std::memcmp(m2.get(), mem.get(), 16384))
                ++poisonHit[kind];
            else if (regsDiffer)
                ++poisonRegs[kind];
        }
        const uint32_t entryN = vu1pktEntry(sess);
        uint32_t reason, ptop, pitop, ppc;
        // gow2-pkt3: the session's own micro program (the stream's MPG uploads) against the snapshot's
        if (std::memcmp(vu1pktCode(sess), code, 16384))
            ++codeDiff;
        if (std::getenv("PKT_SNAPCODE"))
            vu1pktSetCode(sess, code);
        int kindN = -1, path = 0;
        const int r = vu1pktRun(sess, pkN, reason, ptop, pitop, ppc, kindN, path);
        if (kindN != kind)
            ++kindDiff;
        if (!okO)
            ++famDecl;
        byPath[r == 1 ? path : 0]++;
        if (ptop != (st.top & 0x3FFu) || pitop != (st.itop & 0x3FFu) || ppc != st.pc)
            ++regDesync;
        (void)entryN;
        if (r == 1)
        {
            gpuResolve(pkN, pkO); // gow2-gpu1
            ++natRuns, ++byKind[kind].second;
            const bool pkBad = pkN != pkO;
            natDiffer += pkBad;
            if (pkBad)
                ++pkDiffKind[kind];
            bool postBad = false;
            for (uint32_t q = 0; q < 1024u; ++q)
            {
                uint8_t c[16];
                // 931..943: the prime pass's pipeline outputs, never read by a later run (930.w is: gow2-nat20 carrymap; PKT_POISON=928-943 on
                // vif_f1: no run's packets or memory change); not modelled
                if (q >= 931u && q < 944u)
                    continue;
                // 84.x / y / w of a header buffer: dead (reccheck.cpp qwDiffers)
                if (vu1pktCarried(sess, q, c) && qwDiff(c, mem.get() + q * 16u, q))
                    ++postQw[q], ++postKindQw[kind][q], postBad = true;
            }
            natPostDiff += postBad;
            if ((pkBad || postBad) && shown < show)
            {
                ++shown;
                std::printf("run %ld kind %d pc %x top %u itop %u: packets %zu / %zu bytes%s%s\n", run, kind, st.pc, st.top,
                            st.itop, pkN.size(), pkO.size(), pkBad ? " DIFFER" : "", postBad ? " carried-state differs" : "");
                if (pkBad)
                    for (size_t i = 0; i < std::max(pkN.size(), pkO.size()); i += 16)
                    {
                        const bool d = i + 16 > pkN.size() || i + 16 > pkO.size() || std::memcmp(&pkN[i], &pkO[i], 16);
                        if (!d)
                            continue;
                        std::printf("  qw %zu native", i / 16);
                        for (int c = 0; c < 4; ++c)
                            if (i + 16 <= pkN.size()) { uint32_t w; std::memcpy(&w, &pkN[i + c * 4], 4); std::printf(" %08x", w); }
                        std::printf(" | family");
                        for (int c = 0; c < 4; ++c)
                            if (i + 16 <= pkO.size()) { uint32_t w; std::memcpy(&w, &pkO[i + c * 4], 4); std::printf(" %08x", w); }
                        std::printf("\n");
                        if (i / 16 > 40)
                            break;
                    }
            }
            if (std::getenv("PKT_SYNC_ALL"))
                vu1pktSyncCarried(sess, mem.get());
        }
        else
            vu1pktSyncCarried(sess, mem.get());
        if (++run >= maxRuns)
            break;
    }
    std::printf("runs %ld: parser TOP/ITOP/pc desync %llu; carried state before the run: %llu qw differ in %llu runs; "
                "native %llu runs, packets differ %llu, carried state after differs %llu\n",
                run, regDesync, carriedPre, carriedPreRuns, natRuns, natDiffer, natPostDiff);
    std::printf("micro program differs from the snapshot's in %llu runs; kind differs %llu; family declined on the snapshot %llu; "
                "path declined %llu typed %llu family %llu\n", codeDiff, kindDiff, famDecl, byPath[0], byPath[1], byPath[2]);
    std::printf("by kind (runs/native):");
    for (auto &k : byKind)
        std::printf(" %d:%llu/%llu", k.first, k.second.first, k.second.second);
    std::printf("\n");
    auto top10 = [](const char *what, std::map<uint32_t, unsigned> &m) {
        std::printf("%s:", what);
        int n = 0;
        for (auto &q : m)
            if (n++ < 40)
                std::printf(" %u:%u", q.first, q.second);
        std::printf("\n");
    };
    top10("carried qw differing before (qw:runs)", preQw);
    top10("carried qw differing after native runs (qw:runs)", postQw);
    std::printf("packets differ by kind:");
    for (auto &k : pkDiffKind)
        std::printf(" %d:%u", k.first, k.second);
    std::printf("\n");
    for (auto &k : postKindQw)
    {
        char t[64];
        std::snprintf(t, sizeof t, "  kind %d after (qw:runs)", k.first);
        top10(t, k.second);
    }
    if (std::getenv("PKT_POISON"))
    {
        std::printf("PKT_POISON %s: runs whose result changes (kind:runs):", std::getenv("PKT_POISON"));
        for (auto &k : poisonHit)
            std::printf(" %d:%u", k.first, k.second);
        std::printf("; only end registers change:");
        for (auto &k : poisonRegs)
            std::printf(" %d:%u", k.first, k.second);
        std::printf("\n");
    }
    std::fflush(stdout);
    vu1pktPrintStats();
    return 0;
}
