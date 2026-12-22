// gow2-tex: randomized exactness test of GSTextureStore's GOW_GS_TEXBK path (docs/gs-texbk.md). Not a game run: it
// drives three stores with the same random upload / CLUT / write / reset stream: A = the old path (mode 0), B = mode 1
// (unchanged re-uploads compared in place, CLUT undo log), C = mode 2 (check mode). After every step the resolved GS
// memory of A and B must be equal byte for byte (every block any op touched), the CLUTs equal, and while B reports an
// upload unchanged (SameState 1) B's memory must equal its memory before that upload. B's CLUT undo / redo must give
// A's CLUT before / after each load. C's check counters must stay at 0 bad.
// Build + run (WSL): bash tools/gs/texbk_fuzz.sh <ext worktree> [steps] [seed]
#define private public
#include "gs_texture_store.h"
#undef private

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <vector>

namespace
{
    std::mt19937_64 rng;
    uint32_t rnd(uint32_t n) { return static_cast<uint32_t>(rng() % n); }

    struct Slot
    {
        GSTransferCommand cmd;
        std::vector<uint8_t> bytes;
    };

    uint32_t bitsOf(uint32_t psm)
    {
        switch (psm)
        {
        case GS_PSM_CT32: case GS_PSM_Z32: return 32u;
        case GS_PSM_CT24: case GS_PSM_Z24: return 24u;
        case GS_PSM_CT16: case GS_PSM_CT16S: case GS_PSM_Z16: case GS_PSM_Z16S: return 16u;
        case GS_PSM_T8: case GS_PSM_T8H: return 8u;
        default: return 4u;
        }
    }

    const uint32_t kPsms[] = {GS_PSM_CT32, GS_PSM_CT24, GS_PSM_CT16, GS_PSM_CT16S, GS_PSM_T8, GS_PSM_T8H, GS_PSM_T4, GS_PSM_T4HL, GS_PSM_T4HH,
                              GS_PSM_Z32, GS_PSM_Z16};
    constexpr uint32_t kTouch = 1024u; // blocks compared (every op writes below this)

    Slot makeSlot()
    {
        Slot s;
        GSTransferCommand &c = s.cmd;
        c.direction = 0u;
        c.bitbltbuf.dpsm = static_cast<uint8_t>(kPsms[rnd(sizeof(kPsms) / 4u)]);
        c.bitbltbuf.dbw = static_cast<uint8_t>(1u << rnd(4)); // 1..8
        c.bitbltbuf.dbp = rnd(600u);
        const uint32_t maxW = 64u * c.bitbltbuf.dbw;
        c.trxreg.rrw = static_cast<uint16_t>(1u + rnd(std::min<uint32_t>(maxW, 96u)));
        c.trxreg.rrh = static_cast<uint16_t>(1u + rnd(48u));
        c.trxpos.dsax = static_cast<uint16_t>(rnd(4u) == 0u ? 0u : rnd(std::max<uint32_t>(1u, maxW - c.trxreg.rrw + 1u)));
        c.trxpos.dsay = static_cast<uint16_t>(rnd(3u) == 0u ? 0u : rnd(64u));
        if (rnd(8u) == 0u) // a rect wider than the buffer (degenerate records)
            c.trxreg.rrw = static_cast<uint16_t>(maxW + 1u + rnd(16u));
        const size_t n = (static_cast<size_t>(c.trxreg.rrw) * c.trxreg.rrh * bitsOf(c.bitbltbuf.dpsm) + 7u) / 8u;
        s.bytes.resize(n);
        for (uint8_t &b : s.bytes)
            b = static_cast<uint8_t>(rnd(4u) == 0u ? rnd(256u) : 0x5Au); // low entropy: equal pixels happen
        return s;
    }

    std::vector<uint8_t> image(const GSTextureStore &s)
    {
        std::vector<uint8_t> out(static_cast<size_t>(kTouch) * 256u);
        for (uint32_t b = 0; b < kTouch; ++b)
            std::memcpy(out.data() + static_cast<size_t>(b) * 256u, s.ResolveBlock(b), 256u);
        return out;
    }

    uint64_t fails = 0;
    void fail(const char *what, uint64_t step)
    {
        if (fails++ < 20u)
            std::fprintf(stderr, "FAIL step %llu: %s\n", static_cast<unsigned long long>(step), what);
    }
}

int main(int argc, char **argv)
{
    const uint64_t steps = argc > 1 ? std::strtoull(argv[1], nullptr, 10) : 20000u;
    rng.seed(argc > 2 ? std::strtoull(argv[2], nullptr, 10) : 1u);
    GSTextureStore A, B, C;
    A.Initialize(nullptr, 0u), B.Initialize(nullptr, 0u), C.Initialize(nullptr, 0u);
    A.m_bkMode = 0, B.m_bkMode = 1, C.m_bkMode = 2;
    std::vector<Slot> slots;
    for (int i = 0; i < 24; ++i)
        slots.push_back(makeSlot());
    uint64_t sameDone = 0, diverged = 0, uploads = 0, cluts = 0, clutChanged = 0;
    GSTextureStore *all[3] = {&A, &B, &C};
    for (uint64_t step = 0; step < steps; ++step)
    {
        const uint32_t op = rnd(100u);
        if (op < 70u)
        {
            // an upload of a slot: mostly the same bytes again, sometimes one pixel / everything changed, sometimes cut short
            Slot &s = slots[rnd(static_cast<uint32_t>(slots.size()))];
            const uint32_t how = rnd(10u);
            if (how == 0u)
                s = makeSlot();
            else if (how == 1u && !s.bytes.empty())
                s.bytes[rnd(static_cast<uint32_t>(s.bytes.size()))] ^= static_cast<uint8_t>(1u << rnd(8u));
            else if (how == 2u && !s.bytes.empty())
                s.bytes[s.bytes.size() - 1u] ^= 0x10u; // the last pixel (4 bit: the high nibble of the last byte)
            const std::vector<uint8_t> before = image(B);
            for (GSTextureStore *t : all)
                t->BeginTransfer(s.cmd);
            ++uploads;
            const bool cut = rnd(12u) == 0u;
            const size_t end = cut ? rnd(static_cast<uint32_t>(s.bytes.size()) + 1u) : s.bytes.size();
            size_t at = 0;
            while (at < end)
            {
                const size_t chunk = std::min<size_t>(end - at, 16u * (1u + rnd(rnd(4u) == 0u ? 64u : 4u)) + (rnd(5u) == 0u ? rnd(7u) : 0u));
                for (GSTextureStore *t : all)
                    t->Upload(s.bytes.data() + at, static_cast<uint32_t>(chunk));
                at += chunk;
                if (B.SameState() == 1u && image(B) != before)
                    fail("memory changed while the upload compares equal", step);
            }
            if (B.SameState() == 1u && B.TransferState().direction != 0u)
                ++sameDone;
            if (B.SameState() == 2u)
                ++diverged;
        }
        else if (op < 90u)
        {
            GSTex0Reg tex0;
            GSTexClutReg tc;
            tex0.psm = static_cast<uint8_t>(rnd(2u) ? GS_PSM_T8 : GS_PSM_T4);
            tex0.cpsm = static_cast<uint8_t>(rnd(2u) ? GS_PSM_CT32 : GS_PSM_CT16);
            tex0.csm = static_cast<uint8_t>(rnd(4u) == 0u ? 1u : 0u);
            tex0.csa = static_cast<uint8_t>(rnd(32u));
            tex0.cld = static_cast<uint8_t>(rnd(6u));
            tex0.cbp = rnd(600u);
            tc.cbw = static_cast<uint8_t>(1u + rnd(4u));
            tc.cou = static_cast<uint8_t>(rnd(4u));
            tc.cov = static_cast<uint16_t>(rnd(8u));
            const std::array<uint16_t, 512> beforeA = A.Clut();
            const std::array<uint16_t, 512> beforeB = B.Clut();
            for (GSTextureStore *t : all)
                t->LoadClut(tex0, tc);
            ++cluts;
            const std::array<uint16_t, 512> afterB = B.Clut();
            if (B.ClutChanged() != (afterB != beforeB))
                fail("ClutChanged wrong", step);
            clutChanged += B.ClutChanged() ? 1u : 0u;
            B.UndoClut();
            if (B.Clut() != beforeA)
                fail("UndoClut does not give the CLUT before", step);
            B.RedoClut();
            if (B.Clut() != A.Clut())
                fail("RedoClut does not give the CLUT after", step);
            C.CheckClutUndo(beforeA); // (C's CLUT before == A's)
        }
        else if (op < 93u)
        {
            const uint32_t psm = kPsms[rnd(sizeof(kPsms) / 4u)];
            const uint32_t base = rnd(600u), bw = 1u + rnd(4u), x = rnd(64u), y = rnd(64u), v = static_cast<uint32_t>(rng());
            for (GSTextureStore *t : all)
                t->Write(psm, base, bw, x, y, v);
        }
        else if (op < 94u)
        {
            for (GSTextureStore *t : all)
                t->Reset();
        }
        else
        {
            // a read in some format (cellRecord / translated paths) and a CLUT compare
            const uint32_t psm = kPsms[rnd(sizeof(kPsms) / 4u)], tbp = rnd(600u), tbw = 1u + rnd(4u), w = 1u + rnd(64u), h = 1u + rnd(64u);
            std::vector<uint32_t> ra(static_cast<size_t>(w) * h), rb(ra.size());
            A.ReadRect32(psm, tbp, tbw, w, h, ra.data());
            B.ReadRect32(psm, tbp, tbw, w, h, rb.data());
            if (ra != rb)
                fail("ReadRect32 differs", step);
        }
        if (A.Clut() != B.Clut() || A.Clut() != C.Clut())
            fail("CLUT differs", step);
        if ((step & 7u) == 0u || op < 70u)
        {
            const std::vector<uint8_t> a = image(A);
            if (a != image(B))
                fail("memory differs A / B", step);
            if (a != image(C))
                fail("memory differs A / C", step);
        }
    }
    std::printf("steps %llu uploads %llu unchanged %llu diverged %llu cluts %llu changed %llu | check C: unchanged %llu blocks %llu bad %llu, clut %llu bad %llu | FAILS %llu\n",
                static_cast<unsigned long long>(steps), static_cast<unsigned long long>(uploads), static_cast<unsigned long long>(sameDone),
                static_cast<unsigned long long>(diverged), static_cast<unsigned long long>(cluts), static_cast<unsigned long long>(clutChanged),
                static_cast<unsigned long long>(C.m_chkSame), static_cast<unsigned long long>(C.m_chkBlocksCmp), static_cast<unsigned long long>(C.m_chkBad),
                static_cast<unsigned long long>(C.m_chkClut), static_cast<unsigned long long>(C.m_chkClutBad), static_cast<unsigned long long>(fails));
    return fails == 0u && C.m_chkBad == 0u && C.m_chkClutBad == 0u ? 0 : 1;
}
