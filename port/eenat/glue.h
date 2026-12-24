// eenat-L00 (2026-12-24): the fixed part of the lots' glue (port/eenat/INTERFACE.md s. 5-6), included by the generated
// eenat_all.inc in gow2_ee_native.cpp's GLUE section (copied next to the runner files as eenat_glue.h): lot switches,
// the check wrapper of one native, the capture of the plain functions' inputs. Namespace eenat; uses ee1's dry
// environment (eenat_dry.h), ee1::Stats / compare / report / mode.
#pragma once
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <string>
#include <chrono>
#include <atomic>
#include <thread>

// the tail capture TUs (gen_all --capture-tail, own dry environment each) take the timer values from here
bool eenatLiveHwSrc(uint32_t addr, uint32_t &v);
namespace eenat
{
    struct Lot { const char *name; bool defOn; bool on; int fns; };

    static bool envFlag(const char *name, int &val) // 1 / 0 if set to a digit, else unchanged and false
    {
        const char *v = std::getenv(name);
        if (!v || !v[0]) return false;
        val = v[0] == '0' ? 0 : 1;
        return true;
    }
    // GOW_EENAT_OFF=0x143F28,13C010,...: functions dropped (bisecting)
    static bool isOff(uint32_t entry)
    {
        static std::vector<uint32_t> off = [] {
            std::vector<uint32_t> o;
            if (const char *v = std::getenv("GOW_EENAT_OFF"))
                for (const char *p = v; *p;)
                {
                    char *e = nullptr;
                    const unsigned long a = std::strtoul(p, &e, 16);
                    if (e == p) { ++p; continue; }
                    o.push_back((uint32_t)a);
                    p = e;
                }
            return o;
        }();
        for (uint32_t a : off) if (a == entry) return true;
        return false;
    }
    static void resolveLots(Lot *lots, int n)
    {
        int all = 0;
        const bool haveAll = envFlag("GOW_EENAT_ALL", all);
        for (int i = 0; i < n; ++i)
        {
            int v = lots[i].defOn ? 1 : 0;
            if (haveAll) v = all;
            char name[64];
            std::snprintf(name, sizeof(name), "GOW_EENAT_%s", lots[i].name);
            envFlag(name, v);
            lots[i].on = v != 0;
        }
    }

    // ---- EE timer registers on dry runs (dry.h dryHwRead, eenat-L00b): the live runtime's value, cached per dry pair ---
    static PS2Memory *g_hwMem = nullptr;
    static bool liveHwSrc(uint32_t addr, uint32_t &v)
    {
        if (!g_hwMem || !PS2Memory::isEeTimerRegister(addr)) return false;
        v = g_hwMem->eeTimerLoad(addr);
        return true;
    }
    static void hwInit(PS2Runtime &runtime) { g_hwMem = &runtime.memory(); ee1::g_dryHwSrc = liveHwSrc; }

    // ---- check mode of one native: native-dry against plain-dry at a fresh entry (as ee1's check27CB48) ----------
    template <class NatDry>
    PS2_NOINLINE static void checkNative(ee1::Stats &s, uint32_t entry, uint8_t *rdram, R5900Context *ctx, NatDry natDry, ee1::DryFn plain)
    {
        ++s.calls;
        if (ctx->pc == entry)
        {
            static R5900Context a, b; // EE executor thread only
            a = *ctx; b = *ctx;
            ee1::dryHwBegin();
            ee1::g_dry = &ee1::g_dryA; ee1::g_dryA.reset();
            natDry(rdram, &a);
            ee1::g_dry = &ee1::g_dryB; ee1::g_dryB.reset();
            { ee1::DryRuntime dr; plain(rdram, &b, &dr); }
            ee1::g_dry = nullptr;
            ee1::compare(s, a, b, *ctx);
        }
        ee1::report(s);
    }

    // ---- capture (GOW_EENAT_CAPTURE=<file>, GOW_EENAT_CAPTURE_N per function, default 600; _MS spacing, default 400) -------------------------
    // Record: u32 magic 'ENC1', u32 entry, u32 sizeof(R5900Context), u32 nreads, u64 call index, u32 read bytes, u32 0,
    // the R5900Context at entry, then nreads x {u32 addr, u32 size, size bytes} (the base bytes the plain dry run read).
    struct Cap
    {
        uint32_t entry; ee1::DryFn plain;
        PS2Runtime::RecompiledFunction prev;
        uint64_t calls, next, interval; int n; // (next / interval: unused since the time-based spacing)
        std::chrono::steady_clock::time_point last;
        // eenat-CAP: a tail function's plain oracle lives in its own TU (gen_all --capture-tail, eenat_tail_NN.cpp, own
        // dry environment): ext(extIdx, rdram, ctx, observer) runs it dry and returns the skip flag; plain is then null
        bool (*ext)(int, uint8_t *, R5900Context *, ee1::DryObserver, uint32_t *) = nullptr; int extIdx = 0;
        uint32_t skips = 0, written = 0; // dry runs not written (skip / read overflow) / written; 25 skips with none written: one log line with the reason
    };
    struct CapFile
    {
        std::FILE *f = nullptr; uint64_t bytes = 0, maxBytes = 2ull << 30; int perFn = 600; int spacingMs = 400; int tailPerFn = -1; // tailPerFn: GOW_EENAT_CAPTURE_TAIL_N (tail functions, Cap::ext), -1 = perFn
        uint64_t records = 0, skipped = 0, nreads = 0; bool overflow = false; bool full = false;
        std::vector<uint8_t> reads;
    };
    static CapFile g_capf;
    static void capObserve(uint32_t addr, uint32_t size, const uint8_t *base)
    {
        if (g_capf.reads.size() > (16u << 20)) { g_capf.overflow = true; return; }
        const size_t o = g_capf.reads.size();
        g_capf.reads.resize(o + 8 + size);
        std::memcpy(&g_capf.reads[o], &addr, 4); std::memcpy(&g_capf.reads[o + 4], &size, 4);
        std::memcpy(&g_capf.reads[o + 8], base, size);
        ++g_capf.nreads;
    }
    // eenat-CAP: watchdog of the dry runs (a stuck one stops the game: no vsync handler, no frames): the running entry
    // and its start; a thread prints `[eenat] capture: dry run of 0x... running N s` every 5 s while one lasts > 2 s.
    // GOW_EENAT_CAPTURE_SKIP=<hex>,<hex>,...: functions never captured (the ones the watchdog named).
    static std::atomic<uint32_t> g_capCur{0};
    static std::atomic<int64_t> g_capT0{0};
    static std::vector<uint32_t> g_capSkip;
    static int64_t capNowMs() { return std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
    static void capWatchdog()
    {
        for (;;)
        {
            std::this_thread::sleep_for(std::chrono::seconds(1));
            const uint32_t e = g_capCur.load(); const int64_t t0 = g_capT0.load(), d = capNowMs() - t0;
            if (e && d > 2000 && (d / 1000) % 5 == 2)
                std::fprintf(stderr, "[eenat] capture: dry run of 0x%06X running %lld s (%llu reads so far)\n", e, (long long)(d / 1000), (unsigned long long)g_capf.nreads);
        }
    }
    PS2_NOINLINE static void capture(Cap &c, uint8_t *rdram, const R5900Context *ctx)
    {
        if (ctx->pc != c.entry) return;
        if (!g_capSkip.empty() && c.n == 0 && c.calls == 0)
            for (uint32_t s : g_capSkip) if (s == c.entry) { c.n = 1 << 30; std::fprintf(stderr, "[eenat] capture: 0x%06X skipped (GOW_EENAT_CAPTURE_SKIP)\n", s); }
        const uint64_t k = c.calls++;
        if (c.n >= (c.ext && g_capf.tailPerFn >= 0 ? g_capf.tailPerFn : g_capf.perFn) || g_capf.full) return;
        // the first 25 fresh entries, then at most one per spacingMs (looked at every 64th call): spread over the run
        if (c.n >= 25)
        {
            if ((k & 63u) != 0) return;
            const auto now = std::chrono::steady_clock::now();
            if (std::chrono::duration_cast<std::chrono::milliseconds>(now - c.last).count() < g_capf.spacingMs) return;
            c.last = now;
        }
        else c.last = std::chrono::steady_clock::now();
        ++c.n;
        static R5900Context b; // EE executor thread only
        b = *ctx;
        g_capf.reads.clear(); g_capf.nreads = 0; g_capf.overflow = false;
        bool skip;
        g_capT0.store(capNowMs()); g_capCur.store(c.entry);
        uint32_t why[2] = {0u, 0u}; // skip kind (dry.h DryLog::skipKind) and address
        if (c.ext) skip = c.ext(c.extIdx, rdram, &b, capObserve, why);
        else
        {
            ee1::dryHwBegin();
            ee1::g_dry = &ee1::g_dryB; ee1::g_dryB.reset(); ee1::g_dryObs = capObserve;
            { ee1::DryRuntime dr; c.plain(rdram, &b, &dr); }
            ee1::g_dryObs = nullptr; ee1::g_dry = nullptr;
            skip = ee1::g_dryB.skip; why[0] = ee1::g_dryB.skipKind; why[1] = ee1::g_dryB.skipAddr;
        }
        g_capCur.store(0);
        if (skip || g_capf.overflow)
        {
            ++g_capf.skipped;
            if (++c.skips == 25 && c.written == 0)
                std::fprintf(stderr, "[eenat] capture: 0x%06X 25 dry runs not written, none written (%s kind %u at 0x%08X)\n", c.entry,
                             g_capf.overflow ? "read overflow" : "skip", why[0], why[1]);
            return;
        }
        ++c.written;
        const uint32_t hdr[4] = {0x31434E45u, c.entry, (uint32_t)sizeof(R5900Context), (uint32_t)g_capf.nreads};
        const uint32_t rb[2] = {(uint32_t)g_capf.reads.size(), 0u};
        std::fwrite(hdr, 4, 4, g_capf.f); std::fwrite(&k, 8, 1, g_capf.f); std::fwrite(rb, 4, 2, g_capf.f);
        std::fwrite(ctx, sizeof(R5900Context), 1, g_capf.f);
        std::fwrite(g_capf.reads.data(), 1, g_capf.reads.size(), g_capf.f);
        std::fflush(g_capf.f);
        g_capf.bytes += 32 + sizeof(R5900Context) + g_capf.reads.size();
        ++g_capf.records;
        if (g_capf.bytes >= g_capf.maxBytes) { g_capf.full = true; std::fprintf(stderr, "[eenat] capture: 2 GB cap reached, stopped\n"); }
        if ((g_capf.records & 1023u) == 0)
            std::fprintf(stderr, "[eenat] capture: %llu records, %llu skipped, %.1f MB\n", (unsigned long long)g_capf.records,
                         (unsigned long long)g_capf.skipped, g_capf.bytes / 1048576.0);
    }
    static bool captureOpen()
    {
        const char *p = std::getenv("GOW_EENAT_CAPTURE");
        if (!p || !p[0]) return false;
        if (const char *n = std::getenv("GOW_EENAT_CAPTURE_N")) g_capf.perFn = std::atoi(n);
        if (const char *n = std::getenv("GOW_EENAT_CAPTURE_MS")) g_capf.spacingMs = std::atoi(n);
        if (const char *n = std::getenv("GOW_EENAT_CAPTURE_TAIL_N")) g_capf.tailPerFn = std::atoi(n);
        if (const char *s = std::getenv("GOW_EENAT_CAPTURE_SKIP"))
            for (const char *q = s; *q;) { char *end; const unsigned long v = std::strtoul(q, &end, 16); if (end == q) break; g_capSkip.push_back((uint32_t)v); q = *end ? end + 1 : end; }
        std::thread(capWatchdog).detach();
        g_capf.f = std::fopen(p, "wb");
        if (!g_capf.f) { std::fprintf(stderr, "[eenat] capture: cannot open %s\n", p); return false; }
        std::setvbuf(g_capf.f, nullptr, _IOFBF, 1 << 20);
        std::fprintf(stderr, "[eenat] capture -> %s, %d entries per function, >= %d ms apart after the first 25\n", p, g_capf.perFn, g_capf.spacingMs);
        return true;
    }
} // namespace eenat
bool eenatLiveHwSrc(uint32_t addr, uint32_t &v) { return eenat::liveHwSrc(addr, v); }
