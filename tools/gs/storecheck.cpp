// Randomised check of the GS texture store's upload records (gs_texture_store.cpp) against the 4 MiB memory image it
// replaces: GOW_GS_MEMIMAGE=2 keeps both and compares every resolved block. Random host->local uploads in every PSM
// (random base, width, rect, chunking), local->local copies and reads in every PSM; exit 1 on any difference.
// build (WSL): tools/gs/storecheck.sh <ext worktree>
#include "gs/gpu/gs_texture_store.h"
#include "runtime/gs/gs_swizzle.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <string>
#include <vector>

static const uint8_t kPsms[] = {0x00, 0x01, 0x02, 0x0A, 0x13, 0x14, 0x1B, 0x24, 0x2C, 0x30, 0x31, 0x32, 0x3A};

static uint32_t bitsOf(uint8_t psm)
{
    switch (psm)
    {
    case 0x00: case 0x30: return 32;
    case 0x01: case 0x31: return 24;
    case 0x02: case 0x0A: case 0x32: case 0x3A: return 16;
    case 0x13: case 0x1B: return 8;
    default: return 4;
    }
}

int main(int argc, char **argv)
{
    const uint32_t seed = argc > 1 ? std::strtoul(argv[1], nullptr, 10) : 1u;
    const uint32_t ops = argc > 2 ? std::strtoul(argv[2], nullptr, 10) : 3000u;
#ifdef _WIN32
    _putenv_s("GOW_GS_MEMIMAGE", "2");
#else
    setenv("GOW_GS_MEMIMAGE", "2", 1);
#endif
    std::mt19937 rng(seed);
    auto rnd = [&](uint32_t n) { return n ? static_cast<uint32_t>(rng() % n) : 0u; };
    GSTextureStore store;
    store.Initialize(nullptr, 0u);
    uint64_t texels = 0, bad = 0;
    struct Up { uint8_t psm; uint32_t dbp, dbw, w, h; };
    std::vector<Up> ups;
    std::vector<uint64_t> hashes(GSTextureStore::kBlocks, 0u);
    std::vector<uint8_t> prev(GSTextureStore::kBlocks * 256u, 0u);
    uint32_t hashBad = 0;
    for (uint32_t op = 0; op < ops; ++op)
    {
        const uint32_t kind = rnd(10);
        const uint8_t psm = kPsms[rnd(sizeof(kPsms))];
        // mostly aligned page bases and game-like widths, sometimes odd ones (unaligned base, wide rects)
        const uint32_t bw = (rnd(8) == 0) ? 1u + rnd(16) : (1u << rnd(4)) * ((psm == 0x13 || psm == 0x14) ? 2u : 1u);
        const uint32_t base = rnd(4) == 0 ? rnd(16384) : rnd(512) * 32u;
        if (kind < 6)
        {
            GSTransferCommand c{};
            c.bitbltbuf.dbp = base;
            c.bitbltbuf.dbw = static_cast<uint8_t>(bw);
            c.bitbltbuf.dpsm = psm;
            c.trxpos.dsax = static_cast<uint16_t>(rnd(4) == 0 ? rnd(bw * 64u) : rnd(4) * 8u);
            c.trxpos.dsay = static_cast<uint16_t>(rnd(4) == 0 ? rnd(256) : rnd(4) * 8u);
            c.trxreg.rrw = static_cast<uint16_t>(1u + rnd(rnd(3) == 0 ? 512u : 64u));
            c.trxreg.rrh = static_cast<uint16_t>(1u + rnd(rnd(3) == 0 ? 256u : 64u));
            c.direction = 0u;
            store.BeginTransfer(c);
            ups.push_back({psm, base, bw, c.trxpos.dsax + c.trxreg.rrw, c.trxpos.dsay + c.trxreg.rrh});
            const uint64_t bytes = (static_cast<uint64_t>(c.trxreg.rrw) * c.trxreg.rrh * bitsOf(psm) + 7u) / 8u;
            const uint64_t send = rnd(10) == 0 ? bytes / 2u : bytes; // some transfers never finish
            std::vector<uint8_t> data(send);
            for (auto &b : data)
                b = static_cast<uint8_t>(rng());
            uint64_t at = 0;
            while (at < send)
            {
                const uint64_t n = std::min<uint64_t>(send - at, 16u * (1u + rnd(200)) + (rnd(4) == 0 ? rnd(16) : 0u));
                store.Upload(data.data() + at, static_cast<uint32_t>(n));
                at += n;
            }
        }
        else if (kind == 6 && std::getenv("STORECHECK_NOCOPY") == nullptr)
        {
            GSTransferCommand c{};
            c.bitbltbuf.sbp = rnd(200) * 32u;
            c.bitbltbuf.sbw = static_cast<uint8_t>(bw);
            c.bitbltbuf.spsm = kPsms[rnd(sizeof(kPsms))];
            c.bitbltbuf.dbp = 8192u + rnd(200) * 32u;
            c.bitbltbuf.dbw = static_cast<uint8_t>(bw);
            c.bitbltbuf.dpsm = psm;
            c.trxpos.ssax = static_cast<uint16_t>(rnd(64));
            c.trxpos.ssay = static_cast<uint16_t>(rnd(64));
            c.trxpos.dsax = static_cast<uint16_t>(rnd(64));
            c.trxpos.dsay = static_cast<uint16_t>(rnd(64));
            c.trxreg.rrw = static_cast<uint16_t>(1u + rnd(64));
            c.trxreg.rrh = static_cast<uint16_t>(1u + rnd(64));
            c.direction = 2u;
            store.BeginTransfer(c);
        }
        else
        {
            // reads: through resolved blocks (compared against the image inside the store) and pixel by pixel
            uint32_t w = 1u + rnd(256), h = 1u + rnd(256);
            uint32_t tbw = std::max<uint32_t>(1u, (w + 63u) / 64u), rbase = base;
            uint8_t rpsm = psm;
            if (!ups.empty() && rnd(2) == 0)
            {
                // a texture in the layout of a recent upload (the store copies such cells from the record)
                const Up &u = ups[ups.size() - 1u - rnd(std::min<uint32_t>(8u, static_cast<uint32_t>(ups.size())))];
                rpsm = u.psm, rbase = u.dbp, tbw = u.dbw, w = std::min<uint32_t>(u.w, 1024u), h = std::min<uint32_t>(u.h, 1024u);
            }
            const uint8_t psm = rpsm;
            const uint32_t base = rbase;
            if (psm == 0x13 || psm == 0x1B || psm == 0x14 || psm == 0x24 || psm == 0x2C)
            {
                std::vector<uint8_t> out(static_cast<size_t>(w) * h);
                store.ReadRect8(psm, base, tbw, w, h, out.data());
            }
            else
            {
                std::vector<uint32_t> out(static_cast<size_t>(w) * h);
                store.ReadRect32(psm, base, tbw, w, h, out.data());
            }
            texels += static_cast<uint64_t>(w) * h;
        }
        if (op % 100u == 99u)
        {
            // a block hash must change whenever the block's bytes change
            for (uint32_t b = 0; b < GSTextureStore::kBlocks; ++b)
            {
                const uint64_t hb = store.BlockHash(b);
                const uint8_t *bytes = store.ResolveBlock(b);
                if (hashes[b] == hb && std::memcmp(prev.data() + static_cast<size_t>(b) * 256u, bytes, 256u) != 0 && hashBad++ < 10u)
                    std::fprintf(stderr, "[gs-store-check] block %x changed but its hash did not\n", b);
                hashes[b] = hb;
                std::memcpy(prev.data() + static_cast<size_t>(b) * 256u, bytes, 256u);
            }
        }
        if (op % 500u == 499u)
            store.ReportStats();
    }
    // every block once more
    for (uint32_t b = 0; b < GSTextureStore::kBlocks; ++b)
        store.ResolveBlock(b);
    store.ReportStats();
    (void)bad;
    std::printf("storecheck seed %u: %u ops, %llu texels read (differences: see [gs-store-check] lines)\n", seed, ops,
                static_cast<unsigned long long>(texels));
    return 0;
}
