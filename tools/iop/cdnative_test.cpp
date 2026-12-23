// gow2-snd: host test of the native IOP CD read (GOW_CD_NATIVE, ps2xIOP/src/emulator/imports/iop_cdvd.cpp).
// Builds the real IopCdvd + IopMemory + DiscSource over an extracted disc folder (disc/ with .disc_layout), replays a
// seeded sequence of sceCdRead calls (random LSNs, stream runs that hit the read-ahead, metadata sectors, file and
// disc-end boundaries, destinations outside IOP RAM / not written yet) and prints one line per call: the return value,
// sceCdGetError, the scheduled completion callback and an FNV-1a 64 of the destination range afterwards. Run it with
// GOW_CD_NATIVE=0 / 1 / 2 and compare the outputs (tools/iop/cdnative_test.sh); mode 2 also prints its own check
// counts. Reads that lie inside one disc file are also compared with that file read directly (an oracle independent
// of DiscSource): "oracle bad" must be 0.
#include "emulator/core/iop_kernel.h"
#include "emulator/core/iop_memory.h"
#include "emulator/imports/iop_cdvd.h"
#include "ps2x/iop/iop_host.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <random>
#include <sstream>
#include <string>
#include <vector>

using namespace ps2x::iop;
using namespace ps2x::iop::detail;

// IopCdvd only touches the kernel for sceCdSC(-11)'s event flag, which this test never calls
int IopKernel::createInternalEventFlag(uint32_t, uint32_t, uint32_t) { return 0; }
bool IopKernel::setInternalEventFlag(int, uint32_t) { return true; }

namespace
{
    struct Host final : IopHost
    {
        std::string root;
        bool readGuest(uint32_t, void *, size_t) const override { return false; }
        bool writeGuest(uint32_t, const void *, size_t) override { return false; }
        bool zeroGuest(uint32_t, size_t) override { return false; }
        bool normalizeGuestAddress(uint32_t, uint32_t &) const override { return false; }
        uint32_t allocateIopHandle(IopHandleKind) override { return 0; }
        uint32_t allocateGuest(uint32_t, uint32_t) override { return 0; }
        void freeGuest(uint32_t) override {}
        void audioCommand(uint32_t, uint32_t, GuestBuffer, GuestBuffer) override {}
        std::string hostPath(HostPathKind kind) const override { return kind == HostPathKind::CdRoot ? root : std::string(); }
        std::string translateGuestPath(std::string_view) const override { return {}; }
        uint64_t openHostFile(std::string_view) override { return 0; }
        bool hostFileSize(uint64_t, uint64_t &) const override { return false; }
        bool readHostFile(uint64_t, uint64_t, void *, size_t, size_t &) override { return false; }
        void closeHostFile(uint64_t) override {}
        int32_t memoryCard(const MemoryCardRequest &) override { return 0; }
        bool hasGuestFunction(uint32_t) const override { return false; }
        bool invokeGuestFunction(uint64_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t *) override { return false; }
        void log(LogLevel, std::string_view message) override { std::fprintf(stderr, "%.*s\n", (int)message.size(), message.data()); }
    };

    struct File
    {
        uint32_t lsn, size;
        std::string path;
    };

    uint64_t fnv(const uint8_t *p, size_t n)
    {
        uint64_t h = 1469598103934665603ull;
        for (size_t i = 0; i < n; ++i)
            h = (h ^ p[i]) * 1099511628211ull;
        return h;
    }
}

int main(int argc, char **argv)
{
    if (argc < 3)
    {
        std::fprintf(stderr, "usage: cdnative_test <disc root> <ops> [seed]\n");
        return 2;
    }
    Host host;
    host.root = argv[1];
    const int ops = std::atoi(argv[2]);
    const uint32_t seed = argc > 3 ? static_cast<uint32_t>(std::strtoul(argv[3], nullptr, 0)) : 1u;

    uint32_t discSectors = 0;
    std::vector<File> files;
    {
        std::ifstream layout(host.root + "/.disc_layout");
        std::string line;
        while (std::getline(layout, line))
        {
            std::istringstream f(line);
            std::string kind;
            f >> kind;
            if (kind == "sectors")
                f >> discSectors;
            else if (kind == "file")
            {
                File e{};
                f >> e.lsn >> e.size;
                std::getline(f >> std::ws, e.path);
                files.push_back(e);
            }
        }
    }
    if (discSectors == 0 || files.empty())
    {
        std::fprintf(stderr, "no .disc_layout in %s\n", argv[1]);
        return 2;
    }

    IopMemory memory;
    alignas(16) static unsigned char kernelBytes[sizeof(IopKernel)] = {}; // never used (see above)
    IopCdvd cdvd(host, memory, *reinterpret_cast<IopKernel *>(kernelBytes));
    (void)cdvd.cdCallback(0x5540u, 0x8000u);

    // IOP RAM 0x100000 .. 0x1c0000 written (a pattern), 0x1c0000 .. not: a read there fails with error 0x30
    constexpr uint32_t kOwned = 0x100000u, kOwnedSize = 0xc0000u;
    {
        std::vector<uint8_t> pattern(kOwnedSize);
        for (size_t i = 0; i < pattern.size(); ++i)
            pattern[i] = static_cast<uint8_t>(i * 7u + 3u);
        if (!memory.writeRam(kOwned, pattern.data(), pattern.size()))
            return 3;
    }

    std::mt19937 rng(seed);
    auto pick = [&](uint32_t lo, uint32_t hi) { return std::uniform_int_distribution<uint32_t>(lo, hi)(rng); };
    uint64_t oracleChecked = 0, oracleBad = 0;
    std::vector<uint8_t> got, want;
    uint32_t streamLsn = 0, streamLeft = 0;
    for (int op = 0; op < ops; ++op)
    {
        uint32_t lsn, n, dst = kOwned + pick(0u, 0x40u) * 0x800u;
        const uint32_t kind = pick(0u, 99u);
        if (streamLeft == 0u && kind < 40u)
        {
            const File &f = files[pick(0u, static_cast<uint32_t>(files.size() - 1u))];
            streamLsn = f.lsn + (f.size > 0x100000u ? pick(0u, (f.size - 0x100000u) / 0x800u) : 0u);
            streamLeft = pick(4u, 40u);
        }
        if (streamLeft != 0u) // a stream: 16-sector refills one after the other (the read-ahead's case)
        {
            lsn = streamLsn;
            n = 16u;
            streamLsn += n;
            --streamLeft;
        }
        else if (kind < 60u)
        {
            lsn = pick(0u, discSectors + 64u);
            n = pick(1u, 64u);
        }
        else if (kind < 70u) // metadata: volume descriptors and directories (served from .disc_meta)
        {
            lsn = pick(16u, 300u);
            n = pick(1u, 4u);
        }
        else if (kind < 80u) // across a file's end
        {
            const File &f = files[pick(0u, static_cast<uint32_t>(files.size() - 1u))];
            lsn = f.lsn + (f.size + 0x7ffu) / 0x800u - pick(1u, 3u);
            n = pick(2u, 8u);
        }
        else if (kind < 85u) // across the disc's end
        {
            lsn = discSectors - pick(1u, 8u);
            n = pick(1u, 16u);
        }
        else if (kind < 90u) // a destination not written yet / outside IOP RAM
        {
            lsn = pick(0u, discSectors - 64u);
            n = pick(1u, 16u);
            dst = pick(0u, 1u) ? kOwned + kOwnedSize - 0x800u : 0x1ff800u;
        }
        else if (kind < 93u) // zero sectors
        {
            lsn = pick(0u, discSectors);
            n = 0u;
        }
        else
        {
            lsn = pick(0u, discSectors - 64u);
            n = pick(1u, 64u);
        }
        const int32_t ret = cdvd.cdRead(lsn, n, dst);
        const int32_t err = cdvd.cdGetError();
        const auto cb = cdvd.takeCompletionCallback();
        const size_t bytes = std::min<size_t>(size_t{n} * 0x800u, IopMemory::RamSize - (dst & 0x1fffffu));
        got.assign(bytes, 0u);
        (void)memory.readRam(dst, got.data(), bytes);
        std::printf("%d lsn=%u n=%u dst=%x ret=%d err=%x cb=%x/%u hash=%016llx\n", op, lsn, n, dst, ret, err,
                    cb ? cb->address : 0u, cb ? cb->reason : 0u, (unsigned long long)fnv(got.data(), got.size()));
        // the independent oracle: a read inside one disc file, compared with that file read directly
        if (ret == 1 && n != 0u)
            for (const File &f : files)
                if (lsn >= f.lsn && lsn + n <= f.lsn + (f.size + 0x7ffu) / 0x800u && lsn > 300u)
                {
                    want.assign(size_t{n} * 0x800u, 0u);
                    std::ifstream in(host.root + "/" + f.path, std::ios::binary);
                    const uint64_t off = uint64_t{lsn - f.lsn} * 0x800u;
                    in.seekg(static_cast<std::streamoff>(off));
                    in.read(reinterpret_cast<char *>(want.data()), static_cast<std::streamsize>(std::min<uint64_t>(want.size(), f.size - off)));
                    ++oracleChecked;
                    if (want != got)
                    {
                        ++oracleBad;
                        std::fprintf(stderr, "oracle DIFF op %d lsn %u n %u file %s\n", op, lsn, n, f.path.c_str());
                    }
                    break;
                }
    }
    std::fprintf(stderr, "cdnative_test: %d ops, oracle checked %llu bad %llu\n", ops, (unsigned long long)oracleChecked,
                 (unsigned long long)oracleBad);
    return oracleBad == 0u ? 0 : 1;
}
