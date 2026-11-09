// God of War II (USA, SCUS-97481) game overrides.
// Game-specific hooks only; generic fixes belong in PS2Recomp. Every GoW1 hook is ported here only when a GoW II run
// shows it is needed. SDK addresses come from port/sdk_map.csv (GoW1 USA -> GoW II by masked byte signature) or
// tools/survey/sigfind.py; game code addresses must be found again (docs/status.md, docs/overrides.md).
#include "runtime/ee_scheduler.h"
#include "game_overrides.h"
#include "ps2_runtime.h"
#include "ps2_runtime_macros.h"
#include "ps2_host_backend.h"
#include "gow_pad2_packet.h"

#include <algorithm>
#include <array>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

namespace
{
    // Layer 1 of the dual-layer DVD starts here (disc/.disc_layout, docs/disc.md).
    constexpr uint32_t kLayer1StartLbn = 2083872u;

    void writeGuest32(uint8_t *rdram, uint32_t addr, uint32_t value)
    {
        if (addr == 0u)
            return;
        std::memcpy(rdram + (addr & 0x01FFFFFFu), &value, sizeof(value));
    }

    void returnTo(R5900Context *ctx, uint32_t value)
    {
        SET_GPR_S32(ctx, 2, static_cast<int32_t>(value));
        ctx->pc = GPR_U32(ctx, 31);
    }

    // ---- libcdvd ----
    // 0x2B6BF0 sceCdReadDvdDualInfo(int *on_dual, u32 *layer1_start): the original binds cdvdfsv's S-command server
    // (0x80000593, _sceCd_scmd_prechk 0x2B67A8) and spins forever, there is no cdvdfsv RPC on this IOP. Answer as the
    // disc: dual layer, layer 1 at kLayer1StartLbn.
    void gow2CdReadDvdDualInfo(uint8_t *rdram, R5900Context *ctx, PS2Runtime *)
    {
        writeGuest32(rdram, GPR_U32(ctx, 4), 1u);
        writeGuest32(rdram, GPR_U32(ctx, 5), kLayer1StartLbn);
        returnTo(ctx, 1u);
    }

    // ---- libsif ----
    // 0x2D4850 sceSifLoadStartModuleBuffer(iopAddr, argLen, args, int *result) (GoW1 0x298CE8): the embedded
    // check module ("ck01") is answered like a retail console, loaded and ended with NO_RESIDENT_END (1).
    void gow2LoadStartModuleBuffer(uint8_t *rdram, R5900Context *ctx, PS2Runtime *)
    {
        writeGuest32(rdram, GPR_U32(ctx, 7), 1u);
        returnTo(ctx, 0x40001000u);
    }

    // ---- EE timer 2 (libkernl) ----
    // 0x2D06A0 DelayThread(usec): the original waits on a semaphore signalled by a timer-2 alarm. Native scheduler
    // delay instead (0, or KE_CAN_NOT_WAIT with interrupts disabled), as in GoW1.
    void gow2DelayThread(uint8_t *, R5900Context *ctx, PS2Runtime *runtime)
    {
        ctx->pc = GPR_U32(ctx, 31);
        if ((ctx->cop0_status & 0x10000u) == 0u)
        {
            SET_GPR_S32(ctx, 2, static_cast<int32_t>(0x80008008u));
            return;
        }
        const uint64_t usec = GPR_U32(ctx, 4);
        runtime->eeScheduler().delayCurrent(usec * EeScheduler::kEeClockHz / 1000000u); // resumes with v0 = 0
    }

    // 0x2D5428 InitTimer, 0x2D5588 StartTimerSystemTime: success without programming timer 2.
    void gow2TimerSystemNoop(uint8_t *, R5900Context *ctx, PS2Runtime *)
    {
        SET_GPR_U64(ctx, 2, 0u);
        ctx->pc = GPR_U32(ctx, 31);
    }

    // ---- libpad2 / libdbc on the EE (as GoW1): sockets, state, profile and the 18-byte payload from the host pad ----
    struct PadSocket
    {
        bool open = false;
        uint32_t port = 0;
    };
    std::array<PadSocket, 2> g_padSockets{};

    PadSocket *padSocket(R5900Context *ctx)
    {
        const uint32_t handle = GPR_U32(ctx, 4);
        return handle < g_padSockets.size() && g_padSockets[handle].open ? &g_padSockets[handle] : nullptr;
    }

    uint8_t *padBuffer(uint8_t *rdram, uint32_t address, size_t size)
    {
        const uint32_t physical = address & 0x1fffffffu;
        return address && physical < 0x02000000u && size <= 0x02000000u - physical ? rdram + physical : nullptr;
    }

    void gow2Pad2Init(uint8_t *, R5900Context *ctx, PS2Runtime *)
    {
        g_padSockets = {};
        returnTo(ctx, 1u);
    }

    void gow2Pad2CreateSocket(uint8_t *rdram, R5900Context *ctx, PS2Runtime *)
    {
        const uint8_t *params = padBuffer(rdram, GPR_U32(ctx, 4), 12);
        uint32_t port = 0, slot = 0;
        if (params)
        {
            std::memcpy(&port, params + 4, 4);
            std::memcpy(&slot, params + 8, 4);
        }
        if (!params || port >= 2 || slot != 0 || (GPR_U32(ctx, 5) & 63u))
        {
            returnTo(ctx, 0xffffffffu);
            return;
        }
        for (uint32_t handle = 0; handle < g_padSockets.size(); ++handle)
        {
            if (g_padSockets[handle].open)
                continue;
            g_padSockets[handle] = {true, port};
            std::fprintf(stderr, "[gow2-pad2] socket=%u port=%u slot=%u\n", handle, port, slot);
            returnTo(ctx, handle);
            return;
        }
        returnTo(ctx, 0xffffffffu);
    }

    void gow2Pad2DeleteSocket(uint8_t *, R5900Context *ctx, PS2Runtime *)
    {
        PadSocket *socket = padSocket(ctx);
        if (socket)
            socket->open = false;
        returnTo(ctx, socket ? 1u : 0xffffffffu);
    }

    void gow2Pad2GetState(uint8_t *, R5900Context *ctx, PS2Runtime *)
    {
        const PadSocket *socket = padSocket(ctx);
        returnTo(ctx, socket && socket->port == 0 ? 1u : 0u); // only port 1 has a host pad
    }

    void gow2Pad2GetButtonProfile(uint8_t *rdram, R5900Context *ctx, PS2Runtime *)
    {
        uint8_t *buffer = padBuffer(rdram, GPR_U32(ctx, 5), 4);
        const PadSocket *socket = padSocket(ctx);
        if (!buffer || !socket || socket->port != 0)
        {
            returnTo(ctx, 0xffffffffu);
            return;
        }
        std::memset(buffer, 0xff, 4);
        returnTo(ctx, 4u);
    }

    // ---- test tooling (as GoW1's gowPad2ReadState, docs/testing.md) ----
    // GOW_PAD_TEST=1: the script alone drives pad 1 (host pad / keyboard ignored).
    // GOW_PAD_GUION="5:start,12:down,16:x*0.3,30:lup*4": presses at wall-clock seconds since the first pad read,
    //   held 0.7 s or "*<s>". Buttons: start select up down left right x circle square triangle l1 r1 l2 r2 (GoW1's
    //   Spanish names arriba abajo izquierda derecha circulo cuadrado triangulo also work); sticks lup ldown lleft
    //   lright rup rdown rleft rright.
    // GOW_PAD_CAPTURAS="t1,t2,...": the presented frame is written to gow_pad_test_<n>.ppm (cwd) at those seconds.
    // GOW_FPS_LOG=<s>: every s seconds "[gow2-fps]" with game frames per second (calls of the vid VSync wait
    //   0x186D38, one per game frame) and pad reads per second.
    unsigned g_padReads = 0;
    PS2Runtime::RecompiledFunction g_vsyncWaitOriginal = nullptr;

    // GOW_PNACH=<file.pnach> [GOW_PNACH_SECTIONS="Skip Cutscenes,Widescreen 16:9"]: PCSX2 patch files, applied the way
    // PCSX2 / ps2-web-recomp (scripts/pnach.py, runtime/src/system.cpp apply_patches) do: lines outside any section plus
    // the named sections; place 0 once at the first game frame, place 1 at every game frame (vid VSync wait). EE data
    // writes only (byte/short/word/double, extended 0/1/2). Patches inside .text (0x100000-0x2D7724) are refused: the
    // code is recompiled ahead of time, so they belong in port/recomp.toml `patches.instructions` + a recompile
    // (docs/patches.md). File: PCSX2 resources/patches.zip -> SCUS-97481_2F123FD8.pnach.
    struct PnachPatch { uint8_t place, size; uint32_t address; uint64_t value; };
    std::vector<PnachPatch> loadPnach()
    {
        std::vector<PnachPatch> out;
        const char *path = std::getenv("GOW_PNACH");
        if (!path)
            return out;
        std::vector<std::string> wanted;
        if (const char *s = std::getenv("GOW_PNACH_SECTIONS"))
        {
            std::stringstream list(s);
            for (std::string name; std::getline(list, name, ',');)
                wanted.push_back(name);
        }
        const auto trim = [](std::string t) {
            const auto a = t.find_first_not_of(" \t\r\n"), b = t.find_last_not_of(" \t\r\n");
            return a == std::string::npos ? std::string() : t.substr(a, b - a + 1);
        };
        std::ifstream in(path);
        if (!in)
            std::fprintf(stderr, "[gow2-pnach] cannot open %s\n", path);
        bool use = true; // lines before the first section always apply
        std::string section;
        for (std::string raw; std::getline(in, raw);)
        {
            std::string line = trim(raw.substr(0, raw.find("//")));
            if (line.size() > 1 && line.front() == '[' && line.back() == ']')
            {
                section = trim(line.substr(1, line.size() - 2));
                use = std::find(wanted.begin(), wanted.end(), section) != wanted.end();
                continue;
            }
            if (!use || line.compare(0, 6, "patch=") != 0)
                continue;
            std::vector<std::string> f;
            std::stringstream fields(line.substr(6));
            for (std::string x; std::getline(fields, x, ',');)
                f.push_back(trim(x));
            if (f.size() != 5 || f[1] != "EE")
            {
                std::fprintf(stderr, "[gow2-pnach] skipped: %s\n", line.c_str());
                continue;
            }
            PnachPatch p{static_cast<uint8_t>(std::strtoul(f[0].c_str(), nullptr, 10)), 0,
                         static_cast<uint32_t>(std::strtoul(f[2].c_str(), nullptr, 16)), std::strtoull(f[4].c_str(), nullptr, 16)};
            const std::string &kind = f[3];
            if (kind == "extended")
            {
                const uint32_t type = p.address >> 28;
                p.size = type == 0u ? 1u : type == 1u ? 2u : type == 2u ? 4u : 0u;
            }
            else
                p.size = kind == "byte" ? 1u : kind == "short" ? 2u : kind == "word" ? 4u : kind == "double" ? 8u : 0u;
            p.address &= kind == "extended" ? 0x0FFFFFFFu : 0x1FFFFFFFu;
            p.address &= 0x01FFFFFFu;
            if (p.size == 0u)
            {
                std::fprintf(stderr, "[gow2-pnach] unsupported type: %s\n", line.c_str());
                continue;
            }
            if (p.address >= 0x100000u && p.address < 0x2D7724u)
            {
                std::fprintf(stderr, "[gow2-pnach] code patch refused (needs recomp.toml + recompile): %s\n", line.c_str());
                continue;
            }
            std::fprintf(stderr, "[gow2-pnach] [%s] place %u %08x size %u = %llx\n", section.c_str(), p.place, p.address,
                         p.size, static_cast<unsigned long long>(p.value));
            out.push_back(p);
        }
        return out;
    }

    void applyPnach(uint8_t *rdram)
    {
        static const std::vector<PnachPatch> patches = loadPnach();
        static bool booted = false;
        for (const PnachPatch &p : patches)
            if (p.place != 0u || !booted)
                std::memcpy(rdram + p.address, &p.value, p.size); // little-endian host, as the guest
        booted = true;
    }

    void gow2VsyncWait(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        static const double period = [] { const char *v = std::getenv("GOW_FPS_LOG"); return v ? std::atof(v) : 0.0; }();
        static const auto start = std::chrono::steady_clock::now();
        static double mark = 0.0, addedFields = 0.0;
        static unsigned frames = 0, readsMark = 0;
        ++frames;
        // Guest time up to the wall clock once per frame (GoW1 gowFrameClock / EeScheduler::catchUpToWall, docs/play.md
        // "Frame clock"). Below 60 fps the EE runs behind the VBlank wall grid: the game counted fewer VBlanks / T0
        // ticks than wall time (slow motion) and the IOP, whose sample clock is the EE cycles granted to it, produced
        // too few samples (audio underruns of ~20 % at 48 fps). At most 4 fields per frame (the rest stays as lag);
        // catchUpToWall leaves a lag below 1/8 field alone and drops a lag above 250 ms (host stalls).
        // GOW_FCLK_CATCHUP=0 turns it off.
        static const bool catchUp = [] { const char *v = std::getenv("GOW_FCLK_CATCHUP"); return !(v && v[0] == '0'); }();
        if (catchUp && runtime)
            addedFields += runtime->eeScheduler().catchUpToWall(4u * (EeScheduler::kEeClockHz / 60u)) /
                           (EeScheduler::kEeClockHz / 60.0);
        const double seconds = std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();
        if (period > 0.0 && seconds - mark >= period)
        {
            const unsigned reads = g_padReads;
            std::fprintf(stderr, "[gow2-fps] t=%.1f fps=%.1f padreads/s=%.1f caught_up_fields/s=%.1f\n", seconds,
                         frames / (seconds - mark), (reads - readsMark) / (seconds - mark), addedFields / (seconds - mark));
            mark = seconds;
            frames = 0;
            readsMark = reads;
            addedFields = 0.0;
        }
        // GOW_MOVIE_NOW=1 (test): a movie that is loaded and waits for its start (movie state 0x2D8190 == 10, start flag
        // 0x33757C, set by 0x190E88 when the level script asks) starts at once, so movie tests skip the in-engine scene
        // before it (~170 s at the current PC speed for the intro).
        static const bool movieNow = std::getenv("GOW_MOVIE_NOW") != nullptr;
        if (movieNow && FAST_READ32(0x2D8190u) == 10u && FAST_READ32(0x33757Cu) == 0u)
        {
            FAST_WRITE32(0x33757Cu, 1u);
            std::fprintf(stderr, "[gow2-movie] start forced\n");
        }
        // GOW_DEBUG_SAVE=<seconds>[:<mode>] (test only): from <seconds> after the first VSync wait on, once the game is
        // in gameplay (state 0x2D8EC0 = 0xB / 0xF / 0x10, the states 0x25AA00 accepts), ask for the save-game menu as a
        // save altar's script does: the main loop 0x1DD6E0 calls 0x25AA00(*0x2D84C4) when the word is non-zero and
        // clears it (mode 1 = the save altar's "Save game?" menu; the save point name is then "* Not A Save Point *").
        // Once per run.
        static const char *debugSave = std::getenv("GOW_DEBUG_SAVE");
        if (debugSave)
        {
            static const double at = std::atof(debugSave);
            static const uint32_t mode = std::strchr(debugSave, ':') ? std::strtoul(std::strchr(debugSave, ':') + 1, nullptr, 0) : 1u;
            static bool done = false;
            static uint32_t lastState = ~0u;
            const uint32_t state = FAST_READ32(0x2D8EC0u);
            if (state != lastState)
            {
                std::fprintf(stderr, "[gow2-save] t=%.1f game state %u -> %u\n", seconds, lastState, state);
                lastState = state;
            }
            if (!done && seconds >= at && (state == 0xBu || state == 0xFu || state == 0x10u) && FAST_READ32(0x2D84C4u) == 0u)
            {
                FAST_WRITE32(0x2D84C4u, mode);
                std::fprintf(stderr, "[gow2-save] t=%.1f save menu requested (mode %u)\n", seconds, mode);
                done = true;
            }
        }
        applyPnach(rdram);
        g_vsyncWaitOriginal(rdram, ctx, runtime);
    }

    // Movie playback in real time (GoW1 gowMovieStreamService, docs/fmv.md "Speed"): the playing loop of the movie
    // function 0x1910A8 (0x191620..0x191828) never waits on a VBlank, so guest time only advances by executed cycles and
    // by the VSync waits of sceMpegGetPicture's picture pacing. Each iteration gets guest time up to the wall clock
    // before the loop's end test 0x191BD0 (called once per iteration, only by the movie): EeScheduler::catchUpToWall,
    // at most 4 fields per call. Before (catchUpToHost, the cycle of the due VBlank only = at most one field per
    // iteration) a host that needs more than ~1/60 s per iteration fell behind: the Switch spent ~60 ms per picture,
    // so guest time, the pictures (paced by the VSync tick) and the movie sound (the IOP's clock is the EE cycles
    // granted to it) all ran at ~0.55x. GOW_FCLK_CATCHUP=0 turns it off.
    // Test only: GOW_MOVIE_DIAG=1 prints per 5 s the loop iterations, the guest VSync ticks, the fields caught up and the
    // host time inside the loop's callees; GOW_MOVIE_HOSTLOAD_US=<us> spins that long in every iteration (a slow host).
    PS2Runtime::RecompiledFunction g_movieEndTestOriginal = nullptr;
    const bool g_movieDiag = std::getenv("GOW_MOVIE_DIAG") != nullptr;
    struct MovieDiag
    {
        std::chrono::steady_clock::time_point mark{};
        uint64_t tickMark = 0u, iterations = 0u, caughtCycles = 0u;
        double calleeMs[4] = {};
        uint64_t calleeCalls[4] = {};
    } g_movieDiagState;

    void gow2MovieEndTest(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        static const bool catchUp = [] { const char *v = std::getenv("GOW_FCLK_CATCHUP"); return !(v && v[0] == '0'); }();
        static const long hostLoadUs = [] { const char *v = std::getenv("GOW_MOVIE_HOSTLOAD_US"); return v ? std::atol(v) : 0l; }();
        if (hostLoadUs > 0)
        {
            const auto until = std::chrono::steady_clock::now() + std::chrono::microseconds(hostLoadUs);
            while (std::chrono::steady_clock::now() < until)
            {
            }
        }
        // GOW_MOVIE_CATCHUP=host (test only): the previous catchUpToHost (at most the due VBlank) for A/B runs
        static const bool hostOnly = [] { const char *v = std::getenv("GOW_MOVIE_CATCHUP"); return v && std::strcmp(v, "host") == 0; }();
        uint64_t caught = 0u;
        if (catchUp && runtime)
            caught = hostOnly ? runtime->eeScheduler().catchUpToHost(EeScheduler::kEeClockHz / 60u)
                              : runtime->eeScheduler().catchUpToWall(4u * (EeScheduler::kEeClockHz / 60u));
        if (g_movieDiag && runtime)
        {
            MovieDiag &d = g_movieDiagState;
            const auto now = std::chrono::steady_clock::now();
            const uint64_t tick = runtime->eeScheduler().currentVSyncTick();
            if (d.mark == std::chrono::steady_clock::time_point{})
            {
                d.mark = now;
                d.tickMark = tick;
            }
            ++d.iterations;
            d.caughtCycles += caught;
            const double s = std::chrono::duration<double>(now - d.mark).count();
            if (s >= 5.0)
            {
                std::fprintf(stderr,
                             "[gow2-movie] iter/s=%.1f vsync/s=%.1f caught_fields/s=%.1f ms/s: nodata %.0f (%llu) demux %.0f (%llu) "
                             "picture %.0f (%llu) drain %.0f (%llu)\n",
                             d.iterations / s, (tick - d.tickMark) / s, d.caughtCycles / (EeScheduler::kEeClockHz / 60.0) / s,
                             d.calleeMs[0] / s, static_cast<unsigned long long>(d.calleeCalls[0]), d.calleeMs[1] / s,
                             static_cast<unsigned long long>(d.calleeCalls[1]), d.calleeMs[2] / s,
                             static_cast<unsigned long long>(d.calleeCalls[2]), d.calleeMs[3] / s,
                             static_cast<unsigned long long>(d.calleeCalls[3]));
                d = MovieDiag{};
                d.mark = now;
                d.tickMark = tick;
            }
        }
        g_movieEndTestOriginal(rdram, ctx, runtime);
    }

    // GOW_MOVIE_DIAG: host time inside the movie loop's callees (0 nodata callback 0x192BA8, 1 demux step 0x192D20,
    // 2 picture 0x191AB0, 3 sound drain 0x191B58) up to its return or its unwinding into the scheduler (a wait / invocation).
    std::pair<uint32_t, PS2Runtime::RecompiledFunction> g_movieTimed[4] = {};
    template <int N>
    void gow2MovieTimed(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        struct Timer // also on the scheduler's EeDispatcherTransfer unwinding (a wait or an invocation)
        {
            std::chrono::steady_clock::time_point t0 = std::chrono::steady_clock::now();
            ~Timer()
            {
                g_movieDiagState.calleeMs[N] += std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
                ++g_movieDiagState.calleeCalls[N];
            }
        } timer;
        g_movieTimed[N].second(rdram, ctx, runtime);
    }

    // Diagnostics: 0x14D000 closes the open DMA cnt tag (*0x363FD8) of the display list (pointer *0x3636E8). Logs
    // calls where the pointer is below the tag (the qwc would wrap).
    PS2Runtime::RecompiledFunction g_closeTagOriginal = nullptr;
    void dumpDlRing();

    void gow2CloseTagDiag(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        uint32_t ptr = 0, tag = 0, start = 0;
        std::memcpy(&ptr, rdram + 0x3636E8u, 4);
        std::memcpy(&tag, rdram + 0x363FD8u, 4);
        std::memcpy(&start, rdram + 0x363FDCu, 4);
        static unsigned logged = 0;
        if (ptr <= tag && logged++ < 20u)
            std::fprintf(stderr, "[gow2-dl] close tag=%08x ptr=%08x start=%08x ra=%08x thread=%d\n", tag, ptr, start,
                         GPR_U32(ctx, 31), runtime->eeScheduler().currentThreadId());
        if (ptr <= tag && logged == 1u)
            dumpDlRing();
        g_closeTagOriginal(rdram, ctx, runtime);
    }

    // Diagnostics: ring of the last display-list calls (function, caller, list pointer before/after), printed at the
    // first bad tag close.
    struct DlEvent { uint32_t func, ra, before, after, pc; const void *ctx; bool enter; int thread; };
    std::array<DlEvent, 96> g_dlRing{};
    unsigned g_dlCount = 0;
    std::array<std::pair<uint32_t, PS2Runtime::RecompiledFunction>, 10> g_dlOriginals{};

    template <int N>
    void gow2DlTrace(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        uint32_t before = 0, after = 0;
        std::memcpy(&before, rdram + 0x3636E8u, 4);
        const uint32_t ra = GPR_U32(ctx, 31), pc = ctx->pc;
        const int thread = runtime->eeScheduler().currentThreadId();
        g_dlRing[g_dlCount++ % g_dlRing.size()] = {g_dlOriginals[N].first, ra, before, before, pc, ctx, true, thread};
        g_dlOriginals[N].second(rdram, ctx, runtime);
        std::memcpy(&after, rdram + 0x3636E8u, 4);
        g_dlRing[g_dlCount++ % g_dlRing.size()] = {g_dlOriginals[N].first, ra, before, after, ctx->pc, ctx, false, thread};
    }

    void dumpDlRing()
    {
        const unsigned n = std::min<unsigned>(g_dlCount, static_cast<unsigned>(g_dlRing.size()));
        for (unsigned i = g_dlCount - n; i < g_dlCount; ++i)
        {
            const DlEvent &e = g_dlRing[i % g_dlRing.size()];
            std::fprintf(stderr, "[gow2-dl] ring %s %06x ra=%08x pc=%08x ptr %08x -> %08x ctx=%p th=%d\n", e.enter ? "enter" : "leave",
                         e.func, e.ra, e.pc, e.before, e.after, e.ctx, e.thread);
        }
    }

    // Diagnostics: 0x14E380 (flip-time list kick, buffer *0x364004, list stack 0x3632E4/0x3632E8).
    PS2Runtime::RecompiledFunction g_flipKickOriginal = nullptr;

    void gow2FlipKickDiag(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        auto w = [rdram](uint32_t a) { uint32_t v = 0; std::memcpy(&v, rdram + (a & 0x01FFFFFCu), 4); return v; };
        const uint32_t buf = w(0x364004u);
        const uint32_t b0 = w(buf), b1 = w(buf + 4), depth = w(0x3632E4u), ptr = w(0x3636E8u);
        const bool resumed = ctx->pc != 0x14E380u;
        g_flipKickOriginal(rdram, ctx, runtime);
        static unsigned logged = 0;
        const uint32_t ptr2 = w(0x3636E8u);
        if ((ptr2 < 0x100000u || b1 < 0x100000u || resumed || depth != 0x100u) && logged++ < 20u)
            std::fprintf(stderr, "[gow2-dl] 14e380 pc=%08x buf=%08x {%08x %08x} depth=%x ptr=%08x -> ptr=%08x depth=%x buf1=%08x\n",
                         resumed ? 1u : 0u, buf, b0, b1, depth, ptr, ptr2, w(0x3632E4u), w(buf + 4));
    }

    // Diagnostics: movie-path display-list writer 0x126148 entries (thread, caller, list pointer).
    PS2Runtime::RecompiledFunction g_movieListOriginal = nullptr;

    void gow2MovieListDiag(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        uint32_t ptr = 0;
        std::memcpy(&ptr, rdram + 0x3636E8u, 4);
        static unsigned logged = 0;
        static unsigned resumes = 0;
        if (ctx->pc != 0x126148u && resumes++ < 20u)
            std::fprintf(stderr, "[gow2-dl] 126148 resume pc=%08x ptr=%08x t5=%08x thread=%d\n", ctx->pc, ptr, GPR_U32(ctx, 13),
                         runtime->eeScheduler().currentThreadId());
        if (ptr < 0x100000u)
        {
            auto w = [rdram](uint32_t a) { uint32_t v = 0; std::memcpy(&v, rdram + (a & 0x01FFFFFCu), 4); return v; };
            const uint32_t s2 = GPR_U32(ctx, 18), s3 = GPR_U32(ctx, 19), depth = w(0x3632E4u);
            std::fprintf(stderr, "[gow2-dl] bad list ptr=%08x s2=%08x s3=%08x s3[0..3]=%08x %08x %08x %08x depth=%u\n", ptr, s2, s3,
                         w(s3), w(s3 + 4), w(s3 + 8), w(s3 + 12), depth);
            for (uint32_t i = 0; i < 8u; ++i)
            {
                const uint32_t b = w(0x3632E8u + 4u * i);
                std::fprintf(stderr, "[gow2-dl]   stack[%u]=%08x {%08x %08x}\n", i, b, b ? w(b) : 0u, b ? w(b + 4) : 0u);
            }
        }
        if (logged++ < 10u)
            std::fprintf(stderr, "[gow2-dl] 126148 enter pc=%08x ptr=%08x ra=%08x thread=%d\n", ctx->pc, ptr, GPR_U32(ctx, 31),
                         runtime->eeScheduler().currentThreadId());
        g_movieListOriginal(rdram, ctx, runtime);
        std::memcpy(&ptr, rdram + 0x3636E8u, 4);
        if (logged <= 10u)
            std::fprintf(stderr, "[gow2-dl] 126148 leave pc=%08x ptr=%08x thread=%d\n", ctx->pc, ptr,
                         runtime->eeScheduler().currentThreadId());
    }

    void padTestApply(uint8_t *, PS2Runtime *runtime, uint8_t *state)
    {
        static const auto testStart = std::chrono::steady_clock::now();
        const double seconds = std::chrono::duration<double>(std::chrono::steady_clock::now() - testStart).count();
        ++g_padReads;
        static const bool test = [] { const char *v = std::getenv("GOW_PAD_TEST"); return v && std::strcmp(v, "1") == 0; }();
        if (!test)
            return;
        state[2] = state[3] = 0xFF;
        state[4] = state[5] = state[6] = state[7] = 128;
        for (size_t i = 8; i < 32; ++i)
            state[i] = 0;
        struct Press { double at; uint8_t byte; uint8_t mask; double hold; bool axis; };
        static const std::vector<Press> script = [] {
            std::vector<Press> presses;
            const char *text = std::getenv("GOW_PAD_GUION");
            if (!text)
                return presses;
            static const std::pair<const char *, std::pair<uint8_t, uint8_t>> buttons[] = {
                {"select", {2, 0x01}}, {"start", {2, 0x08}}, {"up", {2, 0x10}}, {"right", {2, 0x20}}, {"down", {2, 0x40}},
                {"left", {2, 0x80}}, {"arriba", {2, 0x10}}, {"derecha", {2, 0x20}}, {"abajo", {2, 0x40}},
                {"izquierda", {2, 0x80}}, {"l2", {3, 0x01}}, {"r2", {3, 0x02}}, {"l1", {3, 0x04}}, {"r1", {3, 0x08}},
                {"triangle", {3, 0x10}}, {"circle", {3, 0x20}}, {"x", {3, 0x40}}, {"square", {3, 0x80}},
                {"triangulo", {3, 0x10}}, {"circulo", {3, 0x20}}, {"cuadrado", {3, 0x80}}};
            // state[4..7] = RX, RY, LX, LY (0 = left/up, 255 = right/down)
            static const std::pair<const char *, std::pair<uint8_t, uint8_t>> sticks[] = {
                {"lleft", {6, 0}}, {"lright", {6, 255}}, {"lup", {7, 0}}, {"ldown", {7, 255}},
                {"rleft", {4, 0}}, {"rright", {4, 255}}, {"rup", {5, 0}}, {"rdown", {5, 255}}};
            std::string item;
            std::istringstream stream(text);
            while (std::getline(stream, item, ','))
            {
                const size_t colon = item.find(':');
                if (colon == std::string::npos)
                    continue;
                std::string name = item.substr(colon + 1);
                double hold = 0.7;
                if (const size_t star = name.find('*'); star != std::string::npos)
                {
                    hold = std::strtod(name.c_str() + star + 1, nullptr);
                    name.resize(star);
                }
                const double at = std::strtod(item.c_str(), nullptr);
                for (const auto &[button, bit] : buttons)
                    if (name == button)
                        presses.push_back({at, bit.first, bit.second, hold, false});
                for (const auto &[stick, axis] : sticks)
                    if (name == stick)
                        presses.push_back({at, axis.first, axis.second, hold, true});
            }
            return presses;
        }();
        for (const Press &press : script)
            if (seconds >= press.at && seconds < press.at + press.hold)
            {
                if (press.axis)
                    state[press.byte] = press.mask;
                else
                    state[press.byte] &= static_cast<uint8_t>(~press.mask);
            }
        static const std::vector<double> captures = [] {
            std::vector<double> times;
            if (const char *text = std::getenv("GOW_PAD_CAPTURAS"))
            {
                std::string item;
                std::istringstream stream(text);
                while (std::getline(stream, item, ','))
                    times.push_back(std::strtod(item.c_str(), nullptr));
            }
            return times;
        }();
        static size_t capture = 0;
        if (runtime && capture < captures.size() && seconds >= captures[capture])
        {
            std::vector<uint8_t> pixels;
            uint32_t width = 0, height = 0, display = 0, source = 0;
            bool preferred = false;
            if (runtime->gs().copyLatchedHostPresentationFrame(pixels, width, height, &display, &source, &preferred))
            {
                const std::string name = "gow_pad_test_" + std::to_string(capture) + ".ppm";
                std::ofstream file(name, std::ios::binary);
                file << "P6\n" << width << ' ' << height << "\n255\n";
                for (size_t i = 0; i + 3 < pixels.size(); i += 4)
                    file.write(reinterpret_cast<const char *>(pixels.data() + i), 3);
                std::fprintf(stderr, "[gow2-pad:test] frame=%s seconds=%.2f %ux%u\n", name.c_str(), seconds, width, height);
            }
            ++capture;
        }
    }

    void gow2Pad2Read(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        uint8_t *buffer = padBuffer(rdram, GPR_U32(ctx, 5), 18);
        const PadSocket *socket = padSocket(ctx);
        uint8_t state[32]{};
        if (!buffer || !socket || socket->port != 0 || !runtime || !runtime->padBackend().readState(0, 0, state, sizeof(state)))
        {
            returnTo(ctx, 0xffffffffu);
            return;
        }
#if !defined(PS2X_DK)
        // keyboard sticks only without any gamepad (WASD left, IJKL right)
        if (!IsGamepadAvailable(0) && !IsGamepadAvailable(1) && !IsGamepadAvailable(2) && !IsGamepadAvailable(3))
        {
            state[6] = IsKeyDown(KEY_A) ? 0 : IsKeyDown(KEY_D) ? 255 : 128;
            state[7] = IsKeyDown(KEY_W) ? 0 : IsKeyDown(KEY_S) ? 255 : 128;
            state[4] = IsKeyDown(KEY_J) ? 0 : IsKeyDown(KEY_L) ? 255 : 128;
            state[5] = IsKeyDown(KEY_I) ? 0 : IsKeyDown(KEY_K) ? 255 : 128;
        }
#endif
        padTestApply(rdram, runtime, state);
        const auto packet = gow_pad2::makePacket(state);
        std::memcpy(buffer, packet.data(), packet.size());
        returnTo(ctx, 18u);
    }

    constexpr uint8_t kVibProfile = 0x03u;

    void gow2VibGetProfile(uint8_t *rdram, R5900Context *ctx, PS2Runtime *)
    {
        uint8_t *profile = padBuffer(rdram, GPR_U32(ctx, 5), 1);
        const PadSocket *socket = padSocket(ctx);
        if (!profile || !socket || socket->port != 0)
        {
            returnTo(ctx, 0u);
            return;
        }
        profile[0] = kVibProfile;
        returnTo(ctx, 1u);
    }

    void gow2VibSetActParam(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        const PadSocket *socket = padSocket(ctx);
        const uint32_t profileSize = GPR_U32(ctx, 5), dataSize = GPR_U32(ctx, 7);
        const uint8_t *profile = padBuffer(rdram, GPR_U32(ctx, 6), profileSize);
        const uint8_t *data = padBuffer(rdram, GPR_U32(ctx, 8), dataSize);
        if (!socket || socket->port != 0 || !runtime || !profile || !data || profileSize == 0u || dataSize > 32u)
        {
            returnTo(ctx, 0u);
            return;
        }
        uint32_t bit = 0u;
        auto take = [&](uint32_t width) {
            uint32_t value = 0u;
            for (uint32_t i = 0; i < width && bit < dataSize * 8u; ++i, ++bit)
                value |= ((data[bit / 8u] >> (bit % 8u)) & 1u) << i;
            return value;
        };
        const bool small = (profile[0] & 1u) && take(1u) != 0u;
        const uint32_t large = (profile[0] & 2u) ? take(8u) : 0u;
        runtime->padBackend().setActuators(0, small, static_cast<uint8_t>(large));
        returnTo(ctx, 1u);
    }

    // GOW_THREAD_WATCH=<s>: every s seconds the live EE pc/ra and the EE threads (status, wait, pc, ra) on stderr.
    void startThreadWatch(PS2Runtime &runtime)
    {
        const char *watch = std::getenv("GOW_THREAD_WATCH");
        if (!watch)
            return;
        const double period = std::max(1.0, std::atof(watch));
        std::thread([&runtime, period] {
            for (;;)
            {
                std::this_thread::sleep_for(std::chrono::duration<double>(period));
                const R5900Context &cpu = runtime.cpu();
                std::fprintf(stderr, "[gow-threads] live pc=%08x ra=%08x\n", cpu.pc,
                             static_cast<uint32_t>(_mm_cvtsi128_si32(cpu.r[31])));
                const EeKernelSnapshot snapshot = runtime.eeScheduler().snapshot();
                std::fprintf(stderr, "[gow-threads] watch running=%d cycle=%llu\n", snapshot.runningThreadId,
                             static_cast<unsigned long long>(snapshot.eeCycle));
                for (const EeThreadSnapshot &t : snapshot.threads)
                    std::fprintf(stderr, "[gow-threads]   id=%d entry=%08x prio=%d status=%d wait=%d/%d pc=%08x ra=%08x\n", t.id,
                                 t.entry, t.currentPriority, int(t.status), int(t.waitReason), t.waitId, t.pc, t.ra);
                // GOW_PEEK=<hex addr>[:<words>],...: guest words printed with every watch (diagnostics).
                static const char *peek = std::getenv("GOW_PEEK");
                for (const char *p = peek; p && *p;)
                {
                    char *end = nullptr;
                    const uint32_t addr = static_cast<uint32_t>(std::strtoul(p, &end, 16));
                    if (end == p)
                        break;
                    uint32_t count = 1u;
                    if (*end == ':')
                        count = std::min(64u, static_cast<uint32_t>(std::strtoul(end + 1, &end, 10)));
                    std::fprintf(stderr, "[gow-peek] %08x:", addr);
                    for (uint32_t i = 0; i < count; ++i)
                    {
                        uint32_t w = 0u;
                        std::memcpy(&w, runtime.memory().getRDRAM() + ((addr + 4u * i) & 0x01FFFFFCu), 4u);
                        std::fprintf(stderr, " %08x", w);
                    }
                    std::fprintf(stderr, "\n");
                    p = (*end == ',') ? end + 1 : end;
                }
            }
        }).detach();
    }

    void applyGow2Overrides(PS2Runtime &runtime)
    {
        startThreadWatch(runtime);
        // The runtime's guest heap (SIF buffers etc.) below the ELF, as in GoW1: same load address 0x100000, the game
        // owns its own heap above .bss.
        runtime.setPrivateGuestHeap(0x000A0000u, 0x000FF000u);
        runtime.replaceFunction(0x002B6BF0u, gow2CdReadDvdDualInfo);
        runtime.replaceFunction(0x002D4850u, gow2LoadStartModuleBuffer);
        runtime.replaceFunction(0x002D06A0u, gow2DelayThread);
        runtime.replaceFunction(0x002D5428u, gow2TimerSystemNoop); // InitTimer
        runtime.replaceFunction(0x002D5588u, gow2TimerSystemNoop); // StartTimerSystemTime
        runtime.replaceFunction(0x002B78D8u, gow2Pad2Init);        // scePad2Init
        runtime.replaceFunction(0x002B7918u, gow2Pad2Init);        // scePad2End
        runtime.replaceFunction(0x002B7980u, gow2Pad2CreateSocket);
        runtime.replaceFunction(0x002B7A88u, gow2Pad2DeleteSocket);
        runtime.replaceFunction(0x002B7AE0u, gow2Pad2Read);
        runtime.replaceFunction(0x002B7BB8u, gow2Pad2GetButtonProfile);
        runtime.replaceFunction(0x002B7C88u, gow2Pad2GetState);
        runtime.replaceFunction(0x002B8080u, gow2VibGetProfile);
        runtime.replaceFunction(0x002B8100u, gow2VibSetActParam);
        if (std::getenv("GOW_DL_DIAG") && (g_closeTagOriginal = runtime.lookupFunction(0x0014D000u)) != nullptr)
            runtime.replaceFunction(0x0014D000u, gow2CloseTagDiag);
        if (std::getenv("GOW_DL_DIAG") && (g_flipKickOriginal = runtime.lookupFunction(0x0014E380u)) != nullptr)
            runtime.replaceFunction(0x0014E380u, gow2FlipKickDiag);
        if (std::getenv("GOW_DL_DIAG") && (g_movieListOriginal = runtime.lookupFunction(0x00126148u)) != nullptr)
            runtime.replaceFunction(0x00126148u, gow2MovieListDiag);
        if (std::getenv("GOW_DL_DIAG"))
        {
            const uint32_t traced[] = {0x14CF60u, 0x14D440u, 0x14D468u, 0x14D2E8u, 0x14D150u, 0x18ADD0u, 0x186E08u, 0x186C48u};
            const PS2Runtime::RecompiledFunction wrappers[] = {gow2DlTrace<0>, gow2DlTrace<1>, gow2DlTrace<2>, gow2DlTrace<3>,
                                                               gow2DlTrace<4>, gow2DlTrace<5>, gow2DlTrace<6>, gow2DlTrace<7>};
            for (int i = 0; i < 8; ++i)
                if ((g_dlOriginals[i].second = runtime.lookupFunction(traced[i])) != nullptr)
                {
                    g_dlOriginals[i].first = traced[i];
                    runtime.replaceFunction(traced[i], wrappers[i]);
                }
        }
        if ((g_vsyncWaitOriginal = runtime.lookupFunction(0x00186D38u)) != nullptr)
            runtime.replaceFunction(0x00186D38u, gow2VsyncWait); // vid VSync wait (GoW1 0x17A1D0), frame counter
        if ((g_movieEndTestOriginal = runtime.lookupFunction(0x00191BD0u)) != nullptr)
            runtime.replaceFunction(0x00191BD0u, gow2MovieEndTest); // movie loop: guest time kept at real time
        if (g_movieDiag)
        {
            const uint32_t timed[] = {0x192BA8u, 0x192D20u, 0x191AB0u, 0x191B58u};
            const PS2Runtime::RecompiledFunction wrappers[] = {gow2MovieTimed<0>, gow2MovieTimed<1>, gow2MovieTimed<2>,
                                                               gow2MovieTimed<3>};
            for (int i = 0; i < 4; ++i)
                if ((g_movieTimed[i].second = runtime.lookupFunction(timed[i])) != nullptr)
                {
                    g_movieTimed[i].first = timed[i];
                    runtime.replaceFunction(timed[i], wrappers[i]);
                }
        }
    }
}

PS2_REGISTER_GAME_OVERRIDE("God of War II (SCUS-97481)", "SCUS_974.81", 0x00100008u, 0u, applyGow2Overrides)
