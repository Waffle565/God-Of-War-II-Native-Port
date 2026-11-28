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
#if __has_include("ps2_native_mc2.h")
#include "ps2_native_mc2.h" // native libmc2 on a host save store (ext gow2-hw)
#define GOW2_NATIVE_MC2 1
#endif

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
    //   "r<k>+<s>:button": s seconds after the k-th GOW_DEBUG_SAVE request (k from 1), so menu inputs do not depend
    //   on how long the level took to load.
    // GOW_PAD_CAPTURAS="t1,t2,...": the presented frame is written to gow_pad_test_<n>.ppm (cwd) at those seconds.
    // GOW_FPS_LOG=<s>: every s seconds "[gow2-fps]" with game frames per second (calls of the vid VSync wait
    //   0x186D38, one per game frame) and pad reads per second.
    unsigned g_padReads = 0;
    // steady-clock times of the GOW_DEBUG_SAVE requests (anchors of the "r<k>+<s>:button" pad script items)
    std::array<std::chrono::steady_clock::time_point, 8> g_saveRequestAt{};
    unsigned g_saveRequests = 0;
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
        // Once per listed time.
        static const char *debugSave = std::getenv("GOW_DEBUG_SAVE");
        if (debugSave)
        {
            // several requests: GOW_DEBUG_SAVE=<s1>,<s2>,... (each once, in order; the mode applies to all)
            static const uint32_t mode = std::strchr(debugSave, ':') ? std::strtoul(std::strchr(debugSave, ':') + 1, nullptr, 0) : 1u;
            static const char *next = debugSave;
            const double at = next ? std::atof(next) : 0.0;
            const bool done = next == nullptr;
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
                if (g_saveRequests < g_saveRequestAt.size())
                    g_saveRequestAt[g_saveRequests++] = std::chrono::steady_clock::now();
                const char *comma = std::strchr(next, ',');
                next = comma ? comma + 1 : nullptr;
            }
        }
        // GOW_RAMDUMP="t1,t2,..." (test only, docs/pcsx2-compare.md): at those seconds the 32 MiB EE RAM is written to
        // gow_ram_<n>.bin (cwd), to compare with a PCSX2 savestate's eeMemory.bin (port/pcsx2cmp/p2s.py).
        static const char *ramDump = std::getenv("GOW_RAMDUMP");
        static unsigned ramDumps = 0;
        if (ramDump)
        {
            static const char *nextDump = ramDump;
            if (nextDump && seconds >= std::atof(nextDump))
            {
                char name[64];
                std::snprintf(name, sizeof(name), "gow_ram_%u.bin", ramDumps++);
                if (FILE *f = std::fopen(name, "wb"))
                {
                    std::fwrite(rdram, 1, 0x02000000u, f);
                    std::fclose(f);
                }
                std::fprintf(stderr, "[gow2-ramdump] t=%.1f %s state %u\n", seconds, name, FAST_READ32(0x2D8EC0u));
                const char *comma = std::strchr(nextDump, ',');
                nextDump = comma ? comma + 1 : nullptr;
            }
        }
        applyPnach(rdram);
        g_vsyncWaitOriginal(rdram, ctx, runtime);
    }

    // vid::WaitForDMAComplete (0x186E08, GoW1 0x17A2A0): after kicking the frame's DMA the game polls the GS FINISH flag
    // 0x2D8104 (1 = busy; the FINISH handler 0x18A278 sets 2) every 20000 iterations of `addiu $v0,$v0,-1; nop x4;
    // bnez $v0`, one 7-cycle checkpoint per iteration in the generated code. In fights the host spun there ~21 % of
    // the EE thread (~29 % of ee_ms). As GoW1's gowCountdownSkip: the iterations the checkpoint fast path would pass
    // anyway are taken in one step (EeScheduler::advanceQuietRepeated), so the next full checkpoint or the loop exit
    // comes at the same guest cycle with the same registers, timers and IOP state, and the EE sleeps at the next
    // scheduler deadline instead of spinning to it.
    void gow2CountdownSkip(PS2Runtime *runtime, R5900Context *ctx)
    {
        const uint32_t pending = GPR_U32(ctx, 2); // the back edge is taken with this value (non-zero)
        const uint64_t taken = runtime->eeScheduler().advanceQuietRepeated(7u, pending - 1u);
        SET_GPR_S32(ctx, 2, static_cast<int32_t>(pending - static_cast<uint32_t>(taken)));
    }

    // The recompiler's output for 0x186E08 (src/runner/sub_00186E08_0x186e08.cpp) with gow2CountdownSkip at the
    // countdown back edge 0x186EA8; registered for its entry and every resume PC. Regenerate it if the recompiler changes.
    void gow2VidWaitDmaComplete(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        switch (ctx->pc) {
            case 0x186e18u: goto label_186e18;
            case 0x186e20u: goto label_186e20;
            case 0x186e28u: goto label_186e28;
            case 0x186e90u: goto label_186e90;
            case 0x186e94u: goto label_186e94;
            case 0x186eecu: goto label_186eec;
            case 0x186ef4u: goto label_186ef4;
            default: break;
        }

        ctx->pc = 0x186e08u;

        // 0x186e08: 0x27bdfff0  addiu       $sp, $sp, -0x10
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967280));
        // 0x186e0c: 0xffbf0000  sd          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x186e0cu; WRITE64(ADD32(GPR_U32(ctx, 29), 0), GPR_U64(ctx, 31)); }
        // 0x186e10: 0xc062b4c  jal         func_18AD30
        ctx->pc = 0x186E10u;
        SET_GPR_U32(ctx, 31, 0x186E18u);
        ctx->pc = 0x18AD30u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x18AD30u, 0x186E10u, 0x186E18u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x186E18u;
    label_186e18:
        // 0x186e18: 0xc05360c  jal         func_14D830
        ctx->pc = 0x186E18u;
        SET_GPR_U32(ctx, 31, 0x186E20u);
        ctx->pc = 0x14D830u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x14D830u, 0x186E18u, 0x186E20u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x186E20u;
    label_186e20:
        // 0x186e20: 0xc097b78  jal         func_25EDE0
        ctx->pc = 0x186E20u;
        SET_GPR_U32(ctx, 31, 0x186E28u);
        ctx->pc = 0x25EDE0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x25EDE0u, 0x186E20u, 0x186E28u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x186E28u;
    label_186e28:
        // 0x186e28: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x186e2c: 0x3c070030  lui         $a3, 0x30
        SET_GPR_S32(ctx, 7, (int32_t)((uint32_t)48 << 16));
        // 0x186e30: 0x8c450000  lw          $a1, 0x0($v0)
        ctx->pc = 0x186e30u;
        SET_GPR_S32(ctx, 5, (int32_t)runtime->memory().eeTimerLoad(0x10000000u)); // MMIO: 0x10000000
        // 0x186e34: 0x8ce2d2f8  lw          $v0, -0x2D08($a3)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x2FD2F8u));
        // 0x186e38: 0xa2102b  sltu        $v0, $a1, $v0
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 5) < (uint64_t)GPR_U64(ctx, 2)) ? 1 : 0);
        // 0x186e3c: 0x10400005  beqz        $v0, . + 4 + (0x5 << 2)
        {
            const bool branch_taken_0x186e3c = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x186e40: 0x3c040033  lui         $a0, 0x33 (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)51 << 16));
            if (branch_taken_0x186e3c) {
                goto label_186e54;
            }
        }
        // 0x186e44: 0x3c030001  lui         $v1, 0x1
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)1 << 16));
        // 0x186e48: 0xdc826f20  ld          $v0, 0x6F20($a0)
        { constexpr uint32_t ps2_gen_pc = 0x186e48u; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 4), 28448))); }
        // 0x186e4c: 0x43102d  daddu       $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 3));
        // 0x186e50: 0xfc826f20  sd          $v0, 0x6F20($a0)
        { constexpr uint32_t ps2_gen_pc = 0x186e50u; WRITE64(ADD32(GPR_U32(ctx, 4), 28448), GPR_U64(ctx, 2)); }
    label_186e54:
        // 0x186e54: 0x3c020033  lui         $v0, 0x33
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
        // 0x186e58: 0x5183c  dsll32      $v1, $a1, 0
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 5) << (32 + 0));
        // 0x186e5c: 0xdc426f20  ld          $v0, 0x6F20($v0)
        { constexpr uint32_t ps2_gen_pc = 0x186e5cu; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 2), 28448))); }
        // 0x186e60: 0x3183e  dsrl32      $v1, $v1, 0
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) >> (32 + 0));
        // 0x186e64: 0x3c040037  lui         $a0, 0x37
        SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)55 << 16));
        // 0x186e68: 0x3c06002e  lui         $a2, 0x2E
        SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)46 << 16));
        // 0x186e6c: 0x43102d  daddu       $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 3));
        // 0x186e70: 0xace5d2f8  sw          $a1, -0x2D08($a3)
        { constexpr uint32_t ps2_gen_pc = 0x186e70u; WRITE32(ADD32(GPR_U32(ctx, 7), 4294955768), GPR_U32(ctx, 5)); }
        // 0x186e74: 0x8c83a698  lw          $v1, -0x5968($a0)
        SET_GPR_S32(ctx, 3, (int32_t)FAST_READ32(0x36A698u));
        // 0x186e78: 0x2103c  dsll32      $v0, $v0, 0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) << (32 + 0));
        // 0x186e7c: 0x2103f  dsra32      $v0, $v0, 0
        SET_GPR_S64(ctx, 2, GPR_S64(ctx, 2) >> (32 + 0));
        // 0x186e80: 0x3c04002e  lui         $a0, 0x2E
        SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)46 << 16));
        // 0x186e84: 0x431023  subu        $v0, $v0, $v1
        SET_GPR_S32(ctx, 2, (int32_t)SUB32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
        // 0x186e88: 0x1000000b  b           . + 4 + (0xB << 2)
        {
            const bool branch_taken_0x186e88 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x186E8Cu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x186E88u;
            // 0x186e8c: 0xac8280e4  sw          $v0, -0x7F1C($a0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 4), 4294934756), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x186e88) {
                goto label_186eb8;
            }
        }
    label_186e90:
        // 0x186e90: 0x401021  addu        $v0, $v0, $zero
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 0)));
    label_186e94:
        // 0x186e94: 0x2442ffff  addiu       $v0, $v0, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        // 0x186e98: 0x0  nop
        // NOP
        // 0x186e9c: 0x0  nop
        // NOP
        // 0x186ea0: 0x0  nop
        // NOP
        // 0x186ea4: 0x0  nop
        // NOP
        // 0x186ea8: 0x1440fffa  bnez        $v0, . + 4 + (-0x6 << 2)
        {
            const bool branch_taken_0x186ea8 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x186ea8) {
                ctx->pc = 0x186E94u;
                gow2CountdownSkip(runtime, ctx); // GOW-Port
                if (runtime->eeCheckpointDue(7u)) {
                    return;
                }
                goto label_186e94;
            }
        }
        // 0x186eb0: 0x0  nop
        // NOP
        // 0x186eb4: 0x0  nop
        // NOP
    label_186eb8:
        // 0x186eb8: 0x8cc38104  lw          $v1, -0x7EFC($a2)
        { constexpr uint32_t ps2_gen_pc = 0x186eb8u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 6), 4294934788))); }
        // 0x186ebc: 0x24020001  addiu       $v0, $zero, 0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x186ec0: 0x1062fff3  beq         $v1, $v0, . + 4 + (-0xD << 2)
        {
            const bool branch_taken_0x186ec0 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 2));
            // 0x186ec4: 0x24024e20  addiu       $v0, $zero, 0x4E20 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 20000));
            if (branch_taken_0x186ec0) {
                ctx->pc = 0x186E90u;
                if (runtime->eeCheckpointDue(14u)) {
                    return;
                }
                goto label_186e90;
            }
        }
        // 0x186ec8: 0x3c02002e  lui         $v0, 0x2E
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)46 << 16));
        // 0x186ecc: 0x2404003c  addiu       $a0, $zero, 0x3C
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 60));
        // 0x186ed0: 0x8c4280b8  lw          $v0, -0x7F48($v0)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x2D80B8u));
        // 0x186ed4: 0x82001a  div         $zero, $a0, $v0
        { int32_t divisor = GPR_S32(ctx, 2);    int32_t dividend = GPR_S32(ctx, 4);    if (divisor != 0) {        if (divisor == -1 && dividend == INT32_MIN) {            ctx->lo = (uint64_t)(int64_t)INT32_MIN; ctx->hi = 0;        } else {            ctx->lo = (uint64_t)(int64_t)(dividend / divisor);            ctx->hi = (uint64_t)(int64_t)(dividend % divisor);        }    } else {        ctx->lo = (dividend < 0) ? 1ull : 0xFFFFFFFFFFFFFFFFull; ctx->hi = (uint64_t)(int64_t)dividend;    } }
        // 0x186ed8: 0x50400001  beql        $v0, $zero, . + 4 + (0x1 << 2)
        {
            const bool branch_taken_0x186ed8 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            if (branch_taken_0x186ed8) {
                ctx->pc = 0x186EDCu;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x186ED8u;
                // 0x186edc: 0x1cd  break       0, 7 (Delay Slot)
                runtime->handleBreak(rdram, ctx);
                ctx->in_delay_slot = false;
                goto label_186ee0;
            }
        }
    label_186ee0:
        // 0x186ee0: 0x2012  mflo        $a0
        SET_GPR_U64(ctx, 4, ctx->lo);
        // 0x186ee4: 0xc061b4e  jal         func_186D38
        ctx->pc = 0x186EE4u;
        SET_GPR_U32(ctx, 31, 0x186EECu);
        ctx->pc = 0x186D38u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x186D38u, 0x186EE4u, 0x186EECu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x186EECu;
    label_186eec:
        // 0x186eec: 0xc061b12  jal         func_186C48
        ctx->pc = 0x186EECu;
        SET_GPR_U32(ctx, 31, 0x186EF4u);
        ctx->pc = 0x186C48u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x186C48u, 0x186EECu, 0x186EF4u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x186EF4u;
    label_186ef4:
        // 0x186ef4: 0xdfbf0000  ld          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x186ef4u; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x186ef8: 0x3e00008  jr          $ra
        ctx->pc = 0x186EF8u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x186efc: 0x27bd0010  addiu       $sp, $sp, 0x10 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 16));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x186EF8u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x186F00u;
    }

    // The recompiler's output for the vid VSync wait 0x186D38 (GoW1 0x17A1D0: wait until the VBlank count 0x2D8108 passes
    // its target, polling it every 2000 countdown iterations) with gow2CountdownSkip at both countdown back edges. Once
    // the DMA wait above stopped spinning, the host spun here instead (1.5 % of the EE thread in fights). gow2VsyncWait
    // calls it at the entry; registered for the resume PCs.
    void gow2VidWaitVSyncBody(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        switch (ctx->pc) {
            case 0x186d68u: goto label_186d68;
            case 0x186d6cu: goto label_186d6c;
            case 0x186dc0u: goto label_186dc0;
            case 0x186dc4u: goto label_186dc4;
            default: break;
        }

        ctx->pc = 0x186d38u;

        // 0x186d38: 0x2402ffff  addiu       $v0, $zero, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 4294967295));
        // 0x186d3c: 0x14820005  bne         $a0, $v0, . + 4 + (0x5 << 2)
        {
            const bool branch_taken_0x186d3c = (GPR_U64(ctx, 4) != GPR_U64(ctx, 2));
            // 0x186d40: 0x3c05002e  lui         $a1, 0x2E (Delay Slot)
            SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)46 << 16));
            if (branch_taken_0x186d3c) {
                goto label_186d54;
            }
        }
        // 0x186d44: 0x3c02002e  lui         $v0, 0x2E
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)46 << 16));
        // 0x186d48: 0x8c428108  lw          $v0, -0x7EF8($v0)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x2D8108u));
        // 0x186d4c: 0x24440001  addiu       $a0, $v0, 0x1
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 2), 1));
        // 0x186d50: 0x3c05002e  lui         $a1, 0x2E
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)46 << 16));
    label_186d54:
        // 0x186d54: 0x8ca28108  lw          $v0, -0x7EF8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x186d54u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 4294934792))); }
        // 0x186d58: 0x44102a  slt         $v0, $v0, $a0
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 2) < (int64_t)GPR_S64(ctx, 4)) ? 1 : 0);
        // 0x186d5c: 0x10400011  beqz        $v0, . + 4 + (0x11 << 2)
        {
            const bool branch_taken_0x186d5c = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x186d60: 0x3c02002e  lui         $v0, 0x2E (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)46 << 16));
            if (branch_taken_0x186d5c) {
                goto label_186da4;
            }
        }
        // 0x186d64: 0x240207d0  addiu       $v0, $zero, 0x7D0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2000));
    label_186d68:
        // 0x186d68: 0x401021  addu        $v0, $v0, $zero
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 0)));
    label_186d6c:
        // 0x186d6c: 0x2442ffff  addiu       $v0, $v0, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        // 0x186d70: 0x0  nop
        // NOP
        // 0x186d74: 0x0  nop
        // NOP
        // 0x186d78: 0x0  nop
        // NOP
        // 0x186d7c: 0x0  nop
        // NOP
        // 0x186d80: 0x1440fffa  bnez        $v0, . + 4 + (-0x6 << 2)
        {
            const bool branch_taken_0x186d80 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x186d80) {
                ctx->pc = 0x186D6Cu;
                gow2CountdownSkip(runtime, ctx); // GOW-Port
                if (runtime->eeCheckpointDue(7u)) {
                    return;
                }
                goto label_186d6c;
            }
        }
        // 0x186d88: 0x0  nop
        // NOP
        // 0x186d8c: 0x8ca28108  lw          $v0, -0x7EF8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x186d8cu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 4294934792))); }
        // 0x186d90: 0x44102a  slt         $v0, $v0, $a0
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 2) < (int64_t)GPR_S64(ctx, 4)) ? 1 : 0);
        // 0x186d94: 0x1440fff4  bnez        $v0, . + 4 + (-0xC << 2)
        {
            const bool branch_taken_0x186d94 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x186d98: 0x240207d0  addiu       $v0, $zero, 0x7D0 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2000));
            if (branch_taken_0x186d94) {
                ctx->pc = 0x186D68u;
                if (runtime->eeCheckpointDue(13u)) {
                    return;
                }
                goto label_186d68;
            }
        }
        // 0x186d9c: 0x10000016  b           . + 4 + (0x16 << 2)
        {
            const bool branch_taken_0x186d9c = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x186da0: 0x3c02002e  lui         $v0, 0x2E (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)46 << 16));
            if (branch_taken_0x186d9c) {
                goto label_186df8;
            }
        }
    label_186da4:
        // 0x186da4: 0x8c4280e0  lw          $v0, -0x7F20($v0)
        { constexpr uint32_t ps2_gen_pc = 0x186da4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 4294934752))); }
        // 0x186da8: 0x30420004  andi        $v0, $v0, 0x4
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)4);
        // 0x186dac: 0x14400012  bnez        $v0, . + 4 + (0x12 << 2)
        {
            const bool branch_taken_0x186dac = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x186db0: 0x3c02002e  lui         $v0, 0x2E (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)46 << 16));
            if (branch_taken_0x186dac) {
                goto label_186df8;
            }
        }
        // 0x186db4: 0x8ca28108  lw          $v0, -0x7EF8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x186db4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 4294934792))); }
        // 0x186db8: 0x24430001  addiu       $v1, $v0, 0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 2), 1));
        // 0x186dbc: 0x240207d0  addiu       $v0, $zero, 0x7D0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2000));
    label_186dc0:
        // 0x186dc0: 0x401021  addu        $v0, $v0, $zero
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 0)));
    label_186dc4:
        // 0x186dc4: 0x2442ffff  addiu       $v0, $v0, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        // 0x186dc8: 0x0  nop
        // NOP
        // 0x186dcc: 0x0  nop
        // NOP
        // 0x186dd0: 0x0  nop
        // NOP
        // 0x186dd4: 0x0  nop
        // NOP
        // 0x186dd8: 0x1440fffa  bnez        $v0, . + 4 + (-0x6 << 2)
        {
            const bool branch_taken_0x186dd8 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x186dd8) {
                ctx->pc = 0x186DC4u;
                gow2CountdownSkip(runtime, ctx); // GOW-Port
                if (runtime->eeCheckpointDue(7u)) {
                    return;
                }
                goto label_186dc4;
            }
        }
        // 0x186de0: 0x0  nop
        // NOP
        // 0x186de4: 0x8ca28108  lw          $v0, -0x7EF8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x186de4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 4294934792))); }
        // 0x186de8: 0x43102a  slt         $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 2) < (int64_t)GPR_S64(ctx, 3)) ? 1 : 0);
        // 0x186dec: 0x1440fff4  bnez        $v0, . + 4 + (-0xC << 2)
        {
            const bool branch_taken_0x186dec = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x186df0: 0x240207d0  addiu       $v0, $zero, 0x7D0 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2000));
            if (branch_taken_0x186dec) {
                ctx->pc = 0x186DC0u;
                if (runtime->eeCheckpointDue(13u)) {
                    return;
                }
                goto label_186dc0;
            }
        }
        // 0x186df4: 0x3c02002e  lui         $v0, 0x2E
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)46 << 16));
    label_186df8:
        // 0x186df8: 0xac408108  sw          $zero, -0x7EF8($v0)
        { constexpr uint32_t ps2_gen_pc = 0x186df8u; WRITE32(ADD32(GPR_U32(ctx, 2), 4294934792), GPR_U32(ctx, 0)); }
        // 0x186dfc: 0x3e00008  jr          $ra
        ctx->pc = 0x186DFCu;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x186DFCu, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x186E04u;
        // 0x186e04: 0x0  nop
        // NOP
        ctx->pc = 0x186e08u;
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
        struct Press { double at; uint8_t byte; uint8_t mask; double hold; bool axis; unsigned anchor; };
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
                unsigned anchor = 0;
                double at = 0.0;
                if (item[0] == 'r')
                {
                    char *plus = nullptr;
                    anchor = static_cast<unsigned>(std::strtoul(item.c_str() + 1, &plus, 10));
                    at = (plus && *plus == '+') ? std::strtod(plus + 1, nullptr) : 0.0;
                }
                else
                    at = std::strtod(item.c_str(), nullptr);
                for (const auto &[button, bit] : buttons)
                    if (name == button)
                        presses.push_back({at, bit.first, bit.second, hold, false, anchor});
                for (const auto &[stick, axis] : sticks)
                    if (name == stick)
                        presses.push_back({at, axis.first, axis.second, hold, true, anchor});
            }
            return presses;
        }();
        for (const Press &press : script)
        {
            double at = press.at;
            if (press.anchor)
            {
                if (press.anchor > g_saveRequests)
                    continue;
                at += std::chrono::duration<double>(g_saveRequestAt[press.anchor - 1u] - testStart).count();
            }
            if (seconds >= at && seconds < at + press.hold)
            {
                if (press.axis)
                    state[press.byte] = press.mask;
                else
                    state[press.byte] &= static_cast<uint8_t>(~press.mask);
            }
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

    // gow2-fullcheck (test only, docs/fullcheck.md): the game's own level warp and movie start, called from the pad read
    // (main loop, once per frame) in gameplay (state word 0x2D8EC0 == 0xB, a hero with health > 0).
    // GOW_WARP=<level>[;<level>...] (WAD names without .WAD, e.g. PEGA10): the level-script builtins LoadForWarp(level) /
    // Warp() (script VM builtin dispatcher 0x1D99D0, ids 4 / 5, jump table 0x2EC4A0, as GoW1's 0x1AFAD0) load the level
    // next to the current one and move Kratos to its warp point ("Jumping to warp point", 0x1DD180). Warp state:
    // 0x2D8484 slot or -1, 0x2D8488 level loaded, 0x2D848C warp requested, 0x2D84D8 warp due (Warp() = 0x1DD038 only
    // when loaded, so it is repeated). Both builtins need a hero (*0x2D8734) with health (+0x178) > 0.
    // GOW_WARP_DELAY=<s> (default 0.5) gameplay seconds before the first warp, GOW_WARP_STAY=<s> (default 60) per level.
    // GOW_MOVIE=<name>[:<flag>] (a PSS name without .PSS): GOW_MOVIE_DELAY (default 2) s after gameplay starts, the
    // script builtins' movie queue 0x1DD438(name, flag) (name -> 0x36AAB6, played by the checkpoint loader 0x1DD6E0
    // through 0x190B40). Logs `[gow2-warp]` / `[gow2-movie]`; `[gow2-hero]` prints the hero record 0x3357E0 (+0 the
    // 4x4 world matrix = the save's block A) before a warp and at every arrival, for port/cmp2/cardlevel.py --matrix.
    // (source: port/fullcheck/tools/warp_hook.cpp, inserted into port/overrides/gow2_overrides.cpp)
    void gow2RunGuest(uint8_t *rdram, R5900Context &call, PS2Runtime *runtime, uint32_t entry)
    {
        SET_GPR_U32(&call, 31, 0u);
        call.pc = entry;
        for (int steps = 0; call.pc != 0u && steps < 100000 && !runtime->isStopRequested(); ++steps)
            runtime->lookupFunction(call.pc)(rdram, &call, runtime);
    }

    void gow2WarpBuiltin(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime, uint32_t id, const std::string &zone)
    {
        const uint32_t vm = (GPR_U32(ctx, 29) - 0x800u) & ~0xFu, result = vm + 0x150u, name = vm + 0x160u;
        std::memset(rdram + vm, 0, 0x200);
        std::memcpy(rdram + name, zone.c_str(), std::min<size_t>(zone.size(), 31));
        std::memcpy(rdram + vm, &name, 4);
        const uint32_t depth = zone.empty() ? 0u : 1u;
        std::memcpy(rdram + vm + 0x140u, &depth, 4);
        R5900Context call = *ctx;
        SET_GPR_U32(&call, 4, 0u);
        SET_GPR_U32(&call, 5, id);
        SET_GPR_U32(&call, 6, result);
        SET_GPR_U32(&call, 7, vm);
        SET_GPR_U32(&call, 29, vm - 0x40u);
        gow2RunGuest(rdram, call, runtime, 0x001D99D0u);
    }

    void gow2HeroLog(uint8_t *rdram, const char *what)
    {
        float m[16];
        std::memcpy(m, rdram + 0x3357E0u, sizeof(m));
        std::fprintf(stderr, "[gow2-hero] %s matrix", what);
        for (float v : m)
            std::fprintf(stderr, " %.4f", v);
        std::fprintf(stderr, "\n");
    }

    void gow2WarpPoll(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        static const std::vector<std::string> zones = [] {
            std::vector<std::string> list;
            if (const char *text = std::getenv("GOW_WARP"))
            {
                std::string item;
                std::istringstream stream(text);
                while (std::getline(stream, item, ';'))
                    if (!item.empty())
                        list.push_back(item);
            }
            return list;
        }();
        static const char *movie = std::getenv("GOW_MOVIE");
        if (zones.empty() && !movie)
            return;
        auto rd = [rdram](uint32_t a) { uint32_t v; std::memcpy(&v, rdram + a, 4); return v; };
        static const auto start = std::chrono::steady_clock::now();
        const double now = std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();
        const uint32_t hero = rd(0x2D8734u) & 0x01FFFFFFu;
        const uint32_t heroObj = hero ? rd(hero) & 0x01FFFFFFu : 0u;
        float health = 0.0f;
        if (heroObj)
            std::memcpy(&health, rdram + heroObj + 0x178u, 4);
        const bool gameplay = rd(0x2D8EC0u) == 0xBu && heroObj != 0u && health > 0.0f;
        if (movie)
        {
            static const double movieDelay = std::getenv("GOW_MOVIE_DELAY") ? std::atof(std::getenv("GOW_MOVIE_DELAY")) : 2.0;
            static double movieAt = -1.0;
            static bool movieDone = false;
            if (!movieDone && gameplay && movieAt < 0.0)
                movieAt = now + movieDelay;
            if (!movieDone && gameplay && movieAt >= 0.0 && now >= movieAt)
            {
                movieDone = true;
                const std::string text(movie);
                const size_t colon = text.find(':');
                const std::string name = text.substr(0, colon);
                const uint32_t flag = colon == std::string::npos ? 0u : static_cast<uint32_t>(std::strtoul(text.c_str() + colon + 1, nullptr, 0));
                const uint32_t buf = (GPR_U32(ctx, 29) - 0x900u) & ~0xFu;
                std::memset(rdram + buf, 0, 0x40);
                std::memcpy(rdram + buf, name.c_str(), std::min<size_t>(name.size(), 0x30));
                R5900Context call = *ctx;
                SET_GPR_U32(&call, 4, buf);
                SET_GPR_U32(&call, 5, flag);
                SET_GPR_U32(&call, 29, buf - 0x100u);
                gow2RunGuest(rdram, call, runtime, 0x001DD438u);
                std::fprintf(stderr, "[gow2-movie] queued %s flag %u at %.1f s pending %u\n", name.c_str(), flag, now, rd(0x2D84F8u));
            }
        }
        if (zones.empty())
            return;
        static const double delay = std::getenv("GOW_WARP_DELAY") ? std::atof(std::getenv("GOW_WARP_DELAY")) : 0.5;
        static const double stay = std::getenv("GOW_WARP_STAY") ? std::atof(std::getenv("GOW_WARP_STAY")) : 60.0;
        static size_t next = 0;
        static double due = -1.0, requested = -1.0;
        static bool waiting = false;
        if (due < 0.0)
        {
            if (gameplay)
                due = now + delay;
            return;
        }
        if (waiting)
        {
            const bool done = rd(0x2D848Cu) == 0u && static_cast<int32_t>(rd(0x2D8484u)) < 0;
            if (!done && rd(0x2D8488u) != 0u && rd(0x2D84D8u) == 0u && gameplay)
                gow2WarpBuiltin(rdram, ctx, runtime, 5u, {});
            if (done && gameplay)
            {
                std::fprintf(stderr, "[gow2-warp] arrived %s at %.1f s (%.1f s)\n", zones[next - 1].c_str(), now, now - requested);
                gow2HeroLog(rdram, zones[next - 1].c_str());
                waiting = false;
                due = now + stay;
            }
            else if (now - requested > 90.0)
            {
                std::fprintf(stderr, "[gow2-warp] timeout %s at %.1f s (slot=%d loaded=%u request=%u due=%u)\n",
                             zones[next - 1].c_str(), now, static_cast<int32_t>(rd(0x2D8484u)), rd(0x2D8488u),
                             rd(0x2D848Cu), rd(0x2D84D8u));
                waiting = false;
                due = now;
            }
            return;
        }
        if (now < due || !gameplay)
            return;
        if (next >= zones.size())
        {
            std::fprintf(stderr, "[gow2-warp] done at %.1f s\n", now);
            due = 1e30;
            return;
        }
        const std::string &zone = zones[next++];
        std::fprintf(stderr, "[gow2-warp] request %s at %.1f s\n", zone.c_str(), now);
        gow2HeroLog(rdram, "before");
        requested = now;
        waiting = true;
        gow2WarpBuiltin(rdram, ctx, runtime, 4u, zone); // LoadForWarp(zone)
        gow2WarpBuiltin(rdram, ctx, runtime, 5u, {});   // Warp()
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
        gow2WarpPoll(rdram, ctx, runtime);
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

#ifdef PS2X_DIRECT_HW
    // ---- direct native hardware calls (gow2-hw1, docs/iop-native.md "Hardware-access inventory") ----
    // Library helpers that program the DMAC / GS CSR through registers known only at run time, replaced by calls of the
    // runtime's native services with the values they would have stored (no channel / CSR register written or read).
    // GOW_DIRECT_HW=0: the recompiled helpers (register path) as the oracle.

    // Movie player DMA helpers (Sony's movie sample library): channel table 0x2D9340 (VIF0 ... toSPR), per-channel
    // CHCR mode table 0x33E9D8. The address fix-up is theirs: KSEG / uncached aliases to physical, scratchpad
    // (0x70000000) to bit 31.
    uint32_t gow2DmaAddress(uint32_t address)
    {
        address &= 0xCFFFFFFFu;
        return (address & 0xC0000000u) ? address + 0x40000000u : address;
    }

    PS2Runtime::RecompiledFunction g_dmaSendNormalOriginal = nullptr, g_dmaSendChainOriginal = nullptr;

    // 0x2AAE50 (channel, madr, qwc): MADR, QWC, D_STAT clear, CHCR = mode | STR. Used for the IPU channels (3, 4).
    void gow2DmaSendNormal(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        const uint32_t channel = GPR_U32(ctx, 4);
        const uint32_t base = FAST_READ32(0x2D9340u + 4u * channel);
        if (base < 0x10008000u || base > 0x1000B400u)
            return g_dmaSendNormalOriginal(rdram, ctx, runtime); // not a VIF / GIF / IPU channel: as recompiled
        runtime->memory().dmaDirectNormal(base, gow2DmaAddress(GPR_U32(ctx, 5)), GPR_U32(ctx, 6));
        returnTo(ctx, FAST_READ32(0x33E9D8u + 4u * channel) | 0x100u);
    }

    // 0x2AAEC8 (channel, tag address): TADR, QWC = 0, D_STAT clear, CHCR = mode, source chain | STR. The movie's
    // picture packets on VIF1 (1) and GIF (2).
    void gow2DmaSendChain(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        const uint32_t channel = GPR_U32(ctx, 4);
        const uint32_t base = FAST_READ32(0x2D9340u + 4u * channel);
        if (base < 0x10008000u || base > 0x1000B400u)
            return g_dmaSendChainOriginal(rdram, ctx, runtime);
        runtime->memory().dmaDirectChain(base, gow2DmaAddress(GPR_U32(ctx, 5)));
        returnTo(ctx, (FAST_READ32(0x33E9D8u + 4u * channel) & 0xFFFFFFF3u) | 0x104u);
    }

    // 0x1901E8 (src, dst, skip bytes, block bytes, bytes): RAM -> scratchpad 0 in interleave mode (D_SQWC = skip/16 |
    // block/16 << 16), then scratchpad 0 -> RAM normal; waits for both (the movie sound deinterleaves its ADPCM
    // channels this way, docs/fmv.md).
    void gow2ScratchpadCopy(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        (void)rdram;
        const uint32_t sqwc = (GPR_U32(ctx, 6) >> 4) | ((GPR_U32(ctx, 7) >> 4) << 16);
        const uint32_t qwc = GPR_U32(ctx, 8) >> 4;
        runtime->memory().scratchpadDirect(false, GPR_U32(ctx, 4), 0u, qwc, sqwc & 0xFFu, (sqwc >> 16) & 0xFFu);
        runtime->memory().scratchpadDirect(true, GPR_U32(ctx, 5), 0u, qwc, 0u, 0u);
        returnTo(ctx, 0u);
    }

    // 0x18A278: the GS interrupt handler (vid). The recompiler's output (src/runner/sub_0018A278_0x18a278.cpp) with its
    // two hardware accesses as direct calls: the CSR load (only FINISH is tested) and the CSR store that acknowledges
    // FINISH. Regenerate it if the recompiler changes.
    void gow2GsFinishHandler(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
    #ifdef PS2_FUNCTION_LOG_TRACKER
        PS_LOG_ENTRY("sub_0018A278_0x18a278");
    #endif

        ctx->pc = 0x18a278u;

        // 0x18a278: 0x3c021200  lui         $v0, 0x1200
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4608 << 16));
        // 0x18a27c: 0x34421000  ori         $v0, $v0, 0x1000
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)4096);
        // 0x18a280: 0xdc420000  ld          $v0, 0x0($v0)
        ctx->pc = 0x18a280u;
        SET_GPR_U64(ctx, 2, (runtime->memory().gsFinishPending() ? 2ull : 0ull) /* direct: CSR & FINISH */);
        // 0x18a284: 0x30420002  andi        $v0, $v0, 0x2
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)2);
        // 0x18a288: 0x10400023  beqz        $v0, . + 4 + (0x23 << 2)
        {
            const bool branch_taken_0x18a288 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x18a28c: 0x3c020036  lui         $v0, 0x36 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)54 << 16));
            if (branch_taken_0x18a288) {
                goto label_18a318;
            }
        }
        // 0x18a290: 0x3c04002e  lui         $a0, 0x2E
        SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)46 << 16));
        // 0x18a294: 0x8c42381c  lw          $v0, 0x381C($v0)
        { constexpr uint32_t ps2_gen_pc = 0x18a294u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 14364))); }
        // 0x18a298: 0x24030002  addiu       $v1, $zero, 0x2
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
        // 0x18a29c: 0xac838104  sw          $v1, -0x7EFC($a0)
        do { uint32_t _value = static_cast<uint32_t>(GPR_U32(ctx, 3)); ps2TraceGuestWrite(rdram, 0x2D8104u, 4u, _value, 0u, "WRITE32", ctx); FAST_WRITE32(0x2D8104u, _value); } while (0);
        // 0x18a2a0: 0x30420004  andi        $v0, $v0, 0x4
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)4);
        // 0x18a2a4: 0x10400018  beqz        $v0, . + 4 + (0x18 << 2)
        {
            const bool branch_taken_0x18a2a4 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x18a2a8: 0x3c070030  lui         $a3, 0x30 (Delay Slot)
            SET_GPR_S32(ctx, 7, (int32_t)((uint32_t)48 << 16));
            if (branch_taken_0x18a2a4) {
                goto label_18a308;
            }
        }
        // 0x18a2ac: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x18a2b0: 0x8c460000  lw          $a2, 0x0($v0)
        ctx->pc = 0x18a2b0u;
        SET_GPR_S32(ctx, 6, (int32_t)runtime->memory().eeTimerLoad(0x10000000u)); // MMIO: 0x10000000
        // 0x18a2b4: 0x8ce2d2f8  lw          $v0, -0x2D08($a3)
        { constexpr uint32_t ps2_gen_pc = 0x18a2b4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 7), 4294955768))); }
        // 0x18a2b8: 0xc2102b  sltu        $v0, $a2, $v0
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 6) < (uint64_t)GPR_U64(ctx, 2)) ? 1 : 0);
        // 0x18a2bc: 0x10400005  beqz        $v0, . + 4 + (0x5 << 2)
        {
            const bool branch_taken_0x18a2bc = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x18a2c0: 0x3c040033  lui         $a0, 0x33 (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)51 << 16));
            if (branch_taken_0x18a2bc) {
                goto label_18a2d4;
            }
        }
        // 0x18a2c4: 0x3c030001  lui         $v1, 0x1
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)1 << 16));
        // 0x18a2c8: 0xdc826f20  ld          $v0, 0x6F20($a0)
        { constexpr uint32_t ps2_gen_pc = 0x18a2c8u; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 4), 28448))); }
        // 0x18a2cc: 0x43102d  daddu       $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 3));
        // 0x18a2d0: 0xfc826f20  sd          $v0, 0x6F20($a0)
        { constexpr uint32_t ps2_gen_pc = 0x18a2d0u; WRITE64(ADD32(GPR_U32(ctx, 4), 28448), GPR_U64(ctx, 2)); }
    label_18a2d4:
        // 0x18a2d4: 0x3c020033  lui         $v0, 0x33
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
        // 0x18a2d8: 0x6183c  dsll32      $v1, $a2, 0
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 6) << (32 + 0));
        // 0x18a2dc: 0xdc426f20  ld          $v0, 0x6F20($v0)
        { constexpr uint32_t ps2_gen_pc = 0x18a2dcu; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 2), 28448))); }
        // 0x18a2e0: 0x3183e  dsrl32      $v1, $v1, 0
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) >> (32 + 0));
        // 0x18a2e4: 0x3c040037  lui         $a0, 0x37
        SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)55 << 16));
        // 0x18a2e8: 0x3c05002e  lui         $a1, 0x2E
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)46 << 16));
        // 0x18a2ec: 0x43102d  daddu       $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 3));
        // 0x18a2f0: 0xace6d2f8  sw          $a2, -0x2D08($a3)
        { constexpr uint32_t ps2_gen_pc = 0x18a2f0u; WRITE32(ADD32(GPR_U32(ctx, 7), 4294955768), GPR_U32(ctx, 6)); }
        // 0x18a2f4: 0x8c83a69c  lw          $v1, -0x5964($a0)
        SET_GPR_S32(ctx, 3, (int32_t)FAST_READ32(0x36A69Cu));
        // 0x18a2f8: 0x2103c  dsll32      $v0, $v0, 0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) << (32 + 0));
        // 0x18a2fc: 0x2103f  dsra32      $v0, $v0, 0
        SET_GPR_S64(ctx, 2, GPR_S64(ctx, 2) >> (32 + 0));
        // 0x18a300: 0x431023  subu        $v0, $v0, $v1
        SET_GPR_S32(ctx, 2, (int32_t)SUB32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
        // 0x18a304: 0xaca280e8  sw          $v0, -0x7F18($a1)
        { constexpr uint32_t ps2_gen_pc = 0x18a304u; WRITE32(ADD32(GPR_U32(ctx, 5), 4294934760), GPR_U32(ctx, 2)); }
    label_18a308:
        // 0x18a308: 0x3c021200  lui         $v0, 0x1200
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4608 << 16));
        // 0x18a30c: 0x24030002  addiu       $v1, $zero, 0x2
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
        // 0x18a310: 0x34421000  ori         $v0, $v0, 0x1000
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)4096);
        // 0x18a314: 0xfc430000  sd          $v1, 0x0($v0)
        ctx->pc = 0x18a314u;
        if (GPR_U64(ctx, 3) & 2u) runtime->memory().gsFinishAck(); // direct: CSR = FINISH (acknowledge)
    label_18a318:
        // 0x18a318: 0xf  sync
        ctx->pc = 0x18a318u;
        // SYNC instruction - memory barrier
    // In recompiled code, we don't need explicit memory barriers
        // 0x18a31c: 0x42000038  ei
        ctx->cop0_status |= 0x10000; // Enable interrupts
        // 0x18a320: 0x3e00008  jr          $ra
        ctx->pc = 0x18A320u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x18a324: 0x102d  daddu       $v0, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 2, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x18A320u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x18A328u;
    }

    // GOW_SPR_DIAG=1 (either path): every 0x1901E8 copy with an FNV hash of its source and destination bytes, to compare
    // the direct calls with the register path call by call.
    PS2Runtime::RecompiledFunction g_scratchpadCopyInner = nullptr;
    unsigned g_scratchpadCopies = 0;
    void gow2ScratchpadCopyDiag(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        const uint32_t src = GPR_U32(ctx, 4), dst = GPR_U32(ctx, 5), skip = GPR_U32(ctx, 6), block = GPR_U32(ctx, 7),
                       bytes = GPR_U32(ctx, 8);
        const auto hash = [rdram](uint32_t address, uint32_t n) {
            uint64_t h = 1469598103934665603ull;
            for (uint32_t i = 0; i < n; ++i)
                h = (h ^ rdram[(address + i) & 0x01FFFFFFu]) * 1099511628211ull;
            return static_cast<unsigned long long>(h);
        };
        const uint32_t span = block ? (bytes / block) * (block + skip) : bytes;
        const unsigned long long before = hash(src, span);
        g_scratchpadCopyInner(rdram, ctx, runtime);
        std::fprintf(stderr, "[gow2-spr] #%u src=%08x dst=%08x skip=%u block=%u bytes=%u src_fnv=%016llx dst_fnv=%016llx\n",
                     ++g_scratchpadCopies, src, dst, skip, block, bytes, before, hash(dst, bytes));
    }

    void installDirectHardware2(PS2Runtime &runtime); // below
    void installDirectHardware3(PS2Runtime &runtime); // below
    void installDirectHardware4(PS2Runtime &runtime); // below
    void installDirectHardware5(PS2Runtime &runtime); // below

    void installDirectHardware(PS2Runtime &runtime)
    {
        static const bool sprDiag = std::getenv("GOW_SPR_DIAG") != nullptr;
        if (const char *v = std::getenv("GOW_DIRECT_HW"); v && v[0] == '0')
        {
            std::fprintf(stderr, "[gow2-hw] GOW_DIRECT_HW=0: movie DMA / scratchpad / FINISH helpers on the register path\n");
            if (sprDiag && (g_scratchpadCopyInner = runtime.lookupFunction(0x001901E8u)) != nullptr)
                runtime.replaceFunction(0x001901E8u, gow2ScratchpadCopyDiag);
            return;
        }
        if (sprDiag)
        {
            g_scratchpadCopyInner = gow2ScratchpadCopy;
            runtime.replaceFunction(0x001901E8u, gow2ScratchpadCopyDiag);
        }
        else
            runtime.replaceFunction(0x001901E8u, gow2ScratchpadCopy);
        g_dmaSendNormalOriginal = runtime.lookupFunction(0x002AAE50u);
        g_dmaSendChainOriginal = runtime.lookupFunction(0x002AAEC8u);
        if (g_dmaSendNormalOriginal && g_dmaSendChainOriginal)
        {
            runtime.replaceFunction(0x002AAE50u, gow2DmaSendNormal);
            runtime.replaceFunction(0x002AAEC8u, gow2DmaSendChain);
        }
        runtime.replaceFunction(0x0018A278u, gow2GsFinishHandler);
        installDirectHardware2(runtime);
        installDirectHardware3(runtime);
        installDirectHardware4(runtime);
        installDirectHardware5(runtime);
        // acceptance marker: a build without these overrides must not pass a default check (docs/status.md rules)
        std::fprintf(stderr, "[gow2-hw] direct hardware calls: on\n");
    }
#endif

#ifdef PS2X_DIRECT_HW

    // 0x2AA880: the movie player's per-picture display setter (called from its VBlank code 0x2A9128): SMODE2 / DISPFB1 /
    // DISPLAY1 through registers the recompiler did not resolve, as display-service calls.
    // The recompiler's output (src/runner/sub_002AA880_0x2aa880.cpp) with that access as a direct call; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2MovieDisplaySet(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x2aa9ccu: goto label_2aa9cc;
            case 0x2aa9d4u: goto label_2aa9d4;
            case 0x2aa9f8u: goto label_2aa9f8;
            case 0x2aaa00u: goto label_2aaa00;
            case 0x2aaa0cu: goto label_2aaa0c;
            case 0x2aaa18u: goto label_2aaa18;
            case 0x2aabecu: goto label_2aabec;
            case 0x2aac1cu: goto label_2aac1c;
            case 0x2aac50u: goto label_2aac50;
            case 0x2aac7cu: goto label_2aac7c;
            case 0x2aac84u: goto label_2aac84;
            default: break;
        }

        ctx->pc = 0x2aa880u;

        // 0x2aa880: 0x27bdff90  addiu       $sp, $sp, -0x70
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967184));
        // 0x2aa884: 0x3c021200  lui         $v0, 0x1200
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4608 << 16));
        // 0x2aa888: 0x7fb20040  sq          $s2, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aa888u; WRITE128(ADD32(GPR_U32(ctx, 29), 64), GPR_VEC(ctx, 18)); }
        // 0x2aa88c: 0x34421000  ori         $v0, $v0, 0x1000
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)4096);
        // 0x2aa890: 0x7fb40020  sq          $s4, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aa890u; WRITE128(ADD32(GPR_U32(ctx, 29), 32), GPR_VEC(ctx, 20)); }
        // 0x2aa894: 0x3c12002e  lui         $s2, 0x2E
        SET_GPR_S32(ctx, 18, (int32_t)((uint32_t)46 << 16));
        // 0x2aa898: 0x7fb50010  sq          $s5, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aa898u; WRITE128(ADD32(GPR_U32(ctx, 29), 16), GPR_VEC(ctx, 21)); }
        // 0x2aa89c: 0x3c06002e  lui         $a2, 0x2E
        SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)46 << 16));
        // 0x2aa8a0: 0x7fb00060  sq          $s0, 0x60($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aa8a0u; WRITE128(ADD32(GPR_U32(ctx, 29), 96), GPR_VEC(ctx, 16)); }
        // 0x2aa8a4: 0x3c070034  lui         $a3, 0x34
        SET_GPR_S32(ctx, 7, (int32_t)((uint32_t)52 << 16));
        // 0x2aa8a8: 0x7fb10050  sq          $s1, 0x50($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aa8a8u; WRITE128(ADD32(GPR_U32(ctx, 29), 80), GPR_VEC(ctx, 17)); }
        // 0x2aa8ac: 0x80a02d  daddu       $s4, $a0, $zero
        SET_GPR_U64(ctx, 20, (uint64_t)GPR_U64(ctx, 4) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2aa8b0: 0x7fb30030  sq          $s3, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aa8b0u; WRITE128(ADD32(GPR_U32(ctx, 29), 48), GPR_VEC(ctx, 19)); }
        // 0x2aa8b4: 0xffbf0000  sd          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aa8b4u; WRITE64(ADD32(GPR_U32(ctx, 29), 0), GPR_U64(ctx, 31)); }
        // 0x2aa8b8: 0x8e489338  lw          $t0, -0x6CC8($s2)
        SET_GPR_S32(ctx, 8, (int32_t)FAST_READ32(0x2D9338u));
        // 0x2aa8bc: 0xdc420000  ld          $v0, 0x0($v0)
        ctx->pc = 0x2aa8bcu;
        SET_GPR_U64(ctx, 2, runtime->memory().gsStatusLoad());
        // 0x2aa8c0: 0x8cc3933c  lw          $v1, -0x6CC4($a2)
        SET_GPR_S32(ctx, 3, (int32_t)FAST_READ32(0x2D933Cu));
        // 0x2aa8c4: 0x8d050044  lw          $a1, 0x44($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa8c4u; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 68))); }
        // 0x2aa8c8: 0x2137a  dsrl        $v0, $v0, 13
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) >> 13);
        // 0x2aa8cc: 0x8d130074  lw          $s3, 0x74($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa8ccu; SET_GPR_S32(ctx, 19, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 116))); }
        // 0x2aa8d0: 0x24630001  addiu       $v1, $v1, 0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 3), 1));
        // 0x2aa8d4: 0x30550001  andi        $s5, $v0, 0x1
        SET_GPR_U64(ctx, 21, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)1);
        // 0x2aa8d8: 0xacc3933c  sw          $v1, -0x6CC4($a2)
        { constexpr uint32_t ps2_gen_pc = 0x2aa8d8u; WRITE32(ADD32(GPR_U32(ctx, 6), 4294939452), GPR_U32(ctx, 3)); }
        // 0x2aa8dc: 0x38a50001  xori        $a1, $a1, 0x1
        SET_GPR_U64(ctx, 5, GPR_U64(ctx, 5) ^ (uint64_t)(uint16_t)1);
        // 0x2aa8e0: 0x8ce2e980  lw          $v0, -0x1680($a3)
        { constexpr uint32_t ps2_gen_pc = 0x2aa8e0u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 7), 4294961536))); }
        // 0x2aa8e4: 0x10400006  beqz        $v0, . + 4 + (0x6 << 2)
        {
            const bool branch_taken_0x2aa8e4 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            ctx->pc = 0x2AA8E8u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x2AA8E4u;
            // 0x2aa8e8: 0xad050044  sw          $a1, 0x44($t0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 8), 68), GPR_U32(ctx, 5));
            ctx->in_delay_slot = false;
            if (branch_taken_0x2aa8e4) {
                goto label_2aa900;
            }
        }
        // 0x2aa8ec: 0x3c031200  lui         $v1, 0x1200
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4608 << 16));
        // 0x2aa8f0: 0x24020004  addiu       $v0, $zero, 0x4
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 4));
        // 0x2aa8f4: 0xfc620000  sd          $v0, 0x0($v1)
        ctx->pc = 0x2aa8f4u;
        runtime->memory().gsDisplayStore(0x12000000u, GPR_U64(ctx, 2));
        // 0x2aa8f8: 0x1000001a  b           . + 4 + (0x1A << 2)
        {
            const bool branch_taken_0x2aa8f8 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x2AA8FCu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x2AA8F8u;
            // 0x2aa8fc: 0xace0e980  sw          $zero, -0x1680($a3) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 7), 4294961536), GPR_U32(ctx, 0));
            ctx->in_delay_slot = false;
            if (branch_taken_0x2aa8f8) {
                goto label_2aa964;
            }
        }
    label_2aa900:
        // 0x2aa900: 0xdd040000  ld          $a0, 0x0($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa900u; SET_GPR_U64(ctx, 4, READ64(ADD32(GPR_U32(ctx, 8), 0))); }
        // 0x2aa904: 0x3c031200  lui         $v1, 0x1200
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4608 << 16));
        // 0x2aa908: 0x3c021200  lui         $v0, 0x1200
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4608 << 16));
        // 0x2aa90c: 0x3c071200  lui         $a3, 0x1200
        SET_GPR_S32(ctx, 7, (int32_t)((uint32_t)4608 << 16));
        // 0x2aa910: 0xfc640000  sd          $a0, 0x0($v1)
        ctx->pc = 0x2aa910u;
        runtime->memory().gsDisplayStore(0x12000000u, GPR_U64(ctx, 4));
        // 0x2aa914: 0x34420020  ori         $v0, $v0, 0x20
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)32);
        // 0x2aa918: 0x34e70080  ori         $a3, $a3, 0x80
        SET_GPR_U64(ctx, 7, GPR_U64(ctx, 7) | (uint64_t)(uint16_t)128);
        // 0x2aa91c: 0x3c061200  lui         $a2, 0x1200
        SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)4608 << 16));
        // 0x2aa920: 0xdd030008  ld          $v1, 0x8($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa920u; SET_GPR_U64(ctx, 3, READ64(ADD32(GPR_U32(ctx, 8), 8))); }
        // 0x2aa924: 0x34c600a0  ori         $a2, $a2, 0xA0
        SET_GPR_U64(ctx, 6, GPR_U64(ctx, 6) | (uint64_t)(uint16_t)160);
        // 0x2aa928: 0x520c0  sll         $a0, $a1, 3
        SET_GPR_S32(ctx, 4, (int32_t)SLL32(GPR_U32(ctx, 5), 3));
        // 0x2aa92c: 0xfc430000  sd          $v1, 0x0($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa92cu; runtime->memory().gsDisplayStore(0x12000020u, GPR_U64(ctx, 3)); /* direct: SMODE2 */ }
        // 0x2aa930: 0x882021  addu        $a0, $a0, $t0
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 8)));
        // 0x2aa934: 0x3c051200  lui         $a1, 0x1200
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)4608 << 16));
        // 0x2aa938: 0x3c031200  lui         $v1, 0x1200
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4608 << 16));
        // 0x2aa93c: 0xdd020010  ld          $v0, 0x10($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa93cu; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 8), 16))); }
        // 0x2aa940: 0x34a50070  ori         $a1, $a1, 0x70
        SET_GPR_U64(ctx, 5, GPR_U64(ctx, 5) | (uint64_t)(uint16_t)112);
        // 0x2aa944: 0x34630090  ori         $v1, $v1, 0x90
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)144);
        // 0x2aa948: 0xfce20000  sd          $v0, 0x0($a3)
        { constexpr uint32_t ps2_gen_pc = 0x2aa948u; runtime->memory().gsDisplayStore(0x12000080u, GPR_U64(ctx, 2)); /* direct: DISPFB1 */ }
        // 0x2aa94c: 0xdd020018  ld          $v0, 0x18($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa94cu; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 8), 24))); }
        // 0x2aa950: 0xfcc20000  sd          $v0, 0x0($a2)
        { constexpr uint32_t ps2_gen_pc = 0x2aa950u; runtime->memory().gsDisplayStore(0x120000A0u, GPR_U64(ctx, 2)); /* direct: DISPLAY1 */ }
        // 0x2aa954: 0xdc820020  ld          $v0, 0x20($a0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa954u; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 4), 32))); }
        // 0x2aa958: 0xfca20000  sd          $v0, 0x0($a1)
        ctx->pc = 0x2aa958u;
        runtime->memory().gsDisplayStore(0x12000070u, GPR_U64(ctx, 2));
        // 0x2aa95c: 0xdc820030  ld          $v0, 0x30($a0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa95cu; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 4), 48))); }
        // 0x2aa960: 0xfc620000  sd          $v0, 0x0($v1)
        ctx->pc = 0x2aa960u;
        runtime->memory().gsDisplayStore(0x12000090u, GPR_U64(ctx, 2));
    label_2aa964:
        // 0x2aa964: 0x8e429338  lw          $v0, -0x6CC8($s2)
        { constexpr uint32_t ps2_gen_pc = 0x2aa964u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 4294939448))); }
        // 0x2aa968: 0x2404003c  addiu       $a0, $zero, 0x3C
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 60));
        // 0x2aa96c: 0x3c11002e  lui         $s1, 0x2E
        SET_GPR_S32(ctx, 17, (int32_t)((uint32_t)46 << 16));
        // 0x2aa970: 0x3c030034  lui         $v1, 0x34
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)52 << 16));
        // 0x2aa974: 0x8c420044  lw          $v0, 0x44($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa974u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 68))); }
        // 0x2aa978: 0x263092c0  addiu       $s0, $s1, -0x6D40
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 17), 4294939328));
        // 0x2aa97c: 0xdc63e9c8  ld          $v1, -0x1638($v1)
        SET_GPR_U64(ctx, 3, FAST_READ64(0x33E9C8u));
        // 0x2aa980: 0x441018  mult        $v0, $v0, $a0
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 4); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 2, (int32_t)result); }
        // 0x2aa984: 0x501021  addu        $v0, $v0, $s0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 16)));
        // 0x2aa988: 0x8c420000  lw          $v0, 0x0($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa988u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 0))); }
        // 0x2aa98c: 0xfc430080  sd          $v1, 0x80($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aa98cu; WRITE64(ADD32(GPR_U32(ctx, 2), 128), GPR_U64(ctx, 3)); }
        // 0x2aa990: 0x8e439338  lw          $v1, -0x6CC8($s2)
        { constexpr uint32_t ps2_gen_pc = 0x2aa990u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 4294939448))); }
        // 0x2aa994: 0x8c620048  lw          $v0, 0x48($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa994u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 72))); }
        // 0x2aa998: 0x10400024  beqz        $v0, . + 4 + (0x24 << 2)
        {
            const bool branch_taken_0x2aa998 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x2aa99c: 0x3c09002e  lui         $t1, 0x2E (Delay Slot)
            SET_GPR_S32(ctx, 9, (int32_t)((uint32_t)46 << 16));
            if (branch_taken_0x2aa998) {
                goto label_2aaa2c;
            }
        }
        // 0x2aa9a0: 0x8c620044  lw          $v0, 0x44($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9a0u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 68))); }
        // 0x2aa9a4: 0x5440000d  bnel        $v0, $zero, . + 4 + (0xD << 2)
        {
            const bool branch_taken_0x2aa9a4 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x2aa9a4) {
                ctx->pc = 0x2AA9A8u;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x2AA9A4u;
                // 0x2aa9a8: 0x8e04003c  lw          $a0, 0x3C($s0) (Delay Slot)
                SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 60)));
                ctx->in_delay_slot = false;
                goto label_2aa9dc;
            }
        }
        // 0x2aa9ac: 0x8e2492c0  lw          $a0, -0x6D40($s1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9acu; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 4294939328))); }
        // 0x2aa9b0: 0x846a005e  lh          $t2, 0x5E($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9b0u; SET_GPR_S32(ctx, 10, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 94))); }
        // 0x2aa9b4: 0x84650042  lh          $a1, 0x42($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9b4u; SET_GPR_S32(ctx, 5, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 66))); }
        // 0x2aa9b8: 0x84660058  lh          $a2, 0x58($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9b8u; SET_GPR_S32(ctx, 6, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 88))); }
        // 0x2aa9bc: 0x8467005a  lh          $a3, 0x5A($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9bcu; SET_GPR_S32(ctx, 7, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 90))); }
        // 0x2aa9c0: 0x8468005c  lh          $t0, 0x5C($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9c0u; SET_GPR_S32(ctx, 8, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 92))); }
        // 0x2aa9c4: 0xc0aa666  jal         func_2A9998
        ctx->pc = 0x2AA9C4u;
        SET_GPR_U32(ctx, 31, 0x2AA9CCu);
        ctx->pc = 0x2AA9C8u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2AA9C4u;
        // 0x2aa9c8: 0x8469004c  lh          $t1, 0x4C($v1) (Delay Slot)
        SET_GPR_S32(ctx, 9, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 76)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2A9998u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2A9998u, 0x2AA9C4u, 0x2AA9CCu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AA9CCu;
    label_2aa9cc:
        // 0x2aa9cc: 0xc0aa650  jal         func_2A9940
        ctx->pc = 0x2AA9CCu;
        SET_GPR_U32(ctx, 31, 0x2AA9D4u);
        ctx->pc = 0x2AA9D0u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2AA9CCu;
        // 0x2aa9d0: 0x8e2492c0  lw          $a0, -0x6D40($s1) (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 4294939328)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2A9940u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2A9940u, 0x2AA9CCu, 0x2AA9D4u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AA9D4u;
    label_2aa9d4:
        // 0x2aa9d4: 0x1000000b  b           . + 4 + (0xB << 2)
        {
            const bool branch_taken_0x2aa9d4 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x2AA9D8u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x2AA9D4u;
            // 0x2aa9d8: 0x8e449338  lw          $a0, -0x6CC8($s2) (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 4294939448)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x2aa9d4) {
                goto label_2aaa04;
            }
        }
    label_2aa9dc:
        // 0x2aa9dc: 0x846a005e  lh          $t2, 0x5E($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9dcu; SET_GPR_S32(ctx, 10, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 94))); }
        // 0x2aa9e0: 0x84650040  lh          $a1, 0x40($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9e0u; SET_GPR_S32(ctx, 5, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 64))); }
        // 0x2aa9e4: 0x84660058  lh          $a2, 0x58($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9e4u; SET_GPR_S32(ctx, 6, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 88))); }
        // 0x2aa9e8: 0x8467005a  lh          $a3, 0x5A($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9e8u; SET_GPR_S32(ctx, 7, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 90))); }
        // 0x2aa9ec: 0x8468005c  lh          $t0, 0x5C($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aa9ecu; SET_GPR_S32(ctx, 8, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 92))); }
        // 0x2aa9f0: 0xc0aa666  jal         func_2A9998
        ctx->pc = 0x2AA9F0u;
        SET_GPR_U32(ctx, 31, 0x2AA9F8u);
        ctx->pc = 0x2AA9F4u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2AA9F0u;
        // 0x2aa9f4: 0x8469004c  lh          $t1, 0x4C($v1) (Delay Slot)
        SET_GPR_S32(ctx, 9, (int16_t)READ16(ADD32(GPR_U32(ctx, 3), 76)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2A9998u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2A9998u, 0x2AA9F0u, 0x2AA9F8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AA9F8u;
    label_2aa9f8:
        // 0x2aa9f8: 0xc0aa650  jal         func_2A9940
        ctx->pc = 0x2AA9F8u;
        SET_GPR_U32(ctx, 31, 0x2AAA00u);
        ctx->pc = 0x2AA9FCu;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2AA9F8u;
        // 0x2aa9fc: 0x8e04003c  lw          $a0, 0x3C($s0) (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 60)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2A9940u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2A9940u, 0x2AA9F8u, 0x2AAA00u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AAA00u;
    label_2aaa00:
        // 0x2aaa00: 0x8e449338  lw          $a0, -0x6CC8($s2)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa00u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 4294939448))); }
    label_2aaa04:
        // 0x2aaa04: 0xc0aa6f0  jal         func_2A9BC0
        ctx->pc = 0x2AAA04u;
        SET_GPR_U32(ctx, 31, 0x2AAA0Cu);
        // 0x2aaa08: 0x280282d  daddu       $a1, $s4, $zero (Delay Slot)
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 20) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2A9BC0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2A9BC0u, 0x2AAA04u, 0x2AAA0Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AAA0Cu;
    label_2aaa0c:
        // 0x2aaa0c: 0x8e449338  lw          $a0, -0x6CC8($s2)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa0cu; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 4294939448))); }
        // 0x2aaa10: 0xc0aa78c  jal         func_2A9E30
        ctx->pc = 0x2AAA10u;
        SET_GPR_U32(ctx, 31, 0x2AAA18u);
        // 0x2aaa14: 0x260282d  daddu       $a1, $s3, $zero (Delay Slot)
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 19) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2A9E30u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2A9E30u, 0x2AAA10u, 0x2AAA18u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AAA18u;
    label_2aaa18:
        // 0x2aaa18: 0x8e439338  lw          $v1, -0x6CC8($s2)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa18u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 4294939448))); }
        // 0x2aaa1c: 0x8c620048  lw          $v0, 0x48($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa1cu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 72))); }
        // 0x2aaa20: 0x2442ffff  addiu       $v0, $v0, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        // 0x2aaa24: 0xac620048  sw          $v0, 0x48($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa24u; WRITE32(ADD32(GPR_U32(ctx, 3), 72), GPR_U32(ctx, 2)); }
        // 0x2aaa28: 0x3c09002e  lui         $t1, 0x2E
        SET_GPR_S32(ctx, 9, (int32_t)((uint32_t)46 << 16));
    label_2aaa2c:
        // 0x2aaa2c: 0x8d289338  lw          $t0, -0x6CC8($t1)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa2cu; SET_GPR_S32(ctx, 8, (int32_t)READ32(ADD32(GPR_U32(ctx, 9), 4294939448))); }
        // 0x2aaa30: 0x8d020070  lw          $v0, 0x70($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa30u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 112))); }
        // 0x2aaa34: 0x1040001f  beqz        $v0, . + 4 + (0x1F << 2)
        {
            const bool branch_taken_0x2aaa34 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x2aaa38: 0x2403003c  addiu       $v1, $zero, 0x3C (Delay Slot)
            SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 60));
            if (branch_taken_0x2aaa34) {
                goto label_2aaab4;
            }
        }
        // 0x2aaa3c: 0x8d040044  lw          $a0, 0x44($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa3cu; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 68))); }
        // 0x2aaa40: 0x9502005a  lhu         $v0, 0x5A($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa40u; SET_GPR_ZE32(ctx, 2, (uint16_t)READ16(ADD32(GPR_U32(ctx, 8), 90))); }
        // 0x2aaa44: 0x24050800  addiu       $a1, $zero, 0x800
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 2048));
        // 0x2aaa48: 0x832018  mult        $a0, $a0, $v1
        { int64_t result = (int64_t)GPR_S32(ctx, 4) * (int64_t)GPR_S32(ctx, 3); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 4, (int32_t)result); }
        // 0x2aaa4c: 0x262692c0  addiu       $a2, $s1, -0x6D40
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 17), 4294939328));
        // 0x2aaa50: 0x9503005c  lhu         $v1, 0x5C($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa50u; SET_GPR_ZE32(ctx, 3, (uint16_t)READ16(ADD32(GPR_U32(ctx, 8), 92))); }
        // 0x2aaa54: 0x21400  sll         $v0, $v0, 16
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 16));
        // 0x2aaa58: 0x21443  sra         $v0, $v0, 17
        SET_GPR_S32(ctx, 2, SRA32(GPR_S32(ctx, 2), 17));
        // 0x2aaa5c: 0x31c00  sll         $v1, $v1, 16
        SET_GPR_S32(ctx, 3, (int32_t)SLL32(GPR_U32(ctx, 3), 16));
        // 0x2aaa60: 0xa21023  subu        $v0, $a1, $v0
        SET_GPR_S32(ctx, 2, (int32_t)SUB32(GPR_U32(ctx, 5), GPR_U32(ctx, 2)));
        // 0x2aaa64: 0x31c43  sra         $v1, $v1, 17
        SET_GPR_S32(ctx, 3, SRA32(GPR_S32(ctx, 3), 17));
        // 0x2aaa68: 0x862021  addu        $a0, $a0, $a2
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 6)));
        // 0x2aaa6c: 0xa32823  subu        $a1, $a1, $v1
        SET_GPR_S32(ctx, 5, (int32_t)SUB32(GPR_U32(ctx, 5), GPR_U32(ctx, 3)));
        // 0x2aaa70: 0x8c840000  lw          $a0, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa70u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 0))); }
        // 0x2aaa74: 0x52900  sll         $a1, $a1, 4
        SET_GPR_S32(ctx, 5, (int32_t)SLL32(GPR_U32(ctx, 5), 4));
        // 0x2aaa78: 0x16a00004  bnez        $s5, . + 4 + (0x4 << 2)
        {
            const bool branch_taken_0x2aaa78 = (GPR_U64(ctx, 21) != GPR_U64(ctx, 0));
            // 0x2aaa7c: 0x21938  dsll        $v1, $v0, 4 (Delay Slot)
            SET_GPR_U64(ctx, 3, GPR_U64(ctx, 2) << 4);
            if (branch_taken_0x2aaa78) {
                goto label_2aaa8c;
            }
        }
        // 0x2aaa80: 0x24a20008  addiu       $v0, $a1, 0x8
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 5), 8));
        // 0x2aaa84: 0x10000002  b           . + 4 + (0x2 << 2)
        {
            const bool branch_taken_0x2aaa84 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x2aaa88: 0x2103c  dsll32      $v0, $v0, 0 (Delay Slot)
            SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) << (32 + 0));
            if (branch_taken_0x2aaa84) {
                goto label_2aaa90;
            }
        }
    label_2aaa8c:
        // 0x2aaa8c: 0x5103c  dsll32      $v0, $a1, 0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 5) << (32 + 0));
    label_2aaa90:
        // 0x2aaa90: 0x621025  or          $v0, $v1, $v0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 3) | GPR_U64(ctx, 2));
        // 0x2aaa94: 0xfc820030  sd          $v0, 0x30($a0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaa94u; WRITE64(ADD32(GPR_U32(ctx, 4), 48), GPR_U64(ctx, 2)); }
        // 0x2aaa98: 0x2403003c  addiu       $v1, $zero, 0x3C
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 60));
        // 0x2aaa9c: 0x262492c0  addiu       $a0, $s1, -0x6D40
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 17), 4294939328));
        // 0x2aaaa0: 0x8d229338  lw          $v0, -0x6CC8($t1)
        { constexpr uint32_t ps2_gen_pc = 0x2aaaa0u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 9), 4294939448))); }
        // 0x2aaaa4: 0x8c420044  lw          $v0, 0x44($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaaa4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 68))); }
        // 0x2aaaa8: 0x431018  mult        $v0, $v0, $v1
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 3); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 2, (int32_t)result); }
        // 0x2aaaac: 0x10000018  b           . + 4 + (0x18 << 2)
        {
            const bool branch_taken_0x2aaaac = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x2aaab0: 0x441021  addu        $v0, $v0, $a0 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 4)));
            if (branch_taken_0x2aaaac) {
                goto label_2aab10;
            }
        }
    label_2aaab4:
        // 0x2aaab4: 0x8d050044  lw          $a1, 0x44($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaab4u; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 68))); }
        // 0x2aaab8: 0x2407003c  addiu       $a3, $zero, 0x3C
        SET_GPR_S32(ctx, 7, (int32_t)ADD32(GPR_U32(ctx, 0), 60));
        // 0x2aaabc: 0x9503005c  lhu         $v1, 0x5C($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaabcu; SET_GPR_ZE32(ctx, 3, (uint16_t)READ16(ADD32(GPR_U32(ctx, 8), 92))); }
        // 0x2aaac0: 0x24020800  addiu       $v0, $zero, 0x800
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2048));
        // 0x2aaac4: 0xa72818  mult        $a1, $a1, $a3
        { int64_t result = (int64_t)GPR_S32(ctx, 5) * (int64_t)GPR_S32(ctx, 7); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 5, (int32_t)result); }
        // 0x2aaac8: 0x9504005a  lhu         $a0, 0x5A($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaac8u; SET_GPR_ZE32(ctx, 4, (uint16_t)READ16(ADD32(GPR_U32(ctx, 8), 90))); }
        // 0x2aaacc: 0x31c00  sll         $v1, $v1, 16
        SET_GPR_S32(ctx, 3, (int32_t)SLL32(GPR_U32(ctx, 3), 16));
        // 0x2aaad0: 0x262692c0  addiu       $a2, $s1, -0x6D40
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 17), 4294939328));
        // 0x2aaad4: 0x42400  sll         $a0, $a0, 16
        SET_GPR_S32(ctx, 4, (int32_t)SLL32(GPR_U32(ctx, 4), 16));
        // 0x2aaad8: 0x31c43  sra         $v1, $v1, 17
        SET_GPR_S32(ctx, 3, SRA32(GPR_S32(ctx, 3), 17));
        // 0x2aaadc: 0x42443  sra         $a0, $a0, 17
        SET_GPR_S32(ctx, 4, SRA32(GPR_S32(ctx, 4), 17));
        // 0x2aaae0: 0x431823  subu        $v1, $v0, $v1
        SET_GPR_S32(ctx, 3, (int32_t)SUB32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
        // 0x2aaae4: 0x441023  subu        $v0, $v0, $a0
        SET_GPR_S32(ctx, 2, (int32_t)SUB32(GPR_U32(ctx, 2), GPR_U32(ctx, 4)));
        // 0x2aaae8: 0xa62821  addu        $a1, $a1, $a2
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 5), GPR_U32(ctx, 6)));
        // 0x2aaaec: 0x3193c  dsll32      $v1, $v1, 4
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) << (32 + 4));
        // 0x2aaaf0: 0x8ca40000  lw          $a0, 0x0($a1)
        { constexpr uint32_t ps2_gen_pc = 0x2aaaf0u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 0))); }
        // 0x2aaaf4: 0x21138  dsll        $v0, $v0, 4
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) << 4);
        // 0x2aaaf8: 0x431025  or          $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | GPR_U64(ctx, 3));
        // 0x2aaafc: 0xfc820030  sd          $v0, 0x30($a0)
        { constexpr uint32_t ps2_gen_pc = 0x2aaafcu; WRITE64(ADD32(GPR_U32(ctx, 4), 48), GPR_U64(ctx, 2)); }
        // 0x2aab00: 0x8d229338  lw          $v0, -0x6CC8($t1)
        { constexpr uint32_t ps2_gen_pc = 0x2aab00u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 9), 4294939448))); }
        // 0x2aab04: 0x8c420044  lw          $v0, 0x44($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aab04u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 68))); }
        // 0x2aab08: 0x471818  mult        $v1, $v0, $a3
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 7); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 3, (int32_t)result); }
        // 0x2aab0c: 0x661021  addu        $v0, $v1, $a2
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 3), GPR_U32(ctx, 6)));
    label_2aab10:
        // 0x2aab10: 0x8c430000  lw          $v1, 0x0($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aab10u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 0))); }
        // 0x2aab14: 0xdc620030  ld          $v0, 0x30($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aab14u; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 3), 48))); }
        // 0x2aab18: 0xfc6200c0  sd          $v0, 0xC0($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aab18u; WRITE64(ADD32(GPR_U32(ctx, 3), 192), GPR_U64(ctx, 2)); }
        // 0x2aab1c: 0x3c0a002e  lui         $t2, 0x2E
        SET_GPR_S32(ctx, 10, (int32_t)((uint32_t)46 << 16));
        // 0x2aab20: 0x8d489338  lw          $t0, -0x6CC8($t2)
        SET_GPR_S32(ctx, 8, (int32_t)FAST_READ32(0x2D9338u));
        // 0x2aab24: 0x8d02006c  lw          $v0, 0x6C($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aab24u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 108))); }
        // 0x2aab28: 0x1440003e  bnez        $v0, . + 4 + (0x3E << 2)
        {
            const bool branch_taken_0x2aab28 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x2aab2c: 0x2402003c  addiu       $v0, $zero, 0x3C (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 60));
            if (branch_taken_0x2aab28) {
                goto label_2aac24;
            }
        }
        // 0x2aab30: 0x8d040044  lw          $a0, 0x44($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aab30u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 68))); }
        // 0x2aab34: 0x3c0c002e  lui         $t4, 0x2E
        SET_GPR_S32(ctx, 12, (int32_t)((uint32_t)46 << 16));
        // 0x2aab38: 0x8507005c  lh          $a3, 0x5C($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aab38u; SET_GPR_S32(ctx, 7, (int16_t)READ16(ADD32(GPR_U32(ctx, 8), 92))); }
        // 0x2aab3c: 0x822018  mult        $a0, $a0, $v0
        { int64_t result = (int64_t)GPR_S32(ctx, 4) * (int64_t)GPR_S32(ctx, 2); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 4, (int32_t)result); }
        // 0x2aab40: 0x85060052  lh          $a2, 0x52($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aab40u; SET_GPR_S32(ctx, 6, (int16_t)READ16(ADD32(GPR_U32(ctx, 8), 82))); }
        // 0x2aab44: 0x258292c0  addiu       $v0, $t4, -0x6D40
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 12), 4294939328));
        // 0x2aab48: 0x442821  addu        $a1, $v0, $a0
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 4)));
        // 0x2aab4c: 0xa0182d  daddu       $v1, $a1, $zero
        SET_GPR_U64(ctx, 3, (uint64_t)GPR_U64(ctx, 5) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2aab50: 0x60102d  daddu       $v0, $v1, $zero
        SET_GPR_U64(ctx, 2, (uint64_t)GPR_U64(ctx, 3) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2aab54: 0x8c690030  lw          $t1, 0x30($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aab54u; SET_GPR_S32(ctx, 9, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 48))); }
        // 0x2aab58: 0x8c4b0034  lw          $t3, 0x34($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aab58u; SET_GPR_S32(ctx, 11, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 52))); }
        // 0x2aab5c: 0x14e60003  bne         $a3, $a2, . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x2aab5c = (GPR_U64(ctx, 7) != GPR_U64(ctx, 6));
            ctx->pc = 0x2AAB60u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x2AAB5Cu;
            // 0x2aab60: 0x8ca50038  lw          $a1, 0x38($a1) (Delay Slot)
            SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 56)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x2aab5c) {
                goto label_2aab6c;
            }
        }
        // 0x2aab64: 0x10000006  b           . + 4 + (0x6 << 2)
        {
            const bool branch_taken_0x2aab64 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x2aab68: 0x202d  daddu       $a0, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x2aab64) {
                goto label_2aab80;
            }
        }
    label_2aab6c:
        // 0x2aab6c: 0x8d020064  lw          $v0, 0x64($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aab6cu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 100))); }
        // 0x2aab70: 0x10400003  beqz        $v0, . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x2aab70 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x2aab74: 0x24040003  addiu       $a0, $zero, 0x3 (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 3));
            if (branch_taken_0x2aab70) {
                goto label_2aab80;
            }
        }
        // 0x2aab78: 0x52a00001  beql        $s5, $zero, . + 4 + (0x1 << 2)
        {
            const bool branch_taken_0x2aab78 = (GPR_U64(ctx, 21) == GPR_U64(ctx, 0));
            if (branch_taken_0x2aab78) {
                // 0x2aab7c: 0x2404000c  addiu       $a0, $zero, 0xC (Delay Slot)
                SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 12));
                goto label_2aab80;
            }
        }
    label_2aab80:
        // 0x2aab80: 0xad240034  sw          $a0, 0x34($t1)
        { constexpr uint32_t ps2_gen_pc = 0x2aab80u; WRITE32(ADD32(GPR_U32(ctx, 9), 52), GPR_U32(ctx, 4)); }
        // 0x2aab84: 0x24030001  addiu       $v1, $zero, 0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x2aab88: 0x3183c  dsll32      $v1, $v1, 0
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) << (32 + 0));
        // 0x2aab8c: 0x34630261  ori         $v1, $v1, 0x261
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)609);
        // 0x2aab90: 0x8d429338  lw          $v0, -0x6CC8($t2)
        { constexpr uint32_t ps2_gen_pc = 0x2aab90u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 10), 4294939448))); }
        // 0x2aab94: 0x84420052  lh          $v0, 0x52($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aab94u; SET_GPR_S32(ctx, 2, (int16_t)READ16(ADD32(GPR_U32(ctx, 2), 82))); }
        // 0x2aab98: 0x21100  sll         $v0, $v0, 4
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 4));
        // 0x2aab9c: 0x821021  addu        $v0, $a0, $v0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 2)));
        // 0x2aaba0: 0xad220054  sw          $v0, 0x54($t1)
        { constexpr uint32_t ps2_gen_pc = 0x2aaba0u; WRITE32(ADD32(GPR_U32(ctx, 9), 84), GPR_U32(ctx, 2)); }
        // 0x2aaba4: 0xad640034  sw          $a0, 0x34($t3)
        { constexpr uint32_t ps2_gen_pc = 0x2aaba4u; WRITE32(ADD32(GPR_U32(ctx, 11), 52), GPR_U32(ctx, 4)); }
        // 0x2aaba8: 0x8d429338  lw          $v0, -0x6CC8($t2)
        { constexpr uint32_t ps2_gen_pc = 0x2aaba8u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 10), 4294939448))); }
        // 0x2aabac: 0x84420052  lh          $v0, 0x52($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aabacu; SET_GPR_S32(ctx, 2, (int16_t)READ16(ADD32(GPR_U32(ctx, 2), 82))); }
        // 0x2aabb0: 0xfca30060  sd          $v1, 0x60($a1)
        { constexpr uint32_t ps2_gen_pc = 0x2aabb0u; WRITE64(ADD32(GPR_U32(ctx, 5), 96), GPR_U64(ctx, 3)); }
        // 0x2aabb4: 0x21100  sll         $v0, $v0, 4
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 4));
        // 0x2aabb8: 0x821021  addu        $v0, $a0, $v0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 2)));
        // 0x2aabbc: 0x1260000d  beqz        $s3, . + 4 + (0xD << 2)
        {
            const bool branch_taken_0x2aabbc = (GPR_U64(ctx, 19) == GPR_U64(ctx, 0));
            ctx->pc = 0x2AABC0u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x2AABBCu;
            // 0x2aabc0: 0xad620054  sw          $v0, 0x54($t3) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 11), 84), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x2aabbc) {
                goto label_2aabf4;
            }
        }
        // 0x2aabc4: 0x8d429338  lw          $v0, -0x6CC8($t2)
        { constexpr uint32_t ps2_gen_pc = 0x2aabc4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 10), 4294939448))); }
        // 0x2aabc8: 0x2404003c  addiu       $a0, $zero, 0x3C
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 60));
        // 0x2aabcc: 0x258392c0  addiu       $v1, $t4, -0x6D40
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 12), 4294939328));
        // 0x2aabd0: 0x8c420044  lw          $v0, 0x44($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aabd0u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 68))); }
        // 0x2aabd4: 0x441018  mult        $v0, $v0, $a0
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 4); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 2, (int32_t)result); }
        // 0x2aabd8: 0x622821  addu        $a1, $v1, $v0
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 3), GPR_U32(ctx, 2)));
        // 0x2aabdc: 0xa0182d  daddu       $v1, $a1, $zero
        SET_GPR_U64(ctx, 3, (uint64_t)GPR_U64(ctx, 5) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2aabe0: 0x8c640004  lw          $a0, 0x4($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aabe0u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 4))); }
        // 0x2aabe4: 0xc0aab5c  jal         func_2AAD70
        ctx->pc = 0x2AABE4u;
        SET_GPR_U32(ctx, 31, 0x2AABECu);
        ctx->pc = 0x2AABE8u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2AABE4u;
        // 0x2aabe8: 0x8ca50008  lw          $a1, 0x8($a1) (Delay Slot)
        SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 8)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2AAD70u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AAD70u, 0x2AABE4u, 0x2AABECu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AABECu;
    label_2aabec:
        // 0x2aabec: 0x10000023  b           . + 4 + (0x23 << 2)
        {
            const bool branch_taken_0x2aabec = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            if (branch_taken_0x2aabec) {
                goto label_2aac7c;
            }
        }
    label_2aabf4:
        // 0x2aabf4: 0x8d429338  lw          $v0, -0x6CC8($t2)
        { constexpr uint32_t ps2_gen_pc = 0x2aabf4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 10), 4294939448))); }
        // 0x2aabf8: 0x2404003c  addiu       $a0, $zero, 0x3C
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 60));
        // 0x2aabfc: 0x258392c0  addiu       $v1, $t4, -0x6D40
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 12), 4294939328));
        // 0x2aac00: 0x8c420044  lw          $v0, 0x44($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aac00u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 68))); }
        // 0x2aac04: 0x441018  mult        $v0, $v0, $a0
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 4); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 2, (int32_t)result); }
        // 0x2aac08: 0x622821  addu        $a1, $v1, $v0
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 3), GPR_U32(ctx, 2)));
        // 0x2aac0c: 0xa0182d  daddu       $v1, $a1, $zero
        SET_GPR_U64(ctx, 3, (uint64_t)GPR_U64(ctx, 5) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2aac10: 0x8c640014  lw          $a0, 0x14($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aac10u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 20))); }
        // 0x2aac14: 0xc0aab5c  jal         func_2AAD70
        ctx->pc = 0x2AAC14u;
        SET_GPR_U32(ctx, 31, 0x2AAC1Cu);
        ctx->pc = 0x2AAC18u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2AAC14u;
        // 0x2aac18: 0x8ca50018  lw          $a1, 0x18($a1) (Delay Slot)
        SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 24)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2AAD70u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AAD70u, 0x2AAC14u, 0x2AAC1Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AAC1Cu;
    label_2aac1c:
        // 0x2aac1c: 0x10000017  b           . + 4 + (0x17 << 2)
        {
            const bool branch_taken_0x2aac1c = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            if (branch_taken_0x2aac1c) {
                goto label_2aac7c;
            }
        }
    label_2aac24:
        // 0x2aac24: 0x1260000c  beqz        $s3, . + 4 + (0xC << 2)
        {
            const bool branch_taken_0x2aac24 = (GPR_U64(ctx, 19) == GPR_U64(ctx, 0));
            // 0x2aac28: 0x2404003c  addiu       $a0, $zero, 0x3C (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 60));
            if (branch_taken_0x2aac24) {
                goto label_2aac58;
            }
        }
        // 0x2aac2c: 0x8d030044  lw          $v1, 0x44($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aac2cu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 68))); }
        // 0x2aac30: 0x3c02002e  lui         $v0, 0x2E
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)46 << 16));
        // 0x2aac34: 0x641818  mult        $v1, $v1, $a0
        { int64_t result = (int64_t)GPR_S32(ctx, 3) * (int64_t)GPR_S32(ctx, 4); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 3, (int32_t)result); }
        // 0x2aac38: 0x244292c0  addiu       $v0, $v0, -0x6D40
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294939328));
        // 0x2aac3c: 0x432821  addu        $a1, $v0, $v1
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
        // 0x2aac40: 0xa0102d  daddu       $v0, $a1, $zero
        SET_GPR_U64(ctx, 2, (uint64_t)GPR_U64(ctx, 5) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2aac44: 0x8c44000c  lw          $a0, 0xC($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aac44u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 12))); }
        // 0x2aac48: 0xc0aab5c  jal         func_2AAD70
        ctx->pc = 0x2AAC48u;
        SET_GPR_U32(ctx, 31, 0x2AAC50u);
        ctx->pc = 0x2AAC4Cu;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2AAC48u;
        // 0x2aac4c: 0x8ca50010  lw          $a1, 0x10($a1) (Delay Slot)
        SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 16)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2AAD70u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AAD70u, 0x2AAC48u, 0x2AAC50u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AAC50u;
    label_2aac50:
        // 0x2aac50: 0x1000000a  b           . + 4 + (0xA << 2)
        {
            const bool branch_taken_0x2aac50 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            if (branch_taken_0x2aac50) {
                goto label_2aac7c;
            }
        }
    label_2aac58:
        // 0x2aac58: 0x8d030044  lw          $v1, 0x44($t0)
        { constexpr uint32_t ps2_gen_pc = 0x2aac58u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 8), 68))); }
        // 0x2aac5c: 0x3c02002e  lui         $v0, 0x2E
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)46 << 16));
        // 0x2aac60: 0x641818  mult        $v1, $v1, $a0
        { int64_t result = (int64_t)GPR_S32(ctx, 3) * (int64_t)GPR_S32(ctx, 4); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 3, (int32_t)result); }
        // 0x2aac64: 0x244292c0  addiu       $v0, $v0, -0x6D40
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294939328));
        // 0x2aac68: 0x432821  addu        $a1, $v0, $v1
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
        // 0x2aac6c: 0xa0102d  daddu       $v0, $a1, $zero
        SET_GPR_U64(ctx, 2, (uint64_t)GPR_U64(ctx, 5) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2aac70: 0x8c44001c  lw          $a0, 0x1C($v0)
        { constexpr uint32_t ps2_gen_pc = 0x2aac70u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 28))); }
        // 0x2aac74: 0xc0aab5c  jal         func_2AAD70
        ctx->pc = 0x2AAC74u;
        SET_GPR_U32(ctx, 31, 0x2AAC7Cu);
        ctx->pc = 0x2AAC78u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2AAC74u;
        // 0x2aac78: 0x8ca50020  lw          $a1, 0x20($a1) (Delay Slot)
        SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 32)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2AAD70u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AAD70u, 0x2AAC74u, 0x2AAC7Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AAC7Cu;
    label_2aac7c:
        // 0x2aac7c: 0xc0aab3e  jal         func_2AACF8
        ctx->pc = 0x2AAC7Cu;
        SET_GPR_U32(ctx, 31, 0x2AAC84u);
        ctx->pc = 0x2AACF8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AACF8u, 0x2AAC7Cu, 0x2AAC84u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2AAC84u;
    label_2aac84:
        // 0x2aac84: 0x7bb00060  lq          $s0, 0x60($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aac84u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 96))); }
        // 0x2aac88: 0x7bb10050  lq          $s1, 0x50($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aac88u; SET_GPR_VEC(ctx, 17, READ128(ADD32(GPR_U32(ctx, 29), 80))); }
        // 0x2aac8c: 0x7bb20040  lq          $s2, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aac8cu; SET_GPR_VEC(ctx, 18, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x2aac90: 0x7bb30030  lq          $s3, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aac90u; SET_GPR_VEC(ctx, 19, READ128(ADD32(GPR_U32(ctx, 29), 48))); }
        // 0x2aac94: 0x7bb40020  lq          $s4, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aac94u; SET_GPR_VEC(ctx, 20, READ128(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x2aac98: 0x7bb50010  lq          $s5, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aac98u; SET_GPR_VEC(ctx, 21, READ128(ADD32(GPR_U32(ctx, 29), 16))); }
        // 0x2aac9c: 0xdfbf0000  ld          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2aac9cu; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x2aaca0: 0x3e00008  jr          $ra
        ctx->pc = 0x2AACA0u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x2aaca4: 0x27bd0070  addiu       $sp, $sp, 0x70 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 112));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x2AACA0u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x2AACA8u;
        // 0x2aaca8: 0xac640078  sw          $a0, 0x78($v1)
        { constexpr uint32_t ps2_gen_pc = 0x2aaca8u; WRITE32(ADD32(GPR_U32(ctx, 3), 120), GPR_U32(ctx, 4)); }
        // 0x2aacac: 0x0  nop
        // NOP
        ctx->pc = 0x2aacb0u;
    }

    // 0x2A8C78: the movie player's display set-up: one DISPFB2 store through a register address (checked like the
    // recompiler's run-time MMIO form, the display service when it is a display register).
    // The recompiler's output (src/runner/sub_002A8C78_0x2a8c78.cpp) with that access as a direct call; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2MovieDisplayInit(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x2a8cf4u: goto label_2a8cf4;
            case 0x2a8cfcu: goto label_2a8cfc;
            case 0x2a8d04u: goto label_2a8d04;
            case 0x2a8d10u: goto label_2a8d10;
            case 0x2a8d18u: goto label_2a8d18;
            case 0x2a8d24u: goto label_2a8d24;
            default: break;
        }

        ctx->pc = 0x2a8c78u;

        // 0x2a8c78: 0x3c020034  lui         $v0, 0x34
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)52 << 16));
        // 0x2a8c7c: 0x3c030034  lui         $v1, 0x34
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)52 << 16));
        // 0x2a8c80: 0x8c48e718  lw          $t0, -0x18E8($v0)
        SET_GPR_S32(ctx, 8, (int32_t)FAST_READ32(0x33E718u));
        // 0x2a8c84: 0x27bdffb0  addiu       $sp, $sp, -0x50
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967216));
        // 0x2a8c88: 0x8467e722  lh          $a3, -0x18DE($v1)
        SET_GPR_S32(ctx, 7, (int16_t)FAST_READ16(0x33E722u));
        // 0x2a8c8c: 0x3c020034  lui         $v0, 0x34
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)52 << 16));
        // 0x2a8c90: 0x8c4de70c  lw          $t5, -0x18F4($v0)
        SET_GPR_S32(ctx, 13, (int32_t)FAST_READ32(0x33E70Cu));
        // 0x2a8c94: 0x3c030034  lui         $v1, 0x34
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)52 << 16));
        // 0x2a8c98: 0x7fb00040  sq          $s0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2a8c98u; WRITE128(ADD32(GPR_U32(ctx, 29), 64), GPR_VEC(ctx, 16)); }
        // 0x2a8c9c: 0x3c020034  lui         $v0, 0x34
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)52 << 16));
        // 0x2a8ca0: 0x7fb10030  sq          $s1, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2a8ca0u; WRITE128(ADD32(GPR_U32(ctx, 29), 48), GPR_VEC(ctx, 17)); }
        // 0x2a8ca4: 0x3c100034  lui         $s0, 0x34
        SET_GPR_S32(ctx, 16, (int32_t)((uint32_t)52 << 16));
        // 0x2a8ca8: 0x8c6ce708  lw          $t4, -0x18F8($v1)
        SET_GPR_S32(ctx, 12, (int32_t)FAST_READ32(0x33E708u));
        // 0x2a8cac: 0x3c110034  lui         $s1, 0x34
        SET_GPR_S32(ctx, 17, (int32_t)((uint32_t)52 << 16));
        // 0x2a8cb0: 0x8626e720  lh          $a2, -0x18E0($s1)
        SET_GPR_S32(ctx, 6, (int16_t)FAST_READ16(0x33E720u));
        // 0x2a8cb4: 0x39080003  xori        $t0, $t0, 0x3
        SET_GPR_U64(ctx, 8, GPR_U64(ctx, 8) ^ (uint64_t)(uint16_t)3);
        // 0x2a8cb8: 0x8e03e704  lw          $v1, -0x18FC($s0)
        SET_GPR_S32(ctx, 3, (int32_t)FAST_READ32(0x33E704u));
        // 0x2a8cbc: 0x24040002  addiu       $a0, $zero, 0x2
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
        // 0x2a8cc0: 0x8c45e724  lw          $a1, -0x18DC($v0)
        SET_GPR_S32(ctx, 5, (int32_t)FAST_READ32(0x33E724u));
        // 0x2a8cc4: 0x8200a  movz        $a0, $zero, $t0
        if (GPR_U64(ctx, 8) == 0) SET_GPR_VEC(ctx, 4, GPR_VEC(ctx, 0));
        // 0x2a8cc8: 0x2402003a  addiu       $v0, $zero, 0x3A
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 58));
        // 0x2a8ccc: 0xffbf0020  sd          $ra, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2a8cccu; WRITE64(ADD32(GPR_U32(ctx, 29), 32), GPR_U64(ctx, 31)); }
        // 0x2a8cd0: 0xc0482d  daddu       $t1, $a2, $zero
        SET_GPR_U64(ctx, 9, (uint64_t)GPR_U64(ctx, 6) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2a8cd4: 0xafa30008  sw          $v1, 0x8($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2a8cd4u; WRITE32(ADD32(GPR_U32(ctx, 29), 8), GPR_U32(ctx, 3)); }
        // 0x2a8cd8: 0xe0502d  daddu       $t2, $a3, $zero
        SET_GPR_U64(ctx, 10, (uint64_t)GPR_U64(ctx, 7) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2a8cdc: 0xafa20000  sw          $v0, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2a8cdcu; WRITE32(ADD32(GPR_U32(ctx, 29), 0), GPR_U32(ctx, 2)); }
        // 0x2a8ce0: 0x402d  daddu       $t0, $zero, $zero
        SET_GPR_U64(ctx, 8, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2a8ce4: 0x582d  daddu       $t3, $zero, $zero
        SET_GPR_U64(ctx, 11, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2a8ce8: 0xafac0010  sw          $t4, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2a8ce8u; WRITE32(ADD32(GPR_U32(ctx, 29), 16), GPR_U32(ctx, 12)); }
        // 0x2a8cec: 0xc0aa9b0  jal         func_2AA6C0
        ctx->pc = 0x2A8CECu;
        SET_GPR_U32(ctx, 31, 0x2A8CF4u);
        ctx->pc = 0x2A8CF0u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2A8CECu;
        // 0x2a8cf0: 0xafad0018  sw          $t5, 0x18($sp) (Delay Slot)
        WRITE32(ADD32(GPR_U32(ctx, 29), 24), GPR_U32(ctx, 13));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2AA6C0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AA6C0u, 0x2A8CECu, 0x2A8CF4u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2A8CF4u;
    label_2a8cf4:
        // 0x2a8cf4: 0xc0aab32  jal         func_2AACC8
        ctx->pc = 0x2A8CF4u;
        SET_GPR_U32(ctx, 31, 0x2A8CFCu);
        // 0x2a8cf8: 0x202d  daddu       $a0, $zero, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2AACC8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AACC8u, 0x2A8CF4u, 0x2A8CFCu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2A8CFCu;
    label_2a8cfc:
        // 0x2a8cfc: 0xc0aab2c  jal         func_2AACB0
        ctx->pc = 0x2A8CFCu;
        SET_GPR_U32(ctx, 31, 0x2A8D04u);
        // 0x2a8d00: 0x202d  daddu       $a0, $zero, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2AACB0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AACB0u, 0x2A8CFCu, 0x2A8D04u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2A8D04u;
    label_2a8d04:
        // 0x2a8d04: 0x282d  daddu       $a1, $zero, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2a8d08: 0xc0ad6f2  jal         func_2B5BC8
        ctx->pc = 0x2A8D08u;
        SET_GPR_U32(ctx, 31, 0x2A8D10u);
        // 0x2a8d0c: 0x202d  daddu       $a0, $zero, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2B5BC8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B5BC8u, 0x2A8D08u, 0x2A8D10u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2A8D10u;
    label_2a8d10:
        // 0x2a8d10: 0xc0aaa20  jal         func_2AA880
        ctx->pc = 0x2A8D10u;
        SET_GPR_U32(ctx, 31, 0x2A8D18u);
        ctx->pc = 0x2A8D14u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x2A8D10u;
        // 0x2a8d14: 0x8e04e704  lw          $a0, -0x18FC($s0) (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 4294960900)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2AA880u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AA880u, 0x2A8D10u, 0x2A8D18u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2A8D18u;
    label_2a8d18:
        // 0x2a8d18: 0x202d  daddu       $a0, $zero, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x2a8d1c: 0xc0ad6f2  jal         func_2B5BC8
        ctx->pc = 0x2A8D1Cu;
        SET_GPR_U32(ctx, 31, 0x2A8D24u);
        // 0x2a8d20: 0x282d  daddu       $a1, $zero, $zero (Delay Slot)
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2B5BC8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B5BC8u, 0x2A8D1Cu, 0x2A8D24u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x2A8D24u;
    label_2a8d24:
        // 0x2a8d24: 0x8624e720  lh          $a0, -0x18E0($s1)
        { constexpr uint32_t ps2_gen_pc = 0x2a8d24u; SET_GPR_S32(ctx, 4, (int16_t)READ16(ADD32(GPR_U32(ctx, 17), 4294960928))); }
        // 0x2a8d28: 0x2403ffff  addiu       $v1, $zero, -0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 4294967295));
        // 0x2a8d2c: 0x8e06e704  lw          $a2, -0x18FC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x2a8d2cu; SET_GPR_S32(ctx, 6, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 4294960900))); }
        // 0x2a8d30: 0x3c051200  lui         $a1, 0x1200
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)4608 << 16));
        // 0x2a8d34: 0x64182a  slt         $v1, $v1, $a0
        SET_GPR_U64(ctx, 3, ((int64_t)GPR_S64(ctx, 3) < (int64_t)GPR_S64(ctx, 4)) ? 1 : 0);
        // 0x2a8d38: 0x2482003f  addiu       $v0, $a0, 0x3F
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 4), 63));
        // 0x2a8d3c: 0x83100b  movn        $v0, $a0, $v1
        if (GPR_U64(ctx, 3) != 0) SET_GPR_VEC(ctx, 2, GPR_VEC(ctx, 4));
        // 0x2a8d40: 0x34a50090  ori         $a1, $a1, 0x90
        SET_GPR_U64(ctx, 5, GPR_U64(ctx, 5) | (uint64_t)(uint16_t)144);
        // 0x2a8d44: 0x21183  sra         $v0, $v0, 6
        SET_GPR_S32(ctx, 2, SRA32(GPR_S32(ctx, 2), 6));
        // 0x2a8d48: 0x7bb00040  lq          $s0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2a8d48u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x2a8d4c: 0x21240  sll         $v0, $v0, 9
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 9));
        // 0x2a8d50: 0x7bb10030  lq          $s1, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2a8d50u; SET_GPR_VEC(ctx, 17, READ128(ADD32(GPR_U32(ctx, 29), 48))); }
        // 0x2a8d54: 0xc23025  or          $a2, $a2, $v0
        SET_GPR_U64(ctx, 6, GPR_U64(ctx, 6) | GPR_U64(ctx, 2));
        // 0x2a8d58: 0xdfbf0020  ld          $ra, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x2a8d58u; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x2a8d5c: 0xfca60000  sd          $a2, 0x0($a1)
        { constexpr uint32_t ps2_gen_pc = 0x2a8d5cu; { const uint32_t _a = ADD32(GPR_U32(ctx, 5), 0); if (PS2Memory::isGsDisplayRegister(_a)) runtime->memory().gsDisplayStore(_a, GPR_U64(ctx, 6)); else WRITE64(_a, GPR_U64(ctx, 6)); } /* direct: DISPFB2 */ }
        // 0x2a8d60: 0x3e00008  jr          $ra
        ctx->pc = 0x2A8D60u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x2a8d64: 0x27bd0050  addiu       $sp, $sp, 0x50 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 80));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x2A8D60u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x2A8D68u;
    }

    // 0x18A328: vid's GS interrupt set-up (installs 0x18A278): CSR = 6 clears FINISH (and HSINT) before the handler runs.
    // The recompiler's output (src/runner/sub_0018A328_0x18a328.cpp) with that access as a direct call; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2GsHandlerInstall(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x18a344u: goto label_18a344;
            case 0x18a368u: goto label_18a368;
            case 0x18a370u: goto label_18a370;
            case 0x18a37cu: goto label_18a37c;
            default: break;
        }

        ctx->pc = 0x18a328u;

        // 0x18a328: 0x27bdfff0  addiu       $sp, $sp, -0x10
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967280));
        // 0x18a32c: 0x3c050019  lui         $a1, 0x19
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)25 << 16));
        // 0x18a330: 0xffbf0000  sd          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x18a330u; WRITE64(ADD32(GPR_U32(ctx, 29), 0), GPR_U64(ctx, 31)); }
        // 0x18a334: 0x302d  daddu       $a2, $zero, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x18a338: 0x24a5a278  addiu       $a1, $a1, -0x5D88
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 5), 4294943352));
        // 0x18a33c: 0xc0b3d80  jal         func_2CF600
        ctx->pc = 0x18A33Cu;
        SET_GPR_U32(ctx, 31, 0x18A344u);
        // 0x18a340: 0x202d  daddu       $a0, $zero, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2CF600u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2CF600u, 0x18A33Cu, 0x18A344u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x18A344u;
    label_18a344:
        // 0x18a344: 0x3c04002e  lui         $a0, 0x2E
        SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)46 << 16));
        // 0x18a348: 0x3c031200  lui         $v1, 0x1200
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4608 << 16));
        // 0x18a34c: 0xac8280f4  sw          $v0, -0x7F0C($a0)
        do { uint32_t _value = static_cast<uint32_t>(GPR_U32(ctx, 2)); ps2TraceGuestWrite(rdram, 0x2D80F4u, 4u, _value, 0u, "WRITE32", ctx); FAST_WRITE32(0x2D80F4u, _value); } while (0);
        // 0x18a350: 0x34631000  ori         $v1, $v1, 0x1000
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)4096);
        // 0x18a354: 0x24020006  addiu       $v0, $zero, 0x6
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 6));
        // 0x18a358: 0x202d  daddu       $a0, $zero, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x18a35c: 0xfc620000  sd          $v0, 0x0($v1)
        ctx->pc = 0x18a35cu;
        if (GPR_U64(ctx, 2) & 2u) runtime->memory().gsFinishAck(); // direct: CSR (FINISH acknowledge)
        // 0x18a360: 0xc0b40c0  jal         func_2D0300
        ctx->pc = 0x18A360u;
        SET_GPR_U32(ctx, 31, 0x18A368u);
        ctx->pc = 0x2D0300u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2D0300u, 0x18A360u, 0x18A368u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x18A368u;
    label_18a368:
        // 0x18a368: 0xc0ad7c8  jal         func_2B5F20
        ctx->pc = 0x18A368u;
        SET_GPR_U32(ctx, 31, 0x18A370u);
        ctx->pc = 0x2B5F20u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B5F20u, 0x18A368u, 0x18A370u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x18A370u;
    label_18a370:
        // 0x18a370: 0x2404fdff  addiu       $a0, $zero, -0x201
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 4294966783));
        // 0x18a374: 0xc0ad7b8  jal         func_2B5EE0
        ctx->pc = 0x18A374u;
        SET_GPR_U32(ctx, 31, 0x18A37Cu);
        // 0x18a378: 0x442024  and         $a0, $v0, $a0 (Delay Slot)
        SET_GPR_U64(ctx, 4, GPR_U64(ctx, 2) & GPR_U64(ctx, 4));
        ctx->pc = 0x2B5EE0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B5EE0u, 0x18A374u, 0x18A37Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x18A37Cu;
    label_18a37c:
        // 0x18a37c: 0xdfbf0000  ld          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x18a37cu; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x18a380: 0x3e00008  jr          $ra
        ctx->pc = 0x18A380u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x18a384: 0x27bd0010  addiu       $sp, $sp, 0x10 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 16));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x18A380u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x18A388u;
    }

    // 0x2AAE08: the movie DMA helper that sets a channel's CHCR mode bits (its table 0x33E9D8) and D_SQWC: D_SQWC is not
    // stored (the direct scratchpad calls take the interleave as arguments).
    // The recompiler's output (src/runner/sub_002AAE08_0x2aae08.cpp) with that access as a direct call; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2DmaSetMode(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        ctx->pc = 0x2aae08u;

        // 0x2aae08: 0x5282b  sltu        $a1, $zero, $a1
        SET_GPR_U64(ctx, 5, ((uint64_t)GPR_U64(ctx, 0) < (uint64_t)GPR_U64(ctx, 5)) ? 1 : 0);
        // 0x2aae0c: 0xa5400  sll         $t2, $t2, 16
        SET_GPR_S32(ctx, 10, (int32_t)SLL32(GPR_U32(ctx, 10), 16));
        // 0x2aae10: 0x34a20040  ori         $v0, $a1, 0x40
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 5) | (uint64_t)(uint16_t)64);
        // 0x2aae14: 0x3c0b1000  lui         $t3, 0x1000
        SET_GPR_S32(ctx, 11, (int32_t)((uint32_t)4096 << 16));
        // 0x2aae18: 0xa6100a  movz        $v0, $a1, $a2
        if (GPR_U64(ctx, 6) == 0) SET_GPR_VEC(ctx, 2, GPR_VEC(ctx, 5));
        // 0x2aae1c: 0x12a4825  or          $t1, $t1, $t2
        SET_GPR_U64(ctx, 9, GPR_U64(ctx, 9) | GPR_U64(ctx, 10));
        // 0x2aae20: 0x34430080  ori         $v1, $v0, 0x80
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)128);
        // 0x2aae24: 0x3c050034  lui         $a1, 0x34
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)52 << 16));
        // 0x2aae28: 0x47180a  movz        $v1, $v0, $a3
        if (GPR_U64(ctx, 7) == 0) SET_GPR_VEC(ctx, 3, GPR_VEC(ctx, 2));
        // 0x2aae2c: 0x24a5e9d8  addiu       $a1, $a1, -0x1628
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 5), 4294961624));
        // 0x2aae30: 0x42080  sll         $a0, $a0, 2
        SET_GPR_S32(ctx, 4, (int32_t)SLL32(GPR_U32(ctx, 4), 2));
        // 0x2aae34: 0x356be030  ori         $t3, $t3, 0xE030
        SET_GPR_U64(ctx, 11, GPR_U64(ctx, 11) | (uint64_t)(uint16_t)57392);
        // 0x2aae38: 0x34620008  ori         $v0, $v1, 0x8
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)8);
        // 0x2aae3c: 0xad690000  sw          $t1, 0x0($t3)
        { constexpr uint32_t ps2_gen_pc = 0x2aae3cu; (void)0; /* direct: D_SQWC not needed */ }
        // 0x2aae40: 0x852021  addu        $a0, $a0, $a1
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 5)));
        // 0x2aae44: 0x68100a  movz        $v0, $v1, $t0
        if (GPR_U64(ctx, 8) == 0) SET_GPR_VEC(ctx, 2, GPR_VEC(ctx, 3));
        // 0x2aae48: 0x3e00008  jr          $ra
        ctx->pc = 0x2AAE48u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            ctx->pc = 0x2AAE4Cu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x2AAE48u;
            // 0x2aae4c: 0xac820000  sw          $v0, 0x0($a0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 4), 0), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x2AAE48u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x2AAE50u;
    }

    void installDirectHardware2(PS2Runtime &runtime)
    {
        for (const uint32_t address : {0x002AA880u, 0x002AA9CCu, 0x002AA9D4u, 0x002AA9F8u, 0x002AAA00u, 0x002AAA0Cu, 0x002AAA18u, 0x002AABECu, 0x002AAC1Cu, 0x002AAC50u, 0x002AAC7Cu, 0x002AAC84u})
            runtime.replaceFunction(address, gow2MovieDisplaySet);
        for (const uint32_t address : {0x002A8C78u, 0x002A8CF4u, 0x002A8CFCu, 0x002A8D04u, 0x002A8D10u, 0x002A8D18u, 0x002A8D24u})
            runtime.replaceFunction(address, gow2MovieDisplayInit);
        for (const uint32_t address : {0x0018A328u, 0x0018A344u, 0x0018A368u, 0x0018A370u, 0x0018A37Cu})
            runtime.replaceFunction(address, gow2GsHandlerInstall);
        for (const uint32_t address : {0x002AAE08u})
            runtime.replaceFunction(address, gow2DmaSetMode);
    }
#endif

#ifdef PS2X_DIRECT_HW
    // 0x14D0D8: the renderer's DMA set-up at boot (sceDmaReset, sceDmaGetChan 1 / 2 / 8 / 9 into 0x363FE0-0x363FEC):
    // VIF1 CHCR |= TTE (tag transfer: VIF1 chains send their tags' upper 64 bits) through the channel address it got
    // back, as the native service's channel set-up (dmaDirectChannelConfig / dmaDirectSetChannelConfig), not a CHCR.
    // The recompiler's output (src/runner/sub_0014D0D8_0x14d0d8.cpp) with those accesses as direct calls; registered for
    // its entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2Vif1TagTransferSetup(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x14d0f0u: goto label_14d0f0;
            case 0x14d0f8u: goto label_14d0f8;
            case 0x14d104u: goto label_14d104;
            case 0x14d114u: goto label_14d114;
            case 0x14d124u: goto label_14d124;
            default: break;
        }

        ctx->pc = 0x14d0d8u;

        // 0x14d0d8: 0x27bdffe0  addiu       $sp, $sp, -0x20
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967264));
        // 0x14d0dc: 0x24040001  addiu       $a0, $zero, 0x1
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x14d0e0: 0x7fb00010  sq          $s0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x14d0e0u; WRITE128(ADD32(GPR_U32(ctx, 29), 16), GPR_VEC(ctx, 16)); }
        // 0x14d0e4: 0xffbf0000  sd          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x14d0e4u; WRITE64(ADD32(GPR_U32(ctx, 29), 0), GPR_U64(ctx, 31)); }
        // 0x14d0e8: 0xc0ad810  jal         func_2B6040
        ctx->pc = 0x14D0E8u;
        SET_GPR_U32(ctx, 31, 0x14D0F0u);
        // 0x14d0ec: 0x3c100036  lui         $s0, 0x36 (Delay Slot)
        SET_GPR_S32(ctx, 16, (int32_t)((uint32_t)54 << 16));
        ctx->pc = 0x2B6040u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B6040u, 0x14D0E8u, 0x14D0F0u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x14D0F0u;
    label_14d0f0:
        // 0x14d0f0: 0xc0ad806  jal         func_2B6018
        ctx->pc = 0x14D0F0u;
        SET_GPR_U32(ctx, 31, 0x14D0F8u);
        // 0x14d0f4: 0x24040001  addiu       $a0, $zero, 0x1 (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        ctx->pc = 0x2B6018u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B6018u, 0x14D0F0u, 0x14D0F8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x14D0F8u;
    label_14d0f8:
        // 0x14d0f8: 0xae023fe0  sw          $v0, 0x3FE0($s0)
        { constexpr uint32_t ps2_gen_pc = 0x14d0f8u; WRITE32(ADD32(GPR_U32(ctx, 16), 16352), GPR_U32(ctx, 2)); }
        // 0x14d0fc: 0xc0ad806  jal         func_2B6018
        ctx->pc = 0x14D0FCu;
        SET_GPR_U32(ctx, 31, 0x14D104u);
        // 0x14d100: 0x24040002  addiu       $a0, $zero, 0x2 (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
        ctx->pc = 0x2B6018u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B6018u, 0x14D0FCu, 0x14D104u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x14D104u;
    label_14d104:
        // 0x14d104: 0x3c030036  lui         $v1, 0x36
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)54 << 16));
        // 0x14d108: 0x24040008  addiu       $a0, $zero, 0x8
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 8));
        // 0x14d10c: 0xc0ad806  jal         func_2B6018
        ctx->pc = 0x14D10Cu;
        SET_GPR_U32(ctx, 31, 0x14D114u);
        ctx->pc = 0x14D110u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x14D10Cu;
        // 0x14d110: 0xac623fe4  sw          $v0, 0x3FE4($v1) (Delay Slot)
        WRITE32(ADD32(GPR_U32(ctx, 3), 16356), GPR_U32(ctx, 2));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2B6018u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B6018u, 0x14D10Cu, 0x14D114u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x14D114u;
    label_14d114:
        // 0x14d114: 0x3c030036  lui         $v1, 0x36
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)54 << 16));
        // 0x14d118: 0x24040009  addiu       $a0, $zero, 0x9
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 9));
        // 0x14d11c: 0xc0ad806  jal         func_2B6018
        ctx->pc = 0x14D11Cu;
        SET_GPR_U32(ctx, 31, 0x14D124u);
        ctx->pc = 0x14D120u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x14D11Cu;
        // 0x14d120: 0xac623fe8  sw          $v0, 0x3FE8($v1) (Delay Slot)
        WRITE32(ADD32(GPR_U32(ctx, 3), 16360), GPR_U32(ctx, 2));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2B6018u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B6018u, 0x14D11Cu, 0x14D124u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x14D124u;
    label_14d124:
        // 0x14d124: 0x8e043fe0  lw          $a0, 0x3FE0($s0)
        { constexpr uint32_t ps2_gen_pc = 0x14d124u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 16352))); }
        // 0x14d128: 0x3c030036  lui         $v1, 0x36
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)54 << 16));
        // 0x14d12c: 0xac623fec  sw          $v0, 0x3FEC($v1)
        do { uint32_t _value = static_cast<uint32_t>(GPR_U32(ctx, 2)); ps2TraceGuestWrite(rdram, 0x363FECu, 4u, _value, 0u, "WRITE32", ctx); FAST_WRITE32(0x363FECu, _value); } while (0);
        // 0x14d130: 0x8c820000  lw          $v0, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x14d130u; { const uint32_t _a = ADD32(GPR_U32(ctx, 4), 0); SET_GPR_S32(ctx, 2, (int32_t)(PS2Memory::isDirectConfigChannel(_a) ? runtime->memory().dmaDirectChannelConfig(_a) : READ32(_a))); } /* direct: CHCR set-up read */ }
        // 0x14d134: 0x7bb00010  lq          $s0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x14d134u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 16))); }
        // 0x14d138: 0x34420040  ori         $v0, $v0, 0x40
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)64);
        // 0x14d13c: 0xdfbf0000  ld          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x14d13cu; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x14d140: 0xac820000  sw          $v0, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x14d140u; { const uint32_t _a = ADD32(GPR_U32(ctx, 4), 0); if (PS2Memory::isDirectConfigChannel(_a)) runtime->memory().dmaDirectSetChannelConfig(_a, GPR_U32(ctx, 2)); else WRITE32(_a, GPR_U32(ctx, 2)); } /* direct: CHCR set-up store */ }
        // 0x14d144: 0x3e00008  jr          $ra
        ctx->pc = 0x14D144u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x14d148: 0x27bd0020  addiu       $sp, $sp, 0x20 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 32));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x14D144u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x14D14Cu;
        // 0x14d14c: 0x0  nop
        // NOP
        ctx->pc = 0x14d150u;
    }

    // 0x18AE28: the VIF0 chain at boot (tags at 0x2E8B00): VIF0 QWC = 0, TADR, D_CTRL = DMAE, D_STAT clear, CHCR = 0x145
    // (from memory, chain, TTE, STR), then a bc0f wait that the recompiled code never repeats. As the native service's
    // calls: set-up 0x45 (TTE) and the chain; the registers the code leaves behind are set as it leaves them.
    void gow2Vif0BootChain(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        (void)rdram;
        if (ctx->pc != 0x18AE74u)
        {
            runtime->memory().dmaDirectSetChannelConfig(0x10008000u, 0x145u);
            runtime->memory().dmaDirectChain(0x10008000u, 0x002E8B00u);
            SET_GPR_S32(ctx, 2, 0x145);
            SET_GPR_S32(ctx, 3, (int32_t)0x10008000u);
            SET_GPR_S32(ctx, 4, (int32_t)0x1000E020u);
            SET_GPR_S32(ctx, 5, 1);
        }
        ctx->pc = GPR_U32(ctx, 31);
    }

    void installDirectHardware3(PS2Runtime &runtime)
    {
        // GOW_DIRECT_DMACFG=0: the boot DMA set-up (VIF1 TTE, VIF0 chain) on the register path (oracle)
        if (const char *v = std::getenv("GOW_DIRECT_DMACFG"); v && v[0] == '0')
        {
            std::fprintf(stderr, "[gow2-hw] GOW_DIRECT_DMACFG=0: boot VIF1 / VIF0 DMA set-up on the register path\n");
            return;
        }
        for (const uint32_t address : {0x0014D0D8u, 0x0014D0F0u, 0x0014D0F8u, 0x0014D104u, 0x0014D114u, 0x0014D124u})
            runtime.replaceFunction(address, gow2Vif1TagTransferSetup);
        for (const uint32_t address : {0x0018AE28u, 0x0018AE74u})
            runtime.replaceFunction(address, gow2Vif0BootChain);
    }
#endif

#ifdef PS2X_DIRECT_HW
    // GOW_SPR_CHECK=1: the overrides below also latch MADR / QWC / SADR as the register path did and
    // scratchpadDirectStart compares its arguments with them (PS2Memory::sprCheckReport).
    static const bool g_gow2SprCheck = std::getenv("GOW_SPR_CHECK") != nullptr;

    // 0x101808: the engine's toSPR normal copy through constant-address DMA register stores, as one scratchpadDirectStart.
    // The recompiler's output (src/runner/sub_00101808_0x101808.cpp) with those stores replaced; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2SprEngine101808(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x101898u: goto label_101898;
            case 0x1018b0u: goto label_1018b0;
            case 0x1018f0u: goto label_1018f0;
            default: break;
        }

        ctx->pc = 0x101808u;

        // 0x101808: 0x27bdffd0  addiu       $sp, $sp, -0x30
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967248));
        // 0x10180c: 0x3c09002d  lui         $t1, 0x2D
        SET_GPR_S32(ctx, 9, (int32_t)((uint32_t)45 << 16));
        // 0x101810: 0x7fb00020  sq          $s0, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x101810u; WRITE128(ADD32(GPR_U32(ctx, 29), 32), GPR_VEC(ctx, 16)); }
        // 0x101814: 0x24080001  addiu       $t0, $zero, 0x1
        SET_GPR_S32(ctx, 8, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x101818: 0x8d227e90  lw          $v0, 0x7E90($t1)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x2D7E90u));
        // 0x10181c: 0x80802d  daddu       $s0, $a0, $zero
        SET_GPR_U64(ctx, 16, (uint64_t)GPR_U64(ctx, 4) + (uint64_t)GPR_U64(ctx, 0));
        // 0x101820: 0x10480017  beq         $v0, $t0, . + 4 + (0x17 << 2)
        {
            const bool branch_taken_0x101820 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 8));
            ctx->pc = 0x101824u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x101820u;
            // 0x101824: 0xffbf0010  sd          $ra, 0x10($sp) (Delay Slot)
            WRITE64(ADD32(GPR_U32(ctx, 29), 16), GPR_U64(ctx, 31));
            ctx->in_delay_slot = false;
            if (branch_taken_0x101820) {
                goto label_101880;
            }
        }
        // 0x101828: 0x3c020033  lui         $v0, 0x33
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
        // 0x10182c: 0x3c067000  lui         $a2, 0x7000
        SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)28672 << 16));
        // 0x101830: 0x8c456f30  lw          $a1, 0x6F30($v0)
        SET_GPR_S32(ctx, 5, (int32_t)FAST_READ32(0x336F30u));
        // 0x101834: 0x24070400  addiu       $a3, $zero, 0x400
        SET_GPR_S32(ctx, 7, (int32_t)ADD32(GPR_U32(ctx, 0), 1024));
        // 0x101838: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x10183c: 0x3442e010  ori         $v0, $v0, 0xE010
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)57360);
        // 0x101840: 0x24040200  addiu       $a0, $zero, 0x200
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 512));
        // 0x101844: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x101848: 0xac440000  sw          $a0, 0x0($v0)
        ctx->pc = 0x101848u;
        /* direct: D_STAT clear not needed */
        // 0x10184c: 0x3463d410  ori         $v1, $v1, 0xD410
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)54288);
        // 0x101850: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x101854: 0xac650000  sw          $a1, 0x0($v1)
        ctx->pc = 0x101854u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D410u, GPR_U32(ctx, 5)); /* direct: MADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x101858: 0x3442d480  ori         $v0, $v0, 0xD480
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)54400);
        // 0x10185c: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x101860: 0xac460000  sw          $a2, 0x0($v0)
        ctx->pc = 0x101860u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D480u, GPR_U32(ctx, 6)); /* direct: SADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x101864: 0x3463d420  ori         $v1, $v1, 0xD420
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)54304);
        // 0x101868: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x10186c: 0xac670000  sw          $a3, 0x0($v1)
        ctx->pc = 0x10186cu;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D420u, GPR_U32(ctx, 7)); /* direct: QWC in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x101870: 0x3442d400  ori         $v0, $v0, 0xD400
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)54272);
        // 0x101874: 0x24030100  addiu       $v1, $zero, 0x100
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 256));
        // 0x101878: 0xac430000  sw          $v1, 0x0($v0)
        ctx->pc = 0x101878u;
        (void)runtime->memory().scratchpadDirectStart(false, GPR_U32(ctx, 3), GPR_U32(ctx, 5), GPR_U32(ctx, 6), GPR_U32(ctx, 7)); // direct: toSPR
        // 0x10187c: 0xad287e90  sw          $t0, 0x7E90($t1)
        { constexpr uint32_t ps2_gen_pc = 0x10187cu; WRITE32(ADD32(GPR_U32(ctx, 9), 32400), GPR_U32(ctx, 8)); }
    label_101880:
        // 0x101880: 0x8e030020  lw          $v1, 0x20($s0)
        { constexpr uint32_t ps2_gen_pc = 0x101880u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 32))); }
        // 0x101884: 0x26020020  addiu       $v0, $s0, 0x20
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 16), 32));
        // 0x101888: 0xafa20000  sw          $v0, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x101888u; WRITE32(ADD32(GPR_U32(ctx, 29), 0), GPR_U32(ctx, 2)); }
        // 0x10188c: 0x1062000d  beq         $v1, $v0, . + 4 + (0xD << 2)
        {
            const bool branch_taken_0x10188c = (GPR_U64(ctx, 3) == GPR_U64(ctx, 2));
            ctx->pc = 0x101890u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x10188Cu;
            // 0x101890: 0xafa30004  sw          $v1, 0x4($sp) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 29), 4), GPR_U32(ctx, 3));
            ctx->in_delay_slot = false;
            if (branch_taken_0x10188c) {
                goto label_1018c4;
            }
        }
        // 0x101894: 0x0  nop
        // NOP
    label_101898:
        // 0x101898: 0x8fa30004  lw          $v1, 0x4($sp)
        { constexpr uint32_t ps2_gen_pc = 0x101898u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 4))); }
        // 0x10189c: 0x8c62005c  lw          $v0, 0x5C($v1)
        { constexpr uint32_t ps2_gen_pc = 0x10189cu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 92))); }
        // 0x1018a0: 0x84440028  lh          $a0, 0x28($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1018a0u; SET_GPR_S32(ctx, 4, (int16_t)READ16(ADD32(GPR_U32(ctx, 2), 40))); }
        // 0x1018a4: 0x8c42002c  lw          $v0, 0x2C($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1018a4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 44))); }
        // 0x1018a8: 0x40f809  jalr        $v0
        ctx->pc = 0x1018A8u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 2);
            SET_GPR_U32(ctx, 31, 0x1018B0u);
            // 0x1018ac: 0x642021  addu        $a0, $v1, $a0 (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 3), GPR_U32(ctx, 4)));
            ctx->pc = jumpTarget;
            if (!runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x1018A8u, 0x1018B0u, PS2Runtime::GuestBranchKind::IndirectCall, "JALR")) {
                return;
            }
        }
        ctx->pc = 0x1018B0u;
    label_1018b0:
        // 0x1018b0: 0x8fa20004  lw          $v0, 0x4($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1018b0u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 4))); }
        // 0x1018b4: 0x8fa30000  lw          $v1, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1018b4u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x1018b8: 0x8c420000  lw          $v0, 0x0($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1018b8u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 0))); }
        // 0x1018bc: 0x1443fff6  bne         $v0, $v1, . + 4 + (-0xA << 2)
        {
            const bool branch_taken_0x1018bc = (GPR_U64(ctx, 2) != GPR_U64(ctx, 3));
            ctx->pc = 0x1018C0u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x1018BCu;
            // 0x1018c0: 0xafa20004  sw          $v0, 0x4($sp) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 29), 4), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x1018bc) {
                ctx->pc = 0x101898u;
                if (runtime->eeCheckpointDue(11u)) {
                    return;
                }
                goto label_101898;
            }
        }
    label_1018c4:
        // 0x1018c4: 0x96020028  lhu         $v0, 0x28($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1018c4u; SET_GPR_ZE32(ctx, 2, (uint16_t)READ16(ADD32(GPR_U32(ctx, 16), 40))); }
        // 0x1018c8: 0x8e030030  lw          $v1, 0x30($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1018c8u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 48))); }
        // 0x1018cc: 0x3042fffb  andi        $v0, $v0, 0xFFFB
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)65531);
        // 0x1018d0: 0x10600007  beqz        $v1, . + 4 + (0x7 << 2)
        {
            const bool branch_taken_0x1018d0 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 0));
            ctx->pc = 0x1018D4u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x1018D0u;
            // 0x1018d4: 0xa6020028  sh          $v0, 0x28($s0) (Delay Slot)
            WRITE16(ADD32(GPR_U32(ctx, 16), 40), (uint16_t)GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x1018d0) {
                goto label_1018f0;
            }
        }
        // 0x1018d8: 0x8c620000  lw          $v0, 0x0($v1)
        { constexpr uint32_t ps2_gen_pc = 0x1018d8u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 0))); }
        // 0x1018dc: 0x200282d  daddu       $a1, $s0, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        // 0x1018e0: 0x84440008  lh          $a0, 0x8($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1018e0u; SET_GPR_S32(ctx, 4, (int16_t)READ16(ADD32(GPR_U32(ctx, 2), 8))); }
        // 0x1018e4: 0x8c42000c  lw          $v0, 0xC($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1018e4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 12))); }
        // 0x1018e8: 0x40f809  jalr        $v0
        ctx->pc = 0x1018E8u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 2);
            SET_GPR_U32(ctx, 31, 0x1018F0u);
            // 0x1018ec: 0x642021  addu        $a0, $v1, $a0 (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 3), GPR_U32(ctx, 4)));
            ctx->pc = jumpTarget;
            if (!runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x1018E8u, 0x1018F0u, PS2Runtime::GuestBranchKind::IndirectCall, "JALR")) {
                return;
            }
        }
        ctx->pc = 0x1018F0u;
    label_1018f0:
        // 0x1018f0: 0x7bb00020  lq          $s0, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1018f0u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x1018f4: 0xdfbf0010  ld          $ra, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1018f4u; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 16))); }
        // 0x1018f8: 0x3e00008  jr          $ra
        ctx->pc = 0x1018F8u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x1018fc: 0x27bd0030  addiu       $sp, $sp, 0x30 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 48));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x1018F8u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x101900u;
    }

    // 0x118FE0: the engine's toSPR normal copy through constant-address DMA register stores, as one scratchpadDirectStart.
    // The recompiler's output (src/runner/sub_00118FE0_0x118fe0.cpp) with those stores replaced; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2SprEngine118FE0(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x119088u: goto label_119088;
            default: break;
        }

        ctx->pc = 0x118fe0u;

        // 0x118fe0: 0x3c020033  lui         $v0, 0x33
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
        // 0x118fe4: 0x27bdfff0  addiu       $sp, $sp, -0x10
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967280));
        // 0x118fe8: 0x8c466f30  lw          $a2, 0x6F30($v0)
        SET_GPR_S32(ctx, 6, (int32_t)FAST_READ32(0x336F30u));
        // 0x118fec: 0x3c077000  lui         $a3, 0x7000
        SET_GPR_S32(ctx, 7, (int32_t)((uint32_t)28672 << 16));
        // 0x118ff0: 0xffbf0000  sd          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x118ff0u; WRITE64(ADD32(GPR_U32(ctx, 29), 0), GPR_U64(ctx, 31)); }
        // 0x118ff4: 0x24080400  addiu       $t0, $zero, 0x400
        SET_GPR_S32(ctx, 8, (int32_t)ADD32(GPR_U32(ctx, 0), 1024));
        // 0x118ff8: 0xac8000d8  sw          $zero, 0xD8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x118ff8u; WRITE32(ADD32(GPR_U32(ctx, 4), 216), GPR_U32(ctx, 0)); }
        // 0x118ffc: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x119000: 0x3442e010  ori         $v0, $v0, 0xE010
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)57360);
        // 0x119004: 0x24050200  addiu       $a1, $zero, 0x200
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 512));
        // 0x119008: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x11900c: 0xac450000  sw          $a1, 0x0($v0)
        ctx->pc = 0x11900cu;
        /* direct: D_STAT clear not needed */
        // 0x119010: 0x3463d410  ori         $v1, $v1, 0xD410
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)54288);
        // 0x119014: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x119018: 0xac660000  sw          $a2, 0x0($v1)
        ctx->pc = 0x119018u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D410u, GPR_U32(ctx, 6)); /* direct: MADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x11901c: 0x3442d480  ori         $v0, $v0, 0xD480
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)54400);
        // 0x119020: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x119024: 0xac470000  sw          $a3, 0x0($v0)
        ctx->pc = 0x119024u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D480u, GPR_U32(ctx, 7)); /* direct: SADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x119028: 0x3463d420  ori         $v1, $v1, 0xD420
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)54304);
        // 0x11902c: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x119030: 0xac680000  sw          $t0, 0x0($v1)
        ctx->pc = 0x119030u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D420u, GPR_U32(ctx, 8)); /* direct: QWC in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x119034: 0x3442d400  ori         $v0, $v0, 0xD400
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)54272);
        // 0x119038: 0x24030100  addiu       $v1, $zero, 0x100
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 256));
        // 0x11903c: 0x24050001  addiu       $a1, $zero, 0x1
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x119040: 0xac430000  sw          $v1, 0x0($v0)
        ctx->pc = 0x119040u;
        (void)runtime->memory().scratchpadDirectStart(false, GPR_U32(ctx, 3), GPR_U32(ctx, 6), GPR_U32(ctx, 7), GPR_U32(ctx, 8)); // direct: toSPR
        // 0x119044: 0x3c02002d  lui         $v0, 0x2D
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
        // 0x119048: 0xac457e90  sw          $a1, 0x7E90($v0)
        do { uint32_t _value = static_cast<uint32_t>(GPR_U32(ctx, 5)); ps2TraceGuestWrite(rdram, 0x2D7E90u, 4u, _value, 0u, "WRITE32", ctx); FAST_WRITE32(0x2D7E90u, _value); } while (0);
        // 0x11904c: 0x8c8500d4  lw          $a1, 0xD4($a0)
        { constexpr uint32_t ps2_gen_pc = 0x11904cu; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 212))); }
        // 0x119050: 0x8c830044  lw          $v1, 0x44($a0)
        { constexpr uint32_t ps2_gen_pc = 0x119050u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 68))); }
        // 0x119054: 0x2402000c  addiu       $v0, $zero, 0xC
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 12));
        // 0x119058: 0x621818  mult        $v1, $v1, $v0
        { int64_t result = (int64_t)GPR_S32(ctx, 3) * (int64_t)GPR_S32(ctx, 2); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 3, (int32_t)result); }
        // 0x11905c: 0x52880  sll         $a1, $a1, 2
        SET_GPR_S32(ctx, 5, (int32_t)SLL32(GPR_U32(ctx, 5), 2));
        // 0x119060: 0x8c820024  lw          $v0, 0x24($a0)
        { constexpr uint32_t ps2_gen_pc = 0x119060u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 36))); }
        // 0x119064: 0x431021  addu        $v0, $v0, $v1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
        // 0x119068: 0x8c420000  lw          $v0, 0x0($v0)
        { constexpr uint32_t ps2_gen_pc = 0x119068u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 0))); }
        // 0x11906c: 0xa22821  addu        $a1, $a1, $v0
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 5), GPR_U32(ctx, 2)));
        // 0x119070: 0x8ca30000  lw          $v1, 0x0($a1)
        { constexpr uint32_t ps2_gen_pc = 0x119070u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 0))); }
        // 0x119074: 0x8c620020  lw          $v0, 0x20($v1)
        { constexpr uint32_t ps2_gen_pc = 0x119074u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 32))); }
        // 0x119078: 0x84440018  lh          $a0, 0x18($v0)
        { constexpr uint32_t ps2_gen_pc = 0x119078u; SET_GPR_S32(ctx, 4, (int16_t)READ16(ADD32(GPR_U32(ctx, 2), 24))); }
        // 0x11907c: 0x8c42001c  lw          $v0, 0x1C($v0)
        { constexpr uint32_t ps2_gen_pc = 0x11907cu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 28))); }
        // 0x119080: 0x40f809  jalr        $v0
        ctx->pc = 0x119080u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 2);
            SET_GPR_U32(ctx, 31, 0x119088u);
            // 0x119084: 0x642021  addu        $a0, $v1, $a0 (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 3), GPR_U32(ctx, 4)));
            ctx->pc = jumpTarget;
            if (!runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x119080u, 0x119088u, PS2Runtime::GuestBranchKind::IndirectCall, "JALR")) {
                return;
            }
        }
        ctx->pc = 0x119088u;
    label_119088:
        // 0x119088: 0xdfbf0000  ld          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119088u; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x11908c: 0x3e00008  jr          $ra
        ctx->pc = 0x11908Cu;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x119090: 0x27bd0010  addiu       $sp, $sp, 0x10 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 16));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x11908Cu, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x119094u;
        // 0x119094: 0x0  nop
        // NOP
        ctx->pc = 0x119098u;
    }

    // 0x119960: the engine's toSPR normal copy through constant-address DMA register stores, as one scratchpadDirectStart.
    // The recompiler's output (src/runner/sub_00119960_0x119960.cpp) with those stores replaced; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2SprEngine119960(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x1199f8u: goto label_1199f8;
            case 0x119a10u: goto label_119a10;
            default: break;
        }

        ctx->pc = 0x119960u;

        // 0x119960: 0x3c020033  lui         $v0, 0x33
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
        // 0x119964: 0x27bdffb0  addiu       $sp, $sp, -0x50
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967216));
        // 0x119968: 0x8c466f30  lw          $a2, 0x6F30($v0)
        SET_GPR_S32(ctx, 6, (int32_t)FAST_READ32(0x336F30u));
        // 0x11996c: 0x3c077000  lui         $a3, 0x7000
        SET_GPR_S32(ctx, 7, (int32_t)((uint32_t)28672 << 16));
        // 0x119970: 0x24080400  addiu       $t0, $zero, 0x400
        SET_GPR_S32(ctx, 8, (int32_t)ADD32(GPR_U32(ctx, 0), 1024));
        // 0x119974: 0x7fb00040  sq          $s0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119974u; WRITE128(ADD32(GPR_U32(ctx, 29), 64), GPR_VEC(ctx, 16)); }
        // 0x119978: 0x7fb10030  sq          $s1, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119978u; WRITE128(ADD32(GPR_U32(ctx, 29), 48), GPR_VEC(ctx, 17)); }
        // 0x11997c: 0x7fb20020  sq          $s2, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x11997cu; WRITE128(ADD32(GPR_U32(ctx, 29), 32), GPR_VEC(ctx, 18)); }
        // 0x119980: 0x7fb30010  sq          $s3, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119980u; WRITE128(ADD32(GPR_U32(ctx, 29), 16), GPR_VEC(ctx, 19)); }
        // 0x119984: 0xffbf0000  sd          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119984u; WRITE64(ADD32(GPR_U32(ctx, 29), 0), GPR_U64(ctx, 31)); }
        // 0x119988: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x11998c: 0x3442e010  ori         $v0, $v0, 0xE010
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)57360);
        // 0x119990: 0x24050200  addiu       $a1, $zero, 0x200
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 512));
        // 0x119994: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x119998: 0xac450000  sw          $a1, 0x0($v0)
        ctx->pc = 0x119998u;
        /* direct: D_STAT clear not needed */
        // 0x11999c: 0x3463d410  ori         $v1, $v1, 0xD410
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)54288);
        // 0x1199a0: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x1199a4: 0xac660000  sw          $a2, 0x0($v1)
        ctx->pc = 0x1199a4u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D410u, GPR_U32(ctx, 6)); /* direct: MADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x1199a8: 0x3442d480  ori         $v0, $v0, 0xD480
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)54400);
        // 0x1199ac: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x1199b0: 0xac470000  sw          $a3, 0x0($v0)
        ctx->pc = 0x1199b0u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D480u, GPR_U32(ctx, 7)); /* direct: SADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x1199b4: 0x3463d420  ori         $v1, $v1, 0xD420
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)54304);
        // 0x1199b8: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x1199bc: 0xac680000  sw          $t0, 0x0($v1)
        ctx->pc = 0x1199bcu;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D420u, GPR_U32(ctx, 8)); /* direct: QWC in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x1199c0: 0x3442d400  ori         $v0, $v0, 0xD400
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)54272);
        // 0x1199c4: 0x24030100  addiu       $v1, $zero, 0x100
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 256));
        // 0x1199c8: 0x24050001  addiu       $a1, $zero, 0x1
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x1199cc: 0xac430000  sw          $v1, 0x0($v0)
        ctx->pc = 0x1199ccu;
        (void)runtime->memory().scratchpadDirectStart(false, GPR_U32(ctx, 3), GPR_U32(ctx, 6), GPR_U32(ctx, 7), GPR_U32(ctx, 8)); // direct: toSPR
        // 0x1199d0: 0x882d  daddu       $s1, $zero, $zero
        SET_GPR_U64(ctx, 17, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x1199d4: 0x3c02002d  lui         $v0, 0x2D
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
        // 0x1199d8: 0x3c030036  lui         $v1, 0x36
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)54 << 16));
        // 0x1199dc: 0xac457e90  sw          $a1, 0x7E90($v0)
        do { uint32_t _value = static_cast<uint32_t>(GPR_U32(ctx, 5)); ps2TraceGuestWrite(rdram, 0x2D7E90u, 4u, _value, 0u, "WRITE32", ctx); FAST_WRITE32(0x2D7E90u, _value); } while (0);
        // 0x1199e0: 0x8c9300d8  lw          $s3, 0xD8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1199e0u; SET_GPR_S32(ctx, 19, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 216))); }
        // 0x1199e4: 0x248200dc  addiu       $v0, $a0, 0xDC
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 4), 220));
        // 0x1199e8: 0x1260000e  beqz        $s3, . + 4 + (0xE << 2)
        {
            const bool branch_taken_0x1199e8 = (GPR_U64(ctx, 19) == GPR_U64(ctx, 0));
            ctx->pc = 0x1199ECu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x1199E8u;
            // 0x1199ec: 0x8c7230d8  lw          $s2, 0x30D8($v1) (Delay Slot)
            SET_GPR_S32(ctx, 18, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 12504)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x1199e8) {
                goto label_119a24;
            }
        }
        // 0x1199f0: 0x40802d  daddu       $s0, $v0, $zero
        SET_GPR_U64(ctx, 16, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 0));
        // 0x1199f4: 0x0  nop
        // NOP
    label_1199f8:
        // 0x1199f8: 0x8e040000  lw          $a0, 0x0($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1199f8u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 0))); }
        // 0x1199fc: 0x8c820034  lw          $v0, 0x34($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1199fcu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 52))); }
        // 0x119a00: 0x12420005  beq         $s2, $v0, . + 4 + (0x5 << 2)
        {
            const bool branch_taken_0x119a00 = (GPR_U64(ctx, 18) == GPR_U64(ctx, 2));
            // 0x119a04: 0x26310001  addiu       $s1, $s1, 0x1 (Delay Slot)
            SET_GPR_S32(ctx, 17, (int32_t)ADD32(GPR_U32(ctx, 17), 1));
            if (branch_taken_0x119a00) {
                goto label_119a18;
            }
        }
        // 0x119a08: 0xc040602  jal         func_101808
        ctx->pc = 0x119A08u;
        SET_GPR_U32(ctx, 31, 0x119A10u);
        ctx->pc = 0x101808u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x101808u, 0x119A08u, 0x119A10u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x119A10u;
    label_119a10:
        // 0x119a10: 0x8e020000  lw          $v0, 0x0($s0)
        { constexpr uint32_t ps2_gen_pc = 0x119a10u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 0))); }
        // 0x119a14: 0xac520034  sw          $s2, 0x34($v0)
        { constexpr uint32_t ps2_gen_pc = 0x119a14u; WRITE32(ADD32(GPR_U32(ctx, 2), 52), GPR_U32(ctx, 18)); }
    label_119a18:
        // 0x119a18: 0x233102b  sltu        $v0, $s1, $s3
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 17) < (uint64_t)GPR_U64(ctx, 19)) ? 1 : 0);
        // 0x119a1c: 0x1440fff6  bnez        $v0, . + 4 + (-0xA << 2)
        {
            const bool branch_taken_0x119a1c = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x119a20: 0x26100004  addiu       $s0, $s0, 0x4 (Delay Slot)
            SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 16), 4));
            if (branch_taken_0x119a1c) {
                ctx->pc = 0x1199F8u;
                if (runtime->eeCheckpointDue(11u)) {
                    return;
                }
                goto label_1199f8;
            }
        }
    label_119a24:
        // 0x119a24: 0x7bb00040  lq          $s0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119a24u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x119a28: 0x7bb10030  lq          $s1, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119a28u; SET_GPR_VEC(ctx, 17, READ128(ADD32(GPR_U32(ctx, 29), 48))); }
        // 0x119a2c: 0x7bb20020  lq          $s2, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119a2cu; SET_GPR_VEC(ctx, 18, READ128(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x119a30: 0x7bb30010  lq          $s3, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119a30u; SET_GPR_VEC(ctx, 19, READ128(ADD32(GPR_U32(ctx, 29), 16))); }
        // 0x119a34: 0xdfbf0000  ld          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x119a34u; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x119a38: 0x3e00008  jr          $ra
        ctx->pc = 0x119A38u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x119a3c: 0x27bd0050  addiu       $sp, $sp, 0x50 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 80));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x119A38u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x119A40u;
    }

    // 0x12B930: the engine's toSPR normal copy through constant-address DMA register stores, as one scratchpadDirectStart.
    // The recompiler's output (src/runner/sub_0012B930_0x12b930.cpp) with those stores replaced; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2SprEngine12B930(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x12b96cu: goto label_12b96c;
            case 0x12bb0cu: goto label_12bb0c;
            case 0x12bb70u: goto label_12bb70;
            case 0x12bb80u: goto label_12bb80;
            case 0x12bc04u: goto label_12bc04;
            case 0x12bc68u: goto label_12bc68;
            case 0x12bc9cu: goto label_12bc9c;
            case 0x12bce8u: goto label_12bce8;
            case 0x12bcf8u: goto label_12bcf8;
            case 0x12bd78u: goto label_12bd78;
            case 0x12be20u: goto label_12be20;
            case 0x12be88u: goto label_12be88;
            case 0x12be98u: goto label_12be98;
            case 0x12bf18u: goto label_12bf18;
            default: break;
        }

        ctx->pc = 0x12b930u;

        // 0x12b930: 0x27bdff30  addiu       $sp, $sp, -0xD0
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967088));
        // 0x12b934: 0x7fb10090  sq          $s1, 0x90($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12b934u; WRITE128(ADD32(GPR_U32(ctx, 29), 144), GPR_VEC(ctx, 17)); }
        // 0x12b938: 0x7fb000a0  sq          $s0, 0xA0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12b938u; WRITE128(ADD32(GPR_U32(ctx, 29), 160), GPR_VEC(ctx, 16)); }
        // 0x12b93c: 0x80882d  daddu       $s1, $a0, $zero
        SET_GPR_U64(ctx, 17, (uint64_t)GPR_U64(ctx, 4) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12b940: 0x7fb20080  sq          $s2, 0x80($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12b940u; WRITE128(ADD32(GPR_U32(ctx, 29), 128), GPR_VEC(ctx, 18)); }
        // 0x12b944: 0x700684a9  por         $s0, $zero, $a2
        SET_GPR_VEC(ctx, 16, PS2_POR(GPR_VEC(ctx, 0), GPR_VEC(ctx, 6)));
        // 0x12b948: 0x7fb30070  sq          $s3, 0x70($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12b948u; WRITE128(ADD32(GPR_U32(ctx, 29), 112), GPR_VEC(ctx, 19)); }
        // 0x12b94c: 0xa0902d  daddu       $s2, $a1, $zero
        SET_GPR_U64(ctx, 18, (uint64_t)GPR_U64(ctx, 5) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12b950: 0x7fb40060  sq          $s4, 0x60($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12b950u; WRITE128(ADD32(GPR_U32(ctx, 29), 96), GPR_VEC(ctx, 20)); }
        // 0x12b954: 0x3a0202d  daddu       $a0, $sp, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12b958: 0xffbf0050  sd          $ra, 0x50($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12b958u; WRITE64(ADD32(GPR_U32(ctx, 29), 80), GPR_U64(ctx, 31)); }
        // 0x12b95c: 0xe7b600c0  swc1        $f22, 0xC0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12b95cu; { float f = ctx->f[22]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 192), bits); } }
        // 0x12b960: 0xe7b500b8  swc1        $f21, 0xB8($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12b960u; { float f = ctx->f[21]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 184), bits); } }
        // 0x12b964: 0xc0a04b8  jal         func_2812E0
        ctx->pc = 0x12B964u;
        SET_GPR_U32(ctx, 31, 0x12B96Cu);
        ctx->pc = 0x12B968u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x12B964u;
        // 0x12b968: 0xe7b400b0  swc1        $f20, 0xB0($sp) (Delay Slot)
        { float f = ctx->f[20]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 176), bits); }
        ctx->in_delay_slot = false;
        ctx->pc = 0x2812E0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2812E0u, 0x12B964u, 0x12B96Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12B96Cu;
    label_12b96c:
        // 0x12b96c: 0x3c09002d  lui         $t1, 0x2D
        SET_GPR_S32(ctx, 9, (int32_t)((uint32_t)45 << 16));
        // 0x12b970: 0x24080001  addiu       $t0, $zero, 0x1
        SET_GPR_S32(ctx, 8, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x12b974: 0x8d227e90  lw          $v0, 0x7E90($t1)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x2D7E90u));
        // 0x12b978: 0x10480017  beq         $v0, $t0, . + 4 + (0x17 << 2)
        {
            const bool branch_taken_0x12b978 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 8));
            // 0x12b97c: 0x3c020033  lui         $v0, 0x33 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
            if (branch_taken_0x12b978) {
                goto label_12b9d8;
            }
        }
        // 0x12b980: 0x3c067000  lui         $a2, 0x7000
        SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)28672 << 16));
        // 0x12b984: 0x8c456f30  lw          $a1, 0x6F30($v0)
        { constexpr uint32_t ps2_gen_pc = 0x12b984u; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 28464))); }
        // 0x12b988: 0x24070400  addiu       $a3, $zero, 0x400
        SET_GPR_S32(ctx, 7, (int32_t)ADD32(GPR_U32(ctx, 0), 1024));
        // 0x12b98c: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x12b990: 0x3442e010  ori         $v0, $v0, 0xE010
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)57360);
        // 0x12b994: 0x24040200  addiu       $a0, $zero, 0x200
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 512));
        // 0x12b998: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x12b99c: 0xac440000  sw          $a0, 0x0($v0)
        ctx->pc = 0x12b99cu;
        /* direct: D_STAT clear not needed */
        // 0x12b9a0: 0x3463d410  ori         $v1, $v1, 0xD410
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)54288);
        // 0x12b9a4: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x12b9a8: 0xac650000  sw          $a1, 0x0($v1)
        ctx->pc = 0x12b9a8u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D410u, GPR_U32(ctx, 5)); /* direct: MADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x12b9ac: 0x3442d480  ori         $v0, $v0, 0xD480
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)54400);
        // 0x12b9b0: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x12b9b4: 0xac460000  sw          $a2, 0x0($v0)
        ctx->pc = 0x12b9b4u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D480u, GPR_U32(ctx, 6)); /* direct: SADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x12b9b8: 0x3463d420  ori         $v1, $v1, 0xD420
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)54304);
        // 0x12b9bc: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x12b9c0: 0xac670000  sw          $a3, 0x0($v1)
        ctx->pc = 0x12b9c0u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D420u, GPR_U32(ctx, 7)); /* direct: QWC in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x12b9c4: 0x3442d400  ori         $v0, $v0, 0xD400
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)54272);
        // 0x12b9c8: 0x24030100  addiu       $v1, $zero, 0x100
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 256));
        // 0x12b9cc: 0xac430000  sw          $v1, 0x0($v0)
        ctx->pc = 0x12b9ccu;
        (void)runtime->memory().scratchpadDirectStart(false, GPR_U32(ctx, 3), GPR_U32(ctx, 5), GPR_U32(ctx, 6), GPR_U32(ctx, 7)); // direct: toSPR
        // 0x12b9d0: 0xad287e90  sw          $t0, 0x7E90($t1)
        { constexpr uint32_t ps2_gen_pc = 0x12b9d0u; WRITE32(ADD32(GPR_U32(ctx, 9), 32400), GPR_U32(ctx, 8)); }
        // 0x12b9d4: 0x0  nop
        // NOP
    label_12b9d8:
        // 0x12b9d8: 0x86430002  lh          $v1, 0x2($s2)
        { constexpr uint32_t ps2_gen_pc = 0x12b9d8u; SET_GPR_S32(ctx, 3, (int16_t)READ16(ADD32(GPR_U32(ctx, 18), 2))); }
        // 0x12b9dc: 0x3c02002e  lui         $v0, 0x2E
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)46 << 16));
        // 0x12b9e0: 0xc44380d8  lwc1        $f3, -0x7F28($v0)
        { uint32_t bits = FAST_READ32(0x2D80D8u); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[3] = f; }
        // 0x12b9e4: 0x44830000  mtc1        $v1, $f0
        { uint32_t bits = GPR_U32(ctx, 3); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12b9e8: 0x46800020  cvt.s.w     $f0, $f0
        { int32_t tmp; std::memcpy(&tmp, &ctx->f[0], sizeof(tmp)); ctx->f[0] = FPU_CVT_S_W(tmp); }
        // 0x12b9ec: 0x3c014180  lui         $at, 0x4180
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)16768 << 16));
        // 0x12b9f0: 0x44810800  mtc1        $at, $f1
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12b9f4: 0x3c014270  lui         $at, 0x4270
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)17008 << 16));
        // 0x12b9f8: 0x44811000  mtc1        $at, $f2
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[2], &bits, sizeof(bits)); }
        // 0x12b9fc: 0x3c020036  lui         $v0, 0x36
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)54 << 16));
        // 0x12ba00: 0xc4443810  lwc1        $f4, 0x3810($v0)
        { uint32_t bits = FAST_READ32(0x363810u); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[4] = f; }
        // 0x12ba04: 0x46010002  mul.s       $f0, $f0, $f1
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
        // 0x12ba08: 0xc62500c4  lwc1        $f5, 0xC4($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12ba08u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 17), 196)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[5] = f; } }
        // 0x12ba0c: 0x460218c2  mul.s       $f3, $f3, $f2
        ctx->f[3] = FPU_MUL_S(ctx->f[3], ctx->f[2]);
        // 0x12ba10: 0x3c013f80  lui         $at, 0x3F80
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)16256 << 16));
        // 0x12ba14: 0x44810800  mtc1        $at, $f1
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12ba18: 0x4480a000  mtc1        $zero, $f20
        { uint32_t bits = GPR_U32(ctx, 0); std::memcpy(&ctx->f[20], &bits, sizeof(bits)); }
        // 0x12ba1c: 0x46040843  div.s       $f1, $f1, $f4
        ctx->f[1] = ps2FpuDivide(ctx->fcr31, ctx->f[1], ctx->f[4]);
        // 0x12ba20: 0xc6420014  lwc1        $f2, 0x14($s2)
        { constexpr uint32_t ps2_gen_pc = 0x12ba20u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 18), 20)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[2] = f; } }
        // 0x12ba24: 0x46030002  mul.s       $f0, $f0, $f3
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[3]);
        // 0x12ba28: 0xe7a20004  swc1        $f2, 0x4($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12ba28u; { float f = ctx->f[2]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 4), bits); } }
        // 0x12ba2c: 0x46002940  add.s       $f5, $f5, $f0
        ctx->f[5] = FPU_ADD_S(ctx->f[5], ctx->f[0]);
        // 0x12ba30: 0xe7a10000  swc1        $f1, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12ba30u; { float f = ctx->f[1]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 0), bits); } }
        // 0x12ba34: 0x46142834  c.lt.s      $f5, $f20
        ctx->fcr31 = (FPU_C_OLT_S(ctx->f[5], ctx->f[20])) ? (ctx->fcr31 | 0x800000) : (ctx->fcr31 & ~0x800000);
        // 0x12ba38: 0x0  nop
        // NOP
        // 0x12ba3c: 0x45000005  bc1f        . + 4 + (0x5 << 2)
        {
            const bool branch_taken_0x12ba3c = (!(ctx->fcr31 & 0x800000));
            ctx->pc = 0x12BA40u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x12BA3Cu;
            // 0x12ba40: 0xe62500c4  swc1        $f5, 0xC4($s1) (Delay Slot)
            { float f = ctx->f[5]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 17), 196), bits); }
            ctx->in_delay_slot = false;
            if (branch_taken_0x12ba3c) {
                goto label_12ba54;
            }
        }
        // 0x12ba44: 0x3c014780  lui         $at, 0x4780
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)18304 << 16));
        // 0x12ba48: 0x44810000  mtc1        $at, $f0
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12ba4c: 0x46002800  add.s       $f0, $f5, $f0
        ctx->f[0] = FPU_ADD_S(ctx->f[5], ctx->f[0]);
        // 0x12ba50: 0xe62000c4  swc1        $f0, 0xC4($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12ba50u; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 17), 196), bits); } }
    label_12ba54:
        // 0x12ba54: 0xc62100c4  lwc1        $f1, 0xC4($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12ba54u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 17), 196)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[1] = f; } }
        // 0x12ba58: 0x3c014800  lui         $at, 0x4800
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)18432 << 16));
        // 0x12ba5c: 0x44810000  mtc1        $at, $f0
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12ba60: 0x46010034  c.lt.s      $f0, $f1
        ctx->fcr31 = (FPU_C_OLT_S(ctx->f[0], ctx->f[1])) ? (ctx->fcr31 | 0x800000) : (ctx->fcr31 & ~0x800000);
        // 0x12ba64: 0x0  nop
        // NOP
        // 0x12ba68: 0x45020006  bc1fl       . + 4 + (0x6 << 2)
        {
            const bool branch_taken_0x12ba68 = (!(ctx->fcr31 & 0x800000));
            if (branch_taken_0x12ba68) {
                ctx->pc = 0x12BA6Cu;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x12BA68u;
                // 0x12ba6c: 0x8e2200e8  lw          $v0, 0xE8($s1) (Delay Slot)
                SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 232)));
                ctx->in_delay_slot = false;
                goto label_12ba84;
            }
        }
        // 0x12ba70: 0x3c014780  lui         $at, 0x4780
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)18304 << 16));
        // 0x12ba74: 0x44810000  mtc1        $at, $f0
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12ba78: 0x46000801  sub.s       $f0, $f1, $f0
        ctx->f[0] = FPU_SUB_S(ctx->f[1], ctx->f[0]);
        // 0x12ba7c: 0xe62000c4  swc1        $f0, 0xC4($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12ba7cu; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 17), 196), bits); } }
        // 0x12ba80: 0x8e2200e8  lw          $v0, 0xE8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12ba80u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 232))); }
    label_12ba84:
        // 0x12ba84: 0x240282d  daddu       $a1, $s2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12ba88: 0x70101fc9  prot3w      $v1, $s0
        SET_GPR_VEC(ctx, 3, PS2_PROT3W(GPR_VEC(ctx, 16)));
        // 0x12ba8c: 0xafa3000c  sw          $v1, 0xC($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12ba8cu; WRITE32(ADD32(GPR_U32(ctx, 29), 12), GPR_U32(ctx, 3)); }
        // 0x12ba90: 0x3c014000  lui         $at, 0x4000
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)16384 << 16));
        // 0x12ba94: 0x44811000  mtc1        $at, $f2
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[2], &bits, sizeof(bits)); }
        // 0x12ba98: 0x8e2300ec  lw          $v1, 0xEC($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12ba98u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 236))); }
        // 0x12ba9c: 0x2442ffff  addiu       $v0, $v0, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        // 0x12baa0: 0xafb00008  sw          $s0, 0x8($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12baa0u; WRITE32(ADD32(GPR_U32(ctx, 29), 8), GPR_U32(ctx, 16)); }
        // 0x12baa4: 0x44822800  mtc1        $v0, $f5
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[5], &bits, sizeof(bits)); }
        // 0x12baa8: 0x46802960  cvt.s.w     $f5, $f5
        { int32_t tmp; std::memcpy(&tmp, &ctx->f[5], sizeof(tmp)); ctx->f[5] = FPU_CVT_S_W(tmp); }
        // 0x12baac: 0xc6460004  lwc1        $f6, 0x4($s2)
        { constexpr uint32_t ps2_gen_pc = 0x12baacu; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 18), 4)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[6] = f; } }
        // 0x12bab0: 0x2463ffff  addiu       $v1, $v1, -0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 3), 4294967295));
        // 0x12bab4: 0xc6470008  lwc1        $f7, 0x8($s2)
        { constexpr uint32_t ps2_gen_pc = 0x12bab4u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 18), 8)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[7] = f; } }
        // 0x12bab8: 0x44831800  mtc1        $v1, $f3
        { uint32_t bits = GPR_U32(ctx, 3); std::memcpy(&ctx->f[3], &bits, sizeof(bits)); }
        // 0x12babc: 0x468018e0  cvt.s.w     $f3, $f3
        { int32_t tmp; std::memcpy(&tmp, &ctx->f[3], sizeof(tmp)); ctx->f[3] = FPU_CVT_S_W(tmp); }
        // 0x12bac0: 0xc641000c  lwc1        $f1, 0xC($s2)
        { constexpr uint32_t ps2_gen_pc = 0x12bac0u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 18), 12)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[1] = f; } }
        // 0x12bac4: 0x46051543  div.s       $f21, $f2, $f5
        ctx->f[21] = ps2FpuDivide(ctx->fcr31, ctx->f[2], ctx->f[5]);
        // 0x12bac8: 0xc6400010  lwc1        $f0, 0x10($s2)
        { constexpr uint32_t ps2_gen_pc = 0x12bac8u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 18), 16)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bacc: 0x220202d  daddu       $a0, $s1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bad0: 0x46060841  sub.s       $f1, $f1, $f6
        ctx->f[1] = FPU_SUB_S(ctx->f[1], ctx->f[6]);
        // 0x12bad4: 0x3c01bf80  lui         $at, 0xBF80
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)49024 << 16));
        // 0x12bad8: 0x44812000  mtc1        $at, $f4
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[4], &bits, sizeof(bits)); }
        // 0x12badc: 0x46070001  sub.s       $f0, $f0, $f7
        ctx->f[0] = FPU_SUB_S(ctx->f[0], ctx->f[7]);
        // 0x12bae0: 0x8e3000f0  lw          $s0, 0xF0($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bae0u; SET_GPR_S32(ctx, 16, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 240))); }
        // 0x12bae4: 0x46031583  div.s       $f22, $f2, $f3
        ctx->f[22] = ps2FpuDivide(ctx->fcr31, ctx->f[2], ctx->f[3]);
        // 0x12bae8: 0xe7a40010  swc1        $f4, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bae8u; { float f = ctx->f[4]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 16), bits); } }
        // 0x12baec: 0xe7a10030  swc1        $f1, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12baecu; { float f = ctx->f[1]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 48), bits); } }
        // 0x12baf0: 0x3a0302d  daddu       $a2, $sp, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12baf4: 0xe7a00034  swc1        $f0, 0x34($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12baf4u; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 52), bits); } }
        // 0x12baf8: 0x24130001  addiu       $s3, $zero, 0x1
        SET_GPR_S32(ctx, 19, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x12bafc: 0xe7a60028  swc1        $f6, 0x28($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bafcu; { float f = ctx->f[6]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 40), bits); } }
        // 0x12bb00: 0xe7a7002c  swc1        $f7, 0x2C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb00u; { float f = ctx->f[7]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 44), bits); } }
        // 0x12bb04: 0xc04adf6  jal         func_12B7D8
        ctx->pc = 0x12BB04u;
        SET_GPR_U32(ctx, 31, 0x12BB0Cu);
        ctx->pc = 0x12BB08u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x12BB04u;
        // 0x12bb08: 0xe7a40014  swc1        $f4, 0x14($sp) (Delay Slot)
        { float f = ctx->f[4]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 20), bits); }
        ctx->in_delay_slot = false;
        ctx->pc = 0x12B7D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x12B7D8u, 0x12BB04u, 0x12BB0Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12BB0Cu;
    label_12bb0c:
        // 0x12bb0c: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb0cu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bb10: 0xc7a00020  lwc1        $f0, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb10u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 32)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bb14: 0x44820800  mtc1        $v0, $f1
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12bb18: 0xc7a2001c  lwc1        $f2, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb18u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[2] = f; } }
        // 0x12bb1c: 0x46010002  mul.s       $f0, $f0, $f1
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
        // 0x12bb20: 0x8e2300e8  lw          $v1, 0xE8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bb20u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 232))); }
        // 0x12bb24: 0x2463ffff  addiu       $v1, $v1, -0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 3), 4294967295));
        // 0x12bb28: 0x46020002  mul.s       $f0, $f0, $f2
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[2]);
        // 0x12bb2c: 0x263182a  slt         $v1, $s3, $v1
        SET_GPR_U64(ctx, 3, ((int64_t)GPR_S64(ctx, 19) < (int64_t)GPR_S64(ctx, 3)) ? 1 : 0);
        // 0x12bb30: 0x4600a028  max.s       $f0, $f20, $f0
        ctx->f[0] = std::max(ctx->f[20], ctx->f[0]);
        // 0x12bb34: 0xe6000008  swc1        $f0, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bb34u; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 8), bits); } }
        // 0x12bb38: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb38u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bb3c: 0xc7a00024  lwc1        $f0, 0x24($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb3cu; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 36)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bb40: 0x700217c9  prot3w      $v0, $v0
        SET_GPR_VEC(ctx, 2, PS2_PROT3W(GPR_VEC(ctx, 2)));
        // 0x12bb44: 0x44820800  mtc1        $v0, $f1
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12bb48: 0xc7a2001c  lwc1        $f2, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb48u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[2] = f; } }
        // 0x12bb4c: 0x46010002  mul.s       $f0, $f0, $f1
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
        // 0x12bb50: 0x46020002  mul.s       $f0, $f0, $f2
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[2]);
        // 0x12bb54: 0x4600a028  max.s       $f0, $f20, $f0
        ctx->f[0] = std::max(ctx->f[20], ctx->f[0]);
        // 0x12bb58: 0xe600000c  swc1        $f0, 0xC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bb58u; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 12), bits); } }
        // 0x12bb5c: 0x26100014  addiu       $s0, $s0, 0x14
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 16), 20));
        // 0x12bb60: 0xc7a00010  lwc1        $f0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb60u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 16)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bb64: 0x46150000  add.s       $f0, $f0, $f21
        ctx->f[0] = FPU_ADD_S(ctx->f[0], ctx->f[21]);
        // 0x12bb68: 0x10600021  beqz        $v1, . + 4 + (0x21 << 2)
        {
            const bool branch_taken_0x12bb68 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 0));
            ctx->pc = 0x12BB6Cu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x12BB68u;
            // 0x12bb6c: 0xe7a00010  swc1        $f0, 0x10($sp) (Delay Slot)
            { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 16), bits); }
            ctx->in_delay_slot = false;
            if (branch_taken_0x12bb68) {
                goto label_12bbf0;
            }
        }
    label_12bb70:
        // 0x12bb70: 0x220202d  daddu       $a0, $s1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bb74: 0x240282d  daddu       $a1, $s2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bb78: 0xc04adf6  jal         func_12B7D8
        ctx->pc = 0x12BB78u;
        SET_GPR_U32(ctx, 31, 0x12BB80u);
        // 0x12bb7c: 0x3a0302d  daddu       $a2, $sp, $zero (Delay Slot)
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x12B7D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x12B7D8u, 0x12BB78u, 0x12BB80u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12BB80u;
    label_12bb80:
        // 0x12bb80: 0x8fa30020  lw          $v1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb80u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x12bb84: 0xdba10040  lqc2        $vf1, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb84u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bb88: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bb8c: 0x4b020858  vmulx.x     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, 0, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bb90: 0x8fa3001c  lw          $v1, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bb90u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 28))); }
        // 0x12bb94: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bb98: 0x4b020858  vmulx.x     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, 0, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bb9c: 0x48230800  qmfc2.ni    $v1, $vf1
        SET_GPR_VEC(ctx, 3, _mm_castps_si128(ctx->vu0_vf[1]));
        // 0x12bba0: 0x44801000  mtc1        $zero, $f2
        { uint32_t bits = GPR_U32(ctx, 0); std::memcpy(&ctx->f[2], &bits, sizeof(bits)); }
        // 0x12bba4: 0xae030008  sw          $v1, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bba4u; WRITE32(ADD32(GPR_U32(ctx, 16), 8), GPR_U32(ctx, 3)); }
        // 0x12bba8: 0x26730001  addiu       $s3, $s3, 0x1
        SET_GPR_S32(ctx, 19, (int32_t)ADD32(GPR_U32(ctx, 19), 1));
        // 0x12bbac: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bbacu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bbb0: 0xc7a00024  lwc1        $f0, 0x24($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bbb0u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 36)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bbb4: 0x700217c9  prot3w      $v0, $v0
        SET_GPR_VEC(ctx, 2, PS2_PROT3W(GPR_VEC(ctx, 2)));
        // 0x12bbb8: 0x44820800  mtc1        $v0, $f1
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12bbbc: 0xc7a3001c  lwc1        $f3, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bbbcu; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[3] = f; } }
        // 0x12bbc0: 0x46010002  mul.s       $f0, $f0, $f1
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
        // 0x12bbc4: 0x8e2200e8  lw          $v0, 0xE8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bbc4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 232))); }
        // 0x12bbc8: 0x2442ffff  addiu       $v0, $v0, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        // 0x12bbcc: 0x46030002  mul.s       $f0, $f0, $f3
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[3]);
        // 0x12bbd0: 0x262102a  slt         $v0, $s3, $v0
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 19) < (int64_t)GPR_S64(ctx, 2)) ? 1 : 0);
        // 0x12bbd4: 0x460010a8  max.s       $f2, $f2, $f0
        ctx->f[2] = std::max(ctx->f[2], ctx->f[0]);
        // 0x12bbd8: 0xe602000c  swc1        $f2, 0xC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bbd8u; { float f = ctx->f[2]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 12), bits); } }
        // 0x12bbdc: 0x26100014  addiu       $s0, $s0, 0x14
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 16), 20));
        // 0x12bbe0: 0xc7a00010  lwc1        $f0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bbe0u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 16)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bbe4: 0x46150000  add.s       $f0, $f0, $f21
        ctx->f[0] = FPU_ADD_S(ctx->f[0], ctx->f[21]);
        // 0x12bbe8: 0x1440ffe1  bnez        $v0, . + 4 + (-0x1F << 2)
        {
            const bool branch_taken_0x12bbe8 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x12BBECu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x12BBE8u;
            // 0x12bbec: 0xe7a00010  swc1        $f0, 0x10($sp) (Delay Slot)
            { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 16), bits); }
            ctx->in_delay_slot = false;
            if (branch_taken_0x12bbe8) {
                ctx->pc = 0x12BB70u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_12bb70;
            }
        }
    label_12bbf0:
        // 0x12bbf0: 0x220202d  daddu       $a0, $s1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bbf4: 0x240282d  daddu       $a1, $s2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bbf8: 0x3a0302d  daddu       $a2, $sp, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bbfc: 0xc04adf6  jal         func_12B7D8
        ctx->pc = 0x12BBFCu;
        SET_GPR_U32(ctx, 31, 0x12BC04u);
        // 0x12bc00: 0x24140001  addiu       $s4, $zero, 0x1 (Delay Slot)
        SET_GPR_S32(ctx, 20, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        ctx->pc = 0x12B7D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x12B7D8u, 0x12BBFCu, 0x12BC04u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12BC04u;
    label_12bc04:
        // 0x12bc04: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bc04u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bc08: 0xc7a00020  lwc1        $f0, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bc08u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 32)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bc0c: 0x44820800  mtc1        $v0, $f1
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12bc10: 0xc7a2001c  lwc1        $f2, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bc10u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[2] = f; } }
        // 0x12bc14: 0x46010002  mul.s       $f0, $f0, $f1
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
        // 0x12bc18: 0x8e2300ec  lw          $v1, 0xEC($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bc18u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 236))); }
        // 0x12bc1c: 0x44800800  mtc1        $zero, $f1
        { uint32_t bits = GPR_U32(ctx, 0); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12bc20: 0x2463ffff  addiu       $v1, $v1, -0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 3), 4294967295));
        // 0x12bc24: 0x46020002  mul.s       $f0, $f0, $f2
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[2]);
        // 0x12bc28: 0x283182a  slt         $v1, $s4, $v1
        SET_GPR_U64(ctx, 3, ((int64_t)GPR_S64(ctx, 20) < (int64_t)GPR_S64(ctx, 3)) ? 1 : 0);
        // 0x12bc2c: 0x46000829  min.s       $f0, $f1, $f0
        ctx->f[0] = std::min(ctx->f[1], ctx->f[0]);
        // 0x12bc30: 0xe6000008  swc1        $f0, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bc30u; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 8), bits); } }
        // 0x12bc34: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bc34u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bc38: 0xc7a00024  lwc1        $f0, 0x24($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bc38u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 36)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bc3c: 0x700217c9  prot3w      $v0, $v0
        SET_GPR_VEC(ctx, 2, PS2_PROT3W(GPR_VEC(ctx, 2)));
        // 0x12bc40: 0x44821000  mtc1        $v0, $f2
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[2], &bits, sizeof(bits)); }
        // 0x12bc44: 0xc7a3001c  lwc1        $f3, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bc44u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[3] = f; } }
        // 0x12bc48: 0x46020002  mul.s       $f0, $f0, $f2
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[2]);
        // 0x12bc4c: 0x46030002  mul.s       $f0, $f0, $f3
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[3]);
        // 0x12bc50: 0x46000868  max.s       $f1, $f1, $f0
        ctx->f[1] = std::max(ctx->f[1], ctx->f[0]);
        // 0x12bc54: 0xe601000c  swc1        $f1, 0xC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bc54u; { float f = ctx->f[1]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 12), bits); } }
        // 0x12bc58: 0xc7a00014  lwc1        $f0, 0x14($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bc58u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 20)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bc5c: 0x46160000  add.s       $f0, $f0, $f22
        ctx->f[0] = FPU_ADD_S(ctx->f[0], ctx->f[22]);
        // 0x12bc60: 0x10600061  beqz        $v1, . + 4 + (0x61 << 2)
        {
            const bool branch_taken_0x12bc60 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 0));
            ctx->pc = 0x12BC64u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x12BC60u;
            // 0x12bc64: 0xe7a00014  swc1        $f0, 0x14($sp) (Delay Slot)
            { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 20), bits); }
            ctx->in_delay_slot = false;
            if (branch_taken_0x12bc60) {
                goto label_12bde8;
            }
        }
    label_12bc68:
        // 0x12bc68: 0x8e2200e8  lw          $v0, 0xE8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bc68u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 232))); }
        // 0x12bc6c: 0x24030014  addiu       $v1, $zero, 0x14
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 20));
        // 0x12bc70: 0x8e2700f0  lw          $a3, 0xF0($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bc70u; SET_GPR_S32(ctx, 7, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 240))); }
        // 0x12bc74: 0x220202d  daddu       $a0, $s1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bc78: 0x541018  mult        $v0, $v0, $s4
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 20); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 2, (int32_t)result); }
        // 0x12bc7c: 0x3c01bf80  lui         $at, 0xBF80
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)49024 << 16));
        // 0x12bc80: 0x44810000  mtc1        $at, $f0
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12bc84: 0x240282d  daddu       $a1, $s2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bc88: 0x3a0302d  daddu       $a2, $sp, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bc8c: 0xe7a00010  swc1        $f0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bc8cu; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 16), bits); } }
        // 0x12bc90: 0x431018  mult        $v0, $v0, $v1
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 3); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 2, (int32_t)result); }
        // 0x12bc94: 0xc04adf6  jal         func_12B7D8
        ctx->pc = 0x12BC94u;
        SET_GPR_U32(ctx, 31, 0x12BC9Cu);
        // 0x12bc98: 0xe28021  addu        $s0, $a3, $v0 (Delay Slot)
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 7), GPR_U32(ctx, 2)));
        ctx->pc = 0x12B7D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x12B7D8u, 0x12BC94u, 0x12BC9Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12BC9Cu;
    label_12bc9c:
        // 0x12bc9c: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bc9cu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bca0: 0xc7a10020  lwc1        $f1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bca0u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 32)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[1] = f; } }
        // 0x12bca4: 0x44820000  mtc1        $v0, $f0
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12bca8: 0xc7a2001c  lwc1        $f2, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bca8u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[2] = f; } }
        // 0x12bcac: 0x46000842  mul.s       $f1, $f1, $f0
        ctx->f[1] = FPU_MUL_S(ctx->f[1], ctx->f[0]);
        // 0x12bcb0: 0x44800000  mtc1        $zero, $f0
        { uint32_t bits = GPR_U32(ctx, 0); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12bcb4: 0x46020842  mul.s       $f1, $f1, $f2
        ctx->f[1] = FPU_MUL_S(ctx->f[1], ctx->f[2]);
        // 0x12bcb8: 0x46010028  max.s       $f0, $f0, $f1
        ctx->f[0] = std::max(ctx->f[0], ctx->f[1]);
        // 0x12bcbc: 0xe6000008  swc1        $f0, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bcbcu; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 8), bits); } }
        // 0x12bcc0: 0x8fa30024  lw          $v1, 0x24($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bcc0u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 36))); }
        // 0x12bcc4: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bcc8: 0xdba10040  lqc2        $vf1, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bcc8u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bccc: 0x4a820858  vmulx.y     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, -1, 0); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bcd0: 0x8fa3001c  lw          $v1, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bcd0u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 28))); }
        // 0x12bcd4: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bcd8: 0x4a820858  vmulx.y     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, -1, 0); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bcdc: 0x48230800  qmfc2.ni    $v1, $vf1
        SET_GPR_VEC(ctx, 3, _mm_castps_si128(ctx->vu0_vf[1]));
        // 0x12bce0: 0x10000017  b           . + 4 + (0x17 << 2)
        {
            const bool branch_taken_0x12bce0 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x12bce4: 0x24130001  addiu       $s3, $zero, 0x1 (Delay Slot)
            SET_GPR_S32(ctx, 19, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
            if (branch_taken_0x12bce0) {
                goto label_12bd40;
            }
        }
    label_12bce8:
        // 0x12bce8: 0x220202d  daddu       $a0, $s1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bcec: 0x240282d  daddu       $a1, $s2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bcf0: 0xc04adf6  jal         func_12B7D8
        ctx->pc = 0x12BCF0u;
        SET_GPR_U32(ctx, 31, 0x12BCF8u);
        // 0x12bcf4: 0x3a0302d  daddu       $a2, $sp, $zero (Delay Slot)
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x12B7D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x12B7D8u, 0x12BCF0u, 0x12BCF8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12BCF8u;
    label_12bcf8:
        // 0x12bcf8: 0x8fa30020  lw          $v1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bcf8u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x12bcfc: 0xdba10040  lqc2        $vf1, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bcfcu; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bd00: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bd04: 0x4b020858  vmulx.x     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, 0, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bd08: 0x8fa3001c  lw          $v1, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bd08u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 28))); }
        // 0x12bd0c: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bd10: 0x4b020858  vmulx.x     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, 0, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bd14: 0x48230800  qmfc2.ni    $v1, $vf1
        SET_GPR_VEC(ctx, 3, _mm_castps_si128(ctx->vu0_vf[1]));
        // 0x12bd18: 0xae030008  sw          $v1, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bd18u; WRITE32(ADD32(GPR_U32(ctx, 16), 8), GPR_U32(ctx, 3)); }
        // 0x12bd1c: 0x8fa30024  lw          $v1, 0x24($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bd1cu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 36))); }
        // 0x12bd20: 0xdba10040  lqc2        $vf1, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bd20u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bd24: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bd28: 0x4a820858  vmulx.y     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, -1, 0); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bd2c: 0x8fa3001c  lw          $v1, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bd2cu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 28))); }
        // 0x12bd30: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bd34: 0x4a820858  vmulx.y     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, -1, 0); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bd38: 0x48230800  qmfc2.ni    $v1, $vf1
        SET_GPR_VEC(ctx, 3, _mm_castps_si128(ctx->vu0_vf[1]));
        // 0x12bd3c: 0x26730001  addiu       $s3, $s3, 0x1
        SET_GPR_S32(ctx, 19, (int32_t)ADD32(GPR_U32(ctx, 19), 1));
    label_12bd40:
        // 0x12bd40: 0x700317c9  prot3w      $v0, $v1
        SET_GPR_VEC(ctx, 2, PS2_PROT3W(GPR_VEC(ctx, 3)));
        // 0x12bd44: 0xae02000c  sw          $v0, 0xC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bd44u; WRITE32(ADD32(GPR_U32(ctx, 16), 12), GPR_U32(ctx, 2)); }
        // 0x12bd48: 0xc7a00010  lwc1        $f0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bd48u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 16)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bd4c: 0x26100014  addiu       $s0, $s0, 0x14
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 16), 20));
        // 0x12bd50: 0x8e2200e8  lw          $v0, 0xE8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bd50u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 232))); }
        // 0x12bd54: 0x46150000  add.s       $f0, $f0, $f21
        ctx->f[0] = FPU_ADD_S(ctx->f[0], ctx->f[21]);
        // 0x12bd58: 0x2442ffff  addiu       $v0, $v0, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        // 0x12bd5c: 0x262102a  slt         $v0, $s3, $v0
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 19) < (int64_t)GPR_S64(ctx, 2)) ? 1 : 0);
        // 0x12bd60: 0x1440ffe1  bnez        $v0, . + 4 + (-0x1F << 2)
        {
            const bool branch_taken_0x12bd60 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x12BD64u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x12BD60u;
            // 0x12bd64: 0xe7a00010  swc1        $f0, 0x10($sp) (Delay Slot)
            { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 16), bits); }
            ctx->in_delay_slot = false;
            if (branch_taken_0x12bd60) {
                ctx->pc = 0x12BCE8u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_12bce8;
            }
        }
        // 0x12bd68: 0x220202d  daddu       $a0, $s1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bd6c: 0x240282d  daddu       $a1, $s2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bd70: 0xc04adf6  jal         func_12B7D8
        ctx->pc = 0x12BD70u;
        SET_GPR_U32(ctx, 31, 0x12BD78u);
        // 0x12bd74: 0x3a0302d  daddu       $a2, $sp, $zero (Delay Slot)
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x12B7D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x12B7D8u, 0x12BD70u, 0x12BD78u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12BD78u;
    label_12bd78:
        // 0x12bd78: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bd78u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bd7c: 0xc7a10020  lwc1        $f1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bd7cu; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 32)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[1] = f; } }
        // 0x12bd80: 0x44820000  mtc1        $v0, $f0
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12bd84: 0xc7a2001c  lwc1        $f2, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bd84u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[2] = f; } }
        // 0x12bd88: 0x46000842  mul.s       $f1, $f1, $f0
        ctx->f[1] = FPU_MUL_S(ctx->f[1], ctx->f[0]);
        // 0x12bd8c: 0x44800000  mtc1        $zero, $f0
        { uint32_t bits = GPR_U32(ctx, 0); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12bd90: 0x46020842  mul.s       $f1, $f1, $f2
        ctx->f[1] = FPU_MUL_S(ctx->f[1], ctx->f[2]);
        // 0x12bd94: 0x46010029  min.s       $f0, $f0, $f1
        ctx->f[0] = std::min(ctx->f[0], ctx->f[1]);
        // 0x12bd98: 0xe6000008  swc1        $f0, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bd98u; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 8), bits); } }
        // 0x12bd9c: 0x8fa30024  lw          $v1, 0x24($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bd9cu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 36))); }
        // 0x12bda0: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bda4: 0xdba10040  lqc2        $vf1, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bda4u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bda8: 0x4a820858  vmulx.y     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, -1, 0); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bdac: 0x8fa3001c  lw          $v1, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bdacu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 28))); }
        // 0x12bdb0: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bdb4: 0x4a820858  vmulx.y     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, -1, 0); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bdb8: 0x48230800  qmfc2.ni    $v1, $vf1
        SET_GPR_VEC(ctx, 3, _mm_castps_si128(ctx->vu0_vf[1]));
        // 0x12bdbc: 0x26940001  addiu       $s4, $s4, 0x1
        SET_GPR_S32(ctx, 20, (int32_t)ADD32(GPR_U32(ctx, 20), 1));
        // 0x12bdc0: 0x700317c9  prot3w      $v0, $v1
        SET_GPR_VEC(ctx, 2, PS2_PROT3W(GPR_VEC(ctx, 3)));
        // 0x12bdc4: 0xae02000c  sw          $v0, 0xC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bdc4u; WRITE32(ADD32(GPR_U32(ctx, 16), 12), GPR_U32(ctx, 2)); }
        // 0x12bdc8: 0xc7a00014  lwc1        $f0, 0x14($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bdc8u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 20)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bdcc: 0x8e2200ec  lw          $v0, 0xEC($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bdccu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 236))); }
        // 0x12bdd0: 0x46160000  add.s       $f0, $f0, $f22
        ctx->f[0] = FPU_ADD_S(ctx->f[0], ctx->f[22]);
        // 0x12bdd4: 0x2442ffff  addiu       $v0, $v0, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        // 0x12bdd8: 0x282102a  slt         $v0, $s4, $v0
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 20) < (int64_t)GPR_S64(ctx, 2)) ? 1 : 0);
        // 0x12bddc: 0x1440ffa2  bnez        $v0, . + 4 + (-0x5E << 2)
        {
            const bool branch_taken_0x12bddc = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x12BDE0u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x12BDDCu;
            // 0x12bde0: 0xe7a00014  swc1        $f0, 0x14($sp) (Delay Slot)
            { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 20), bits); }
            ctx->in_delay_slot = false;
            if (branch_taken_0x12bddc) {
                ctx->pc = 0x12BC68u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_12bc68;
            }
        }
        // 0x12bde4: 0x0  nop
        // NOP
    label_12bde8:
        // 0x12bde8: 0x8e2200e8  lw          $v0, 0xE8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bde8u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 232))); }
        // 0x12bdec: 0x24030014  addiu       $v1, $zero, 0x14
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 20));
        // 0x12bdf0: 0x8e2700f0  lw          $a3, 0xF0($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bdf0u; SET_GPR_S32(ctx, 7, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 240))); }
        // 0x12bdf4: 0x220202d  daddu       $a0, $s1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bdf8: 0x541018  mult        $v0, $v0, $s4
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 20); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 2, (int32_t)result); }
        // 0x12bdfc: 0x3c01bf80  lui         $at, 0xBF80
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)49024 << 16));
        // 0x12be00: 0x44810000  mtc1        $at, $f0
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[0], &bits, sizeof(bits)); }
        // 0x12be04: 0x240282d  daddu       $a1, $s2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12be08: 0x3a0302d  daddu       $a2, $sp, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12be0c: 0xe7a00010  swc1        $f0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be0cu; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 16), bits); } }
        // 0x12be10: 0x24130001  addiu       $s3, $zero, 0x1
        SET_GPR_S32(ctx, 19, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x12be14: 0x431018  mult        $v0, $v0, $v1
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 3); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 2, (int32_t)result); }
        // 0x12be18: 0xc04adf6  jal         func_12B7D8
        ctx->pc = 0x12BE18u;
        SET_GPR_U32(ctx, 31, 0x12BE20u);
        // 0x12be1c: 0xe28021  addu        $s0, $a3, $v0 (Delay Slot)
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 7), GPR_U32(ctx, 2)));
        ctx->pc = 0x12B7D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x12B7D8u, 0x12BE18u, 0x12BE20u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12BE20u;
    label_12be20:
        // 0x12be20: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be20u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12be24: 0xc7a00020  lwc1        $f0, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be24u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 32)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12be28: 0x44820800  mtc1        $v0, $f1
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12be2c: 0xc7a2001c  lwc1        $f2, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be2cu; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[2] = f; } }
        // 0x12be30: 0x46010002  mul.s       $f0, $f0, $f1
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
        // 0x12be34: 0x8e2300e8  lw          $v1, 0xE8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12be34u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 232))); }
        // 0x12be38: 0x44800800  mtc1        $zero, $f1
        { uint32_t bits = GPR_U32(ctx, 0); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12be3c: 0x2463ffff  addiu       $v1, $v1, -0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 3), 4294967295));
        // 0x12be40: 0x46020002  mul.s       $f0, $f0, $f2
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[2]);
        // 0x12be44: 0x263182a  slt         $v1, $s3, $v1
        SET_GPR_U64(ctx, 3, ((int64_t)GPR_S64(ctx, 19) < (int64_t)GPR_S64(ctx, 3)) ? 1 : 0);
        // 0x12be48: 0x46000828  max.s       $f0, $f1, $f0
        ctx->f[0] = std::max(ctx->f[1], ctx->f[0]);
        // 0x12be4c: 0xe6000008  swc1        $f0, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12be4cu; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 8), bits); } }
        // 0x12be50: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be50u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12be54: 0xc7a00024  lwc1        $f0, 0x24($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be54u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 36)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12be58: 0x700217c9  prot3w      $v0, $v0
        SET_GPR_VEC(ctx, 2, PS2_PROT3W(GPR_VEC(ctx, 2)));
        // 0x12be5c: 0x44821000  mtc1        $v0, $f2
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[2], &bits, sizeof(bits)); }
        // 0x12be60: 0xc7a3001c  lwc1        $f3, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be60u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[3] = f; } }
        // 0x12be64: 0x46020002  mul.s       $f0, $f0, $f2
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[2]);
        // 0x12be68: 0x46030002  mul.s       $f0, $f0, $f3
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[3]);
        // 0x12be6c: 0x46000869  min.s       $f1, $f1, $f0
        ctx->f[1] = std::min(ctx->f[1], ctx->f[0]);
        // 0x12be70: 0xe601000c  swc1        $f1, 0xC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12be70u; { float f = ctx->f[1]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 12), bits); } }
        // 0x12be74: 0x26100014  addiu       $s0, $s0, 0x14
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 16), 20));
        // 0x12be78: 0xc7a00010  lwc1        $f0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be78u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 16)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12be7c: 0x46150000  add.s       $f0, $f0, $f21
        ctx->f[0] = FPU_ADD_S(ctx->f[0], ctx->f[21]);
        // 0x12be80: 0x10600021  beqz        $v1, . + 4 + (0x21 << 2)
        {
            const bool branch_taken_0x12be80 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 0));
            ctx->pc = 0x12BE84u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x12BE80u;
            // 0x12be84: 0xe7a00010  swc1        $f0, 0x10($sp) (Delay Slot)
            { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 16), bits); }
            ctx->in_delay_slot = false;
            if (branch_taken_0x12be80) {
                goto label_12bf08;
            }
        }
    label_12be88:
        // 0x12be88: 0x220202d  daddu       $a0, $s1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12be8c: 0x240282d  daddu       $a1, $s2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12be90: 0xc04adf6  jal         func_12B7D8
        ctx->pc = 0x12BE90u;
        SET_GPR_U32(ctx, 31, 0x12BE98u);
        // 0x12be94: 0x3a0302d  daddu       $a2, $sp, $zero (Delay Slot)
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x12B7D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x12B7D8u, 0x12BE90u, 0x12BE98u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12BE98u;
    label_12be98:
        // 0x12be98: 0x8fa30020  lw          $v1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be98u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x12be9c: 0xdba10040  lqc2        $vf1, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12be9cu; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bea0: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12bea4: 0x4b020858  vmulx.x     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, 0, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12bea8: 0x8fa3001c  lw          $v1, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bea8u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 28))); }
        // 0x12beac: 0x48a31000  qmtc2.ni    $v1, $vf2
        ctx->vu0_vf[2] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x12beb0: 0x4b020858  vmulx.x     $vf1, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(0, 0, 0, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x12beb4: 0x48230800  qmfc2.ni    $v1, $vf1
        SET_GPR_VEC(ctx, 3, _mm_castps_si128(ctx->vu0_vf[1]));
        // 0x12beb8: 0x44801000  mtc1        $zero, $f2
        { uint32_t bits = GPR_U32(ctx, 0); std::memcpy(&ctx->f[2], &bits, sizeof(bits)); }
        // 0x12bebc: 0xae030008  sw          $v1, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bebcu; WRITE32(ADD32(GPR_U32(ctx, 16), 8), GPR_U32(ctx, 3)); }
        // 0x12bec0: 0x26730001  addiu       $s3, $s3, 0x1
        SET_GPR_S32(ctx, 19, (int32_t)ADD32(GPR_U32(ctx, 19), 1));
        // 0x12bec4: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bec4u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bec8: 0xc7a00024  lwc1        $f0, 0x24($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bec8u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 36)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12becc: 0x700217c9  prot3w      $v0, $v0
        SET_GPR_VEC(ctx, 2, PS2_PROT3W(GPR_VEC(ctx, 2)));
        // 0x12bed0: 0x44820800  mtc1        $v0, $f1
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12bed4: 0xc7a3001c  lwc1        $f3, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bed4u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[3] = f; } }
        // 0x12bed8: 0x46010002  mul.s       $f0, $f0, $f1
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
        // 0x12bedc: 0x8e2200e8  lw          $v0, 0xE8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x12bedcu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 232))); }
        // 0x12bee0: 0x2442ffff  addiu       $v0, $v0, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967295));
        // 0x12bee4: 0x46030002  mul.s       $f0, $f0, $f3
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[3]);
        // 0x12bee8: 0x262102a  slt         $v0, $s3, $v0
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 19) < (int64_t)GPR_S64(ctx, 2)) ? 1 : 0);
        // 0x12beec: 0x460010a9  min.s       $f2, $f2, $f0
        ctx->f[2] = std::min(ctx->f[2], ctx->f[0]);
        // 0x12bef0: 0xe602000c  swc1        $f2, 0xC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bef0u; { float f = ctx->f[2]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 12), bits); } }
        // 0x12bef4: 0x26100014  addiu       $s0, $s0, 0x14
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 16), 20));
        // 0x12bef8: 0xc7a00010  lwc1        $f0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bef8u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 16)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12befc: 0x46150000  add.s       $f0, $f0, $f21
        ctx->f[0] = FPU_ADD_S(ctx->f[0], ctx->f[21]);
        // 0x12bf00: 0x1440ffe1  bnez        $v0, . + 4 + (-0x1F << 2)
        {
            const bool branch_taken_0x12bf00 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x12BF04u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x12BF00u;
            // 0x12bf04: 0xe7a00010  swc1        $f0, 0x10($sp) (Delay Slot)
            { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 29), 16), bits); }
            ctx->in_delay_slot = false;
            if (branch_taken_0x12bf00) {
                ctx->pc = 0x12BE88u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_12be88;
            }
        }
    label_12bf08:
        // 0x12bf08: 0x220202d  daddu       $a0, $s1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bf0c: 0x240282d  daddu       $a1, $s2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        // 0x12bf10: 0xc04adf6  jal         func_12B7D8
        ctx->pc = 0x12BF10u;
        SET_GPR_U32(ctx, 31, 0x12BF18u);
        // 0x12bf14: 0x3a0302d  daddu       $a2, $sp, $zero (Delay Slot)
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 29) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x12B7D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x12B7D8u, 0x12BF10u, 0x12BF18u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x12BF18u;
    label_12bf18:
        // 0x12bf18: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf18u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bf1c: 0xc7a00020  lwc1        $f0, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf1cu; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 32)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bf20: 0x44820800  mtc1        $v0, $f1
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12bf24: 0xc7a2001c  lwc1        $f2, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf24u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[2] = f; } }
        // 0x12bf28: 0x46010002  mul.s       $f0, $f0, $f1
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
        // 0x12bf2c: 0x7bb10090  lq          $s1, 0x90($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf2cu; SET_GPR_VEC(ctx, 17, READ128(ADD32(GPR_U32(ctx, 29), 144))); }
        // 0x12bf30: 0x44800800  mtc1        $zero, $f1
        { uint32_t bits = GPR_U32(ctx, 0); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x12bf34: 0x7bb20080  lq          $s2, 0x80($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf34u; SET_GPR_VEC(ctx, 18, READ128(ADD32(GPR_U32(ctx, 29), 128))); }
        // 0x12bf38: 0x46020002  mul.s       $f0, $f0, $f2
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[2]);
        // 0x12bf3c: 0x7bb30070  lq          $s3, 0x70($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf3cu; SET_GPR_VEC(ctx, 19, READ128(ADD32(GPR_U32(ctx, 29), 112))); }
        // 0x12bf40: 0x7bb40060  lq          $s4, 0x60($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf40u; SET_GPR_VEC(ctx, 20, READ128(ADD32(GPR_U32(ctx, 29), 96))); }
        // 0x12bf44: 0xdfbf0050  ld          $ra, 0x50($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf44u; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 80))); }
        // 0x12bf48: 0x46000829  min.s       $f0, $f1, $f0
        ctx->f[0] = std::min(ctx->f[1], ctx->f[0]);
        // 0x12bf4c: 0xc7b600c0  lwc1        $f22, 0xC0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf4cu; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 192)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[22] = f; } }
        // 0x12bf50: 0xe6000008  swc1        $f0, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bf50u; { float f = ctx->f[0]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 8), bits); } }
        // 0x12bf54: 0xc7b500b8  lwc1        $f21, 0xB8($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf54u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 184)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[21] = f; } }
        // 0x12bf58: 0x7ba20040  lq          $v0, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf58u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x12bf5c: 0xc7a00024  lwc1        $f0, 0x24($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf5cu; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 36)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x12bf60: 0x700217c9  prot3w      $v0, $v0
        SET_GPR_VEC(ctx, 2, PS2_PROT3W(GPR_VEC(ctx, 2)));
        // 0x12bf64: 0x44821000  mtc1        $v0, $f2
        { uint32_t bits = GPR_U32(ctx, 2); std::memcpy(&ctx->f[2], &bits, sizeof(bits)); }
        // 0x12bf68: 0xc7a3001c  lwc1        $f3, 0x1C($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf68u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 28)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[3] = f; } }
        // 0x12bf6c: 0x46020002  mul.s       $f0, $f0, $f2
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[2]);
        // 0x12bf70: 0xc7b400b0  lwc1        $f20, 0xB0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf70u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 29), 176)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[20] = f; } }
        // 0x12bf74: 0x46030002  mul.s       $f0, $f0, $f3
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[3]);
        // 0x12bf78: 0x46000869  min.s       $f1, $f1, $f0
        ctx->f[1] = std::min(ctx->f[1], ctx->f[0]);
        // 0x12bf7c: 0xe601000c  swc1        $f1, 0xC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x12bf7cu; { float f = ctx->f[1]; uint32_t bits; std::memcpy(&bits, &f, sizeof(bits)); WRITE32(ADD32(GPR_U32(ctx, 16), 12), bits); } }
        // 0x12bf80: 0x7bb000a0  lq          $s0, 0xA0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x12bf80u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 160))); }
        // 0x12bf84: 0x3e00008  jr          $ra
        ctx->pc = 0x12BF84u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x12bf88: 0x27bd00d0  addiu       $sp, $sp, 0xD0 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 208));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x12BF84u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x12BF8Cu;
        // 0x12bf8c: 0x0  nop
        // NOP
        ctx->pc = 0x12bf90u;
    }

    // 0x167048: the engine's fromSPR destination chain (tags in the scratchpad) through constant-address DMA register stores, as one scratchpadDirectStart.
    // The recompiler's output (src/runner/sub_00167048_0x167048.cpp) with those stores replaced; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2SprEngine167048(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x1670bcu: goto label_1670bc;
            case 0x1671bcu: goto label_1671bc;
            case 0x1671e8u: goto label_1671e8;
            case 0x167250u: goto label_167250;
            case 0x1672a4u: goto label_1672a4;
            case 0x167354u: goto label_167354;
            case 0x1673c0u: goto label_1673c0;
            case 0x167610u: goto label_167610;
            case 0x16762cu: goto label_16762c;
            case 0x167670u: goto label_167670;
            case 0x1676b0u: goto label_1676b0;
            case 0x167784u: goto label_167784;
            case 0x1677a0u: goto label_1677a0;
            case 0x16782cu: goto label_16782c;
            case 0x1678e8u: goto label_1678e8;
            default: break;
        }

        ctx->pc = 0x167048u;

        // 0x167048: 0x27bdfd80  addiu       $sp, $sp, -0x280
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294966656));
        // 0x16704c: 0x3c020036  lui         $v0, 0x36
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)54 << 16));
        // 0x167050: 0x7fb10260  sq          $s1, 0x260($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167050u; WRITE128(ADD32(GPR_U32(ctx, 29), 608), GPR_VEC(ctx, 17)); }
        // 0x167054: 0x7fb20250  sq          $s2, 0x250($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167054u; WRITE128(ADD32(GPR_U32(ctx, 29), 592), GPR_VEC(ctx, 18)); }
        // 0x167058: 0x7fb50220  sq          $s5, 0x220($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167058u; WRITE128(ADD32(GPR_U32(ctx, 29), 544), GPR_VEC(ctx, 21)); }
        // 0x16705c: 0xa0902d  daddu       $s2, $a1, $zero
        SET_GPR_U64(ctx, 18, (uint64_t)GPR_U64(ctx, 5) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167060: 0x8c51400c  lw          $s1, 0x400C($v0)
        SET_GPR_S32(ctx, 17, (int32_t)FAST_READ32(0x36400Cu));
        // 0x167064: 0xc0a82d  daddu       $s5, $a2, $zero
        SET_GPR_U64(ctx, 21, (uint64_t)GPR_U64(ctx, 6) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167068: 0x7fb00270  sq          $s0, 0x270($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167068u; WRITE128(ADD32(GPR_U32(ctx, 29), 624), GPR_VEC(ctx, 16)); }
        // 0x16706c: 0x7fb30240  sq          $s3, 0x240($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16706cu; WRITE128(ADD32(GPR_U32(ctx, 29), 576), GPR_VEC(ctx, 19)); }
        // 0x167070: 0x26220360  addiu       $v0, $s1, 0x360
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 17), 864));
        // 0x167074: 0x7fb40230  sq          $s4, 0x230($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167074u; WRITE128(ADD32(GPR_U32(ctx, 29), 560), GPR_VEC(ctx, 20)); }
        // 0x167078: 0xffbf0210  sd          $ra, 0x210($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167078u; WRITE64(ADD32(GPR_U32(ctx, 29), 528), GPR_U64(ctx, 31)); }
        // 0x16707c: 0x8e230360  lw          $v1, 0x360($s1)
        { constexpr uint32_t ps2_gen_pc = 0x16707cu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 864))); }
        // 0x167080: 0x10620002  beq         $v1, $v0, . + 4 + (0x2 << 2)
        {
            const bool branch_taken_0x167080 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 2));
            // 0x167084: 0x802d  daddu       $s0, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 16, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x167080) {
                goto label_16708c;
            }
        }
        // 0x167088: 0x8c700008  lw          $s0, 0x8($v1)
        { constexpr uint32_t ps2_gen_pc = 0x167088u; SET_GPR_S32(ctx, 16, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 8))); }
    label_16708c:
        // 0x16708c: 0x86030060  lh          $v1, 0x60($s0)
        { constexpr uint32_t ps2_gen_pc = 0x16708cu; SET_GPR_S32(ctx, 3, (int16_t)READ16(ADD32(GPR_U32(ctx, 16), 96))); }
        // 0x167090: 0x2402ffff  addiu       $v0, $zero, -0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 4294967295));
        // 0x167094: 0x14620003  bne         $v1, $v0, . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x167094 = (GPR_U64(ctx, 3) != GPR_U64(ctx, 2));
            // 0x167098: 0x3c02002d  lui         $v0, 0x2D (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
            if (branch_taken_0x167094) {
                goto label_1670a4;
            }
        }
        // 0x16709c: 0x10000008  b           . + 4 + (0x8 << 2)
        {
            const bool branch_taken_0x16709c = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x1670a0: 0x26030020  addiu       $v1, $s0, 0x20 (Delay Slot)
            SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 16), 32));
            if (branch_taken_0x16709c) {
                goto label_1670c0;
            }
        }
    label_1670a4:
        // 0x1670a4: 0xde030068  ld          $v1, 0x68($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1670a4u; SET_GPR_U64(ctx, 3, READ64(ADD32(GPR_U32(ctx, 16), 104))); }
        // 0x1670a8: 0xdc457978  ld          $a1, 0x7978($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1670a8u; SET_GPR_U64(ctx, 5, READ64(ADD32(GPR_U32(ctx, 2), 31096))); }
        // 0x1670ac: 0x10650004  beq         $v1, $a1, . + 4 + (0x4 << 2)
        {
            const bool branch_taken_0x1670ac = (GPR_U64(ctx, 3) == GPR_U64(ctx, 5));
            // 0x1670b0: 0x26030070  addiu       $v1, $s0, 0x70 (Delay Slot)
            SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 16), 112));
            if (branch_taken_0x1670ac) {
                goto label_1670c0;
            }
        }
        // 0x1670b4: 0xc04f004  jal         func_13C010
        ctx->pc = 0x1670B4u;
        SET_GPR_U32(ctx, 31, 0x1670BCu);
        // 0x1670b8: 0x200202d  daddu       $a0, $s0, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x13C010u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x13C010u, 0x1670B4u, 0x1670BCu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1670BCu;
    label_1670bc:
        // 0x1670bc: 0x26030070  addiu       $v1, $s0, 0x70
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 16), 112));
    label_1670c0:
        // 0x1670c0: 0xd8640000  lqc2        $vf4, 0x0($v1)
        { constexpr uint32_t ps2_gen_pc = 0x1670c0u; ctx->vu0_vf[4] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 3), 0))); }
        // 0x1670c4: 0xfba40040  sqc2        $vf4, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1670c4u; WRITE128(ADD32(GPR_U32(ctx, 29), 64), _mm_castps_si128(ctx->vu0_vf[4])); }
        // 0x1670c8: 0x78620010  lq          $v0, 0x10($v1)
        { constexpr uint32_t ps2_gen_pc = 0x1670c8u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 3), 16))); }
        // 0x1670cc: 0x7fa20050  sq          $v0, 0x50($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1670ccu; WRITE128(ADD32(GPR_U32(ctx, 29), 80), GPR_VEC(ctx, 2)); }
        // 0x1670d0: 0xd8620020  lqc2        $vf2, 0x20($v1)
        { constexpr uint32_t ps2_gen_pc = 0x1670d0u; ctx->vu0_vf[2] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 3), 32))); }
        // 0x1670d4: 0xfba20060  sqc2        $vf2, 0x60($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1670d4u; WRITE128(ADD32(GPR_U32(ctx, 29), 96), _mm_castps_si128(ctx->vu0_vf[2])); }
        // 0x1670d8: 0xd8630030  lqc2        $vf3, 0x30($v1)
        { constexpr uint32_t ps2_gen_pc = 0x1670d8u; ctx->vu0_vf[3] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 3), 48))); }
        // 0x1670dc: 0xfba30070  sqc2        $vf3, 0x70($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1670dcu; WRITE128(ADD32(GPR_U32(ctx, 29), 112), _mm_castps_si128(ctx->vu0_vf[3])); }
        // 0x1670e0: 0xde030068  ld          $v1, 0x68($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1670e0u; SET_GPR_U64(ctx, 3, READ64(ADD32(GPR_U32(ctx, 16), 104))); }
        // 0x1670e4: 0xde0200f0  ld          $v0, 0xF0($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1670e4u; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 16), 240))); }
        // 0x1670e8: 0x43102b  sltu        $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 2) < (uint64_t)GPR_U64(ctx, 3)) ? 1 : 0);
        // 0x1670ec: 0x1040003e  beqz        $v0, . + 4 + (0x3E << 2)
        {
            const bool branch_taken_0x1670ec = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x1670f0: 0x3c02002d  lui         $v0, 0x2D (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
            if (branch_taken_0x1670ec) {
                goto label_1671e8;
            }
        }
        // 0x1670f4: 0x8c427ab4  lw          $v0, 0x7AB4($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1670f4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 31412))); }
        // 0x1670f8: 0x1040002b  beqz        $v0, . + 4 + (0x2B << 2)
        {
            const bool branch_taken_0x1670f8 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x1670fc: 0x3c02002d  lui         $v0, 0x2D (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
            if (branch_taken_0x1670f8) {
                goto label_1671a8;
            }
        }
        // 0x167100: 0x3c014180  lui         $at, 0x4180
        SET_GPR_S32(ctx, 1, (int32_t)((uint32_t)16768 << 16));
        // 0x167104: 0x44810800  mtc1        $at, $f1
        { uint32_t bits = GPR_U32(ctx, 1); std::memcpy(&ctx->f[1], &bits, sizeof(bits)); }
        // 0x167108: 0xc4407abc  lwc1        $f0, 0x7ABC($v0)
        { constexpr uint32_t ps2_gen_pc = 0x167108u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 2), 31420)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x16710c: 0xfba201a0  sqc2        $vf2, 0x1A0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16710cu; WRITE128(ADD32(GPR_U32(ctx, 29), 416), _mm_castps_si128(ctx->vu0_vf[2])); }
        // 0x167110: 0x46010002  mul.s       $f0, $f0, $f1
        ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
        // 0x167114: 0x44030000  mfc1        $v1, $f0
        { uint32_t bits; std::memcpy(&bits, &ctx->f[0], sizeof(bits)); SET_GPR_U32(ctx, 3, bits); }
        // 0x167118: 0x48a30800  qmtc2.ni    $v1, $vf1
        ctx->vu0_vf[1] = _mm_castsi128_ps(GPR_VEC(ctx, 3));
        // 0x16711c: 0x4be11058  vmulx.xyzw  $vf1, $vf2, $vf1x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[2], _mm_shuffle_ps(ctx->vu0_vf[1], ctx->vu0_vf[1], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167120: 0x4be308a8  vadd.xyzw   $vf2, $vf1, $vf3
        { __m128 res = PS2_VADD(ctx->vu0_vf[1], ctx->vu0_vf[3]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[2] = PS2_VBLEND(ctx->vu0_vf[2], res, _mm_castsi128_ps(mask)); }
        // 0x167124: 0xfba401b0  sqc2        $vf4, 0x1B0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167124u; WRITE128(ADD32(GPR_U32(ctx, 29), 432), _mm_castps_si128(ctx->vu0_vf[4])); }
        // 0x167128: 0x3c02002d  lui         $v0, 0x2D
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
        // 0x16712c: 0x3c03002e  lui         $v1, 0x2E
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)46 << 16));
        // 0x167130: 0xc4407ab8  lwc1        $f0, 0x7AB8($v0)
        { uint32_t bits = FAST_READ32(0x2D7AB8u); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; }
        // 0x167134: 0x8c62810c  lw          $v0, -0x7EF4($v1)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x2D810Cu));
        // 0x167138: 0x14400003  bnez        $v0, . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x167138 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x16713c: 0x46010002  mul.s       $f0, $f0, $f1 (Delay Slot)
            ctx->f[0] = FPU_MUL_S(ctx->f[0], ctx->f[1]);
            if (branch_taken_0x167138) {
                goto label_167148;
            }
        }
        // 0x167140: 0x46000007  neg.s       $f0, $f0
        ctx->f[0] = FPU_NEG_S(ctx->f[0]);
        // 0x167144: 0x0  nop
        // NOP
    label_167148:
        // 0x167148: 0x44060000  mfc1        $a2, $f0
        { uint32_t bits; std::memcpy(&bits, &ctx->f[0], sizeof(bits)); SET_GPR_U32(ctx, 6, bits); }
        // 0x16714c: 0x48a60800  qmtc2.ni    $a2, $vf1
        ctx->vu0_vf[1] = _mm_castsi128_ps(GPR_VEC(ctx, 6));
        // 0x167150: 0x4be12058  vmulx.xyzw  $vf1, $vf4, $vf1x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[4], _mm_shuffle_ps(ctx->vu0_vf[1], ctx->vu0_vf[1], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167154: 0x4be11868  vadd.xyzw   $vf1, $vf3, $vf1
        { __m128 res = PS2_VADD(ctx->vu0_vf[3], ctx->vu0_vf[1]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = PS2_VBLEND(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167158: 0x4a21033c  vmove.w     $vf1, $vf0
        { __m128i mask = _mm_set_epi32(-1, 0, 0, 0); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], ctx->vu0_vf[0], _mm_castsi128_ps(mask)); }
        // 0x16715c: 0xfba10070  sqc2        $vf1, 0x70($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16715cu; WRITE128(ADD32(GPR_U32(ctx, 29), 112), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x167160: 0x4a21086c  vsub.w      $vf1, $vf1, $vf1
        { __m128 res = PS2_VSUB(ctx->vu0_vf[1], ctx->vu0_vf[1]); __m128i mask = _mm_set_epi32(-1, 0, 0, 0); ctx->vu0_vf[1] = PS2_VBLEND(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167164: 0x4be1106c  vsub.xyzw   $vf1, $vf2, $vf1
        { __m128 res = PS2_VSUB(ctx->vu0_vf[2], ctx->vu0_vf[1]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = PS2_VBLEND(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167168: 0x4be108ea  vmul.xyzw   $vf3, $vf1, $vf1
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], ctx->vu0_vf[1]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[3] = PS2_VBLEND(ctx->vu0_vf[3], res, _mm_castsi128_ps(mask)); }
        // 0x16716c: 0x4b031881  vaddy.x     $vf2, $vf3, $vf3y
        { __m128 res = PS2_VADD(ctx->vu0_vf[3], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(1,1,1,1))); __m128i mask = _mm_set_epi32(0, 0, 0, -1); ctx->vu0_vf[2] = _mm_blendv_ps(ctx->vu0_vf[2], res, _mm_castsi128_ps(mask)); }
        // 0x167170: 0x4b031082  vaddz.x     $vf2, $vf2, $vf3z
        { __m128 res = PS2_VADD(ctx->vu0_vf[2], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(2,2,2,2))); __m128i mask = _mm_set_epi32(0, 0, 0, -1); ctx->vu0_vf[2] = _mm_blendv_ps(ctx->vu0_vf[2], res, _mm_castsi128_ps(mask)); }
        // 0x167174: 0x4a6203be  vrsqrt      $Q, $vf0w, $vf2x
        { float fs = _mm_cvtss_f32(_mm_shuffle_ps(ctx->vu0_vf[0], ctx->vu0_vf[0], _MM_SHUFFLE(0,0,0,3))); float ft = _mm_cvtss_f32(_mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); ctx->vu0_q = ps2VuRsqrt(ctx->vu0_status, fs, ft); }
        // 0x167178: 0x4a0003bf  vwaitq
        ctx->pc = 0x167178u;
        // VWAITQ (Q already resolved in this runtime)
        // 0x16717c: 0x4bc0085c  vmulq.xyz   $vf1, $vf1, $Q
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_set1_ps(ctx->vu0_q)); __m128i mask = _mm_set_epi32(0, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167180: 0x4a0002ff  vnop
        // NOP operation, no action needed for VU0
        // 0x167184: 0x4a0002ff  vnop
        // NOP operation, no action needed for VU0
        // 0x167188: 0xdba30050  lqc2        $vf3, 0x50($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167188u; ctx->vu0_vf[3] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 80))); }
        // 0x16718c: 0x4bc11afe  vopmula.xyz $ACC, $vf3, $vf1
        { __m128 fs_yzx = _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(3,0,2,1)); __m128 ft_zxy = _mm_shuffle_ps(ctx->vu0_vf[1], ctx->vu0_vf[1], _MM_SHUFFLE(3,1,0,2)); __m128 res = PS2_VMUL(fs_yzx, ft_zxy); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(0, -1, -1, -1))); }
        // 0x167190: 0xfba10060  sqc2        $vf1, 0x60($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167190u; WRITE128(ADD32(GPR_U32(ctx, 29), 96), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x167194: 0x4bc308ee  vopmsub.xyz $vf3, $vf1, $vf3
        { __m128 fs_yzx = _mm_shuffle_ps(ctx->vu0_vf[1], ctx->vu0_vf[1], _MM_SHUFFLE(3,0,2,1)); __m128 ft_zxy = _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(3,1,0,2)); __m128 mul_res = PS2_VMUL(fs_yzx, ft_zxy); __m128 res = PS2_VSUB(ctx->vu0_acc, mul_res); __m128i mask = _mm_set_epi32(0, -1, -1, -1); ctx->vu0_vf[3] = _mm_blendv_ps(ctx->vu0_vf[3], res, _mm_castsi128_ps(mask)); }
        // 0x167198: 0xfba10080  sqc2        $vf1, 0x80($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167198u; WRITE128(ADD32(GPR_U32(ctx, 29), 128), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x16719c: 0x4a2318ec  vsub.w      $vf3, $vf3, $vf3
        { __m128 res = PS2_VSUB(ctx->vu0_vf[3], ctx->vu0_vf[3]); __m128i mask = _mm_set_epi32(-1, 0, 0, 0); ctx->vu0_vf[3] = PS2_VBLEND(ctx->vu0_vf[3], res, _mm_castsi128_ps(mask)); }
        // 0x1671a0: 0xfba30040  sqc2        $vf3, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1671a0u; WRITE128(ADD32(GPR_U32(ctx, 29), 64), _mm_castps_si128(ctx->vu0_vf[3])); }
        // 0x1671a4: 0x0  nop
        // NOP
    label_1671a8:
        // 0x1671a8: 0xde020068  ld          $v0, 0x68($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1671a8u; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 16), 104))); }
        // 0x1671ac: 0x27a40090  addiu       $a0, $sp, 0x90
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 29), 144));
        // 0x1671b0: 0x27a50040  addiu       $a1, $sp, 0x40
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 29), 64));
        // 0x1671b4: 0xc063224  jal         func_18C890
        ctx->pc = 0x1671B4u;
        SET_GPR_U32(ctx, 31, 0x1671BCu);
        ctx->pc = 0x1671B8u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x1671B4u;
        // 0x1671b8: 0xfe0200f0  sd          $v0, 0xF0($s0) (Delay Slot)
        WRITE64(ADD32(GPR_U32(ctx, 16), 240), GPR_U64(ctx, 2));
        ctx->in_delay_slot = false;
        ctx->pc = 0x18C890u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x18C890u, 0x1671B4u, 0x1671BCu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1671BCu;
    label_1671bc:
        // 0x1671bc: 0x7ba20090  lq          $v0, 0x90($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1671bcu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 144))); }
        // 0x1671c0: 0x200202d  daddu       $a0, $s0, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        // 0x1671c4: 0x24050001  addiu       $a1, $zero, 0x1
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x1671c8: 0x7e0200b0  sq          $v0, 0xB0($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1671c8u; WRITE128(ADD32(GPR_U32(ctx, 16), 176), GPR_VEC(ctx, 2)); }
        // 0x1671cc: 0x7ba200a0  lq          $v0, 0xA0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1671ccu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 160))); }
        // 0x1671d0: 0x7e0200c0  sq          $v0, 0xC0($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1671d0u; WRITE128(ADD32(GPR_U32(ctx, 16), 192), GPR_VEC(ctx, 2)); }
        // 0x1671d4: 0x7ba200b0  lq          $v0, 0xB0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1671d4u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 176))); }
        // 0x1671d8: 0x7e0200d0  sq          $v0, 0xD0($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1671d8u; WRITE128(ADD32(GPR_U32(ctx, 16), 208), GPR_VEC(ctx, 2)); }
        // 0x1671dc: 0x7ba200c0  lq          $v0, 0xC0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1671dcu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 192))); }
        // 0x1671e0: 0xc09ff62  jal         func_27FD88
        ctx->pc = 0x1671E0u;
        SET_GPR_U32(ctx, 31, 0x1671E8u);
        ctx->pc = 0x1671E4u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x1671E0u;
        // 0x1671e4: 0x7e0200e0  sq          $v0, 0xE0($s0) (Delay Slot)
        WRITE128(ADD32(GPR_U32(ctx, 16), 224), GPR_VEC(ctx, 2));
        ctx->in_delay_slot = false;
        ctx->pc = 0x27FD88u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x27FD88u, 0x1671E0u, 0x1671E8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1671E8u;
    label_1671e8:
        // 0x1671e8: 0x7a0200b0  lq          $v0, 0xB0($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1671e8u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 16), 176))); }
        // 0x1671ec: 0x260300b0  addiu       $v1, $s0, 0xB0
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 16), 176));
        // 0x1671f0: 0xde5400c0  ld          $s4, 0xC0($s2)
        { constexpr uint32_t ps2_gen_pc = 0x1671f0u; SET_GPR_U64(ctx, 20, READ64(ADD32(GPR_U32(ctx, 18), 192))); }
        // 0x1671f4: 0x7fa20000  sq          $v0, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1671f4u; WRITE128(ADD32(GPR_U32(ctx, 29), 0), GPR_VEC(ctx, 2)); }
        // 0x1671f8: 0x78620010  lq          $v0, 0x10($v1)
        { constexpr uint32_t ps2_gen_pc = 0x1671f8u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 3), 16))); }
        // 0x1671fc: 0x7fa20010  sq          $v0, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1671fcu; WRITE128(ADD32(GPR_U32(ctx, 29), 16), GPR_VEC(ctx, 2)); }
        // 0x167200: 0x78620020  lq          $v0, 0x20($v1)
        { constexpr uint32_t ps2_gen_pc = 0x167200u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 3), 32))); }
        // 0x167204: 0x7fa20020  sq          $v0, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167204u; WRITE128(ADD32(GPR_U32(ctx, 29), 32), GPR_VEC(ctx, 2)); }
        // 0x167208: 0x78620030  lq          $v0, 0x30($v1)
        { constexpr uint32_t ps2_gen_pc = 0x167208u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 3), 48))); }
        // 0x16720c: 0x7fa20030  sq          $v0, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16720cu; WRITE128(ADD32(GPR_U32(ctx, 29), 48), GPR_VEC(ctx, 2)); }
        // 0x167210: 0x34028000  ori         $v0, $zero, 0x8000
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 0) | (uint64_t)(uint16_t)32768);
        // 0x167214: 0x2117c  dsll32      $v0, $v0, 5
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) << (32 + 5));
        // 0x167218: 0x2821024  and         $v0, $s4, $v0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 20) & GPR_U64(ctx, 2));
        // 0x16721c: 0x10400016  beqz        $v0, . + 4 + (0x16 << 2)
        {
            const bool branch_taken_0x16721c = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x167220: 0x2402ffff  addiu       $v0, $zero, -0x1 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 4294967295));
            if (branch_taken_0x16721c) {
                goto label_167278;
            }
        }
        // 0x167224: 0x86430060  lh          $v1, 0x60($s2)
        { constexpr uint32_t ps2_gen_pc = 0x167224u; SET_GPR_S32(ctx, 3, (int16_t)READ16(ADD32(GPR_U32(ctx, 18), 96))); }
        // 0x167228: 0x14620003  bne         $v1, $v0, . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x167228 = (GPR_U64(ctx, 3) != GPR_U64(ctx, 2));
            // 0x16722c: 0x3c02002d  lui         $v0, 0x2D (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
            if (branch_taken_0x167228) {
                goto label_167238;
            }
        }
        // 0x167230: 0x10000008  b           . + 4 + (0x8 << 2)
        {
            const bool branch_taken_0x167230 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x167234: 0x26430020  addiu       $v1, $s2, 0x20 (Delay Slot)
            SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 18), 32));
            if (branch_taken_0x167230) {
                goto label_167254;
            }
        }
    label_167238:
        // 0x167238: 0xde430068  ld          $v1, 0x68($s2)
        { constexpr uint32_t ps2_gen_pc = 0x167238u; SET_GPR_U64(ctx, 3, READ64(ADD32(GPR_U32(ctx, 18), 104))); }
        // 0x16723c: 0xdc457978  ld          $a1, 0x7978($v0)
        { constexpr uint32_t ps2_gen_pc = 0x16723cu; SET_GPR_U64(ctx, 5, READ64(ADD32(GPR_U32(ctx, 2), 31096))); }
        // 0x167240: 0x10650004  beq         $v1, $a1, . + 4 + (0x4 << 2)
        {
            const bool branch_taken_0x167240 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 5));
            // 0x167244: 0x26430070  addiu       $v1, $s2, 0x70 (Delay Slot)
            SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 18), 112));
            if (branch_taken_0x167240) {
                goto label_167254;
            }
        }
        // 0x167248: 0xc04f004  jal         func_13C010
        ctx->pc = 0x167248u;
        SET_GPR_U32(ctx, 31, 0x167250u);
        // 0x16724c: 0x240202d  daddu       $a0, $s2, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x13C010u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x13C010u, 0x167248u, 0x167250u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x167250u;
    label_167250:
        // 0x167250: 0x26430070  addiu       $v1, $s2, 0x70
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 18), 112));
    label_167254:
        // 0x167254: 0x78620000  lq          $v0, 0x0($v1)
        { constexpr uint32_t ps2_gen_pc = 0x167254u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 3), 0))); }
        // 0x167258: 0x7fa200d0  sq          $v0, 0xD0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167258u; WRITE128(ADD32(GPR_U32(ctx, 29), 208), GPR_VEC(ctx, 2)); }
        // 0x16725c: 0x78620010  lq          $v0, 0x10($v1)
        { constexpr uint32_t ps2_gen_pc = 0x16725cu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 3), 16))); }
        // 0x167260: 0x7fa200e0  sq          $v0, 0xE0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167260u; WRITE128(ADD32(GPR_U32(ctx, 29), 224), GPR_VEC(ctx, 2)); }
        // 0x167264: 0x78620020  lq          $v0, 0x20($v1)
        { constexpr uint32_t ps2_gen_pc = 0x167264u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 3), 32))); }
        // 0x167268: 0x7fa200f0  sq          $v0, 0xF0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167268u; WRITE128(ADD32(GPR_U32(ctx, 29), 240), GPR_VEC(ctx, 2)); }
        // 0x16726c: 0x78620030  lq          $v0, 0x30($v1)
        { constexpr uint32_t ps2_gen_pc = 0x16726cu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 3), 48))); }
        // 0x167270: 0x1000003f  b           . + 4 + (0x3F << 2)
        {
            const bool branch_taken_0x167270 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x167274u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x167270u;
            // 0x167274: 0x7fa20100  sq          $v0, 0x100($sp) (Delay Slot)
            WRITE128(ADD32(GPR_U32(ctx, 29), 256), GPR_VEC(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x167270) {
                goto label_167370;
            }
        }
    label_167278:
        // 0x167278: 0x86430060  lh          $v1, 0x60($s2)
        { constexpr uint32_t ps2_gen_pc = 0x167278u; SET_GPR_S32(ctx, 3, (int16_t)READ16(ADD32(GPR_U32(ctx, 18), 96))); }
        // 0x16727c: 0x14620003  bne         $v1, $v0, . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x16727c = (GPR_U64(ctx, 3) != GPR_U64(ctx, 2));
            // 0x167280: 0x3c02002d  lui         $v0, 0x2D (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
            if (branch_taken_0x16727c) {
                goto label_16728c;
            }
        }
        // 0x167284: 0x10000008  b           . + 4 + (0x8 << 2)
        {
            const bool branch_taken_0x167284 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x167288: 0x26420020  addiu       $v0, $s2, 0x20 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 18), 32));
            if (branch_taken_0x167284) {
                goto label_1672a8;
            }
        }
    label_16728c:
        // 0x16728c: 0xde430068  ld          $v1, 0x68($s2)
        { constexpr uint32_t ps2_gen_pc = 0x16728cu; SET_GPR_U64(ctx, 3, READ64(ADD32(GPR_U32(ctx, 18), 104))); }
        // 0x167290: 0xdc457978  ld          $a1, 0x7978($v0)
        { constexpr uint32_t ps2_gen_pc = 0x167290u; SET_GPR_U64(ctx, 5, READ64(ADD32(GPR_U32(ctx, 2), 31096))); }
        // 0x167294: 0x10650004  beq         $v1, $a1, . + 4 + (0x4 << 2)
        {
            const bool branch_taken_0x167294 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 5));
            // 0x167298: 0x26420070  addiu       $v0, $s2, 0x70 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 18), 112));
            if (branch_taken_0x167294) {
                goto label_1672a8;
            }
        }
        // 0x16729c: 0xc04f004  jal         func_13C010
        ctx->pc = 0x16729Cu;
        SET_GPR_U32(ctx, 31, 0x1672A4u);
        // 0x1672a0: 0x240202d  daddu       $a0, $s2, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x13C010u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x13C010u, 0x16729Cu, 0x1672A4u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1672A4u;
    label_1672a4:
        // 0x1672a4: 0x26420070  addiu       $v0, $s2, 0x70
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 18), 112));
    label_1672a8:
        // 0x1672a8: 0xdba60000  lqc2        $vf6, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1672a8u; ctx->vu0_vf[6] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x1672ac: 0xdba70010  lqc2        $vf7, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1672acu; ctx->vu0_vf[7] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 16))); }
        // 0x1672b0: 0xdba80020  lqc2        $vf8, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1672b0u; ctx->vu0_vf[8] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x1672b4: 0xdba40030  lqc2        $vf4, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1672b4u; ctx->vu0_vf[4] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 48))); }
        // 0x1672b8: 0xd8410000  lqc2        $vf1, 0x0($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1672b8u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 2), 0))); }
        // 0x1672bc: 0xd8450030  lqc2        $vf5, 0x30($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1672bcu; ctx->vu0_vf[5] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 2), 48))); }
        // 0x1672c0: 0xd8420010  lqc2        $vf2, 0x10($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1672c0u; ctx->vu0_vf[2] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 2), 16))); }
        // 0x1672c4: 0xd8430020  lqc2        $vf3, 0x20($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1672c4u; ctx->vu0_vf[3] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 2), 32))); }
        // 0x1672c8: 0x4be131bc  vmulax.xyzw $ACC, $vf6, $vf1x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[6], _mm_shuffle_ps(ctx->vu0_vf[1], ctx->vu0_vf[1], _MM_SHUFFLE(0,0,0,0))); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x1672cc: 0x4be138bd  vmadday.xyzw $ACC, $vf7, $vf1y
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[7], _mm_shuffle_ps(ctx->vu0_vf[1], ctx->vu0_vf[1], _MM_SHUFFLE(1,1,1,1))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x1672d0: 0x4be140be  vmaddaz.xyzw $ACC, $vf8, $vf1z
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[8], _mm_shuffle_ps(ctx->vu0_vf[1], ctx->vu0_vf[1], _MM_SHUFFLE(2,2,2,2))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x1672d4: 0x4be1204b  vmaddw.xyzw $vf1, $vf4, $vf1w
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[4], _mm_shuffle_ps(ctx->vu0_vf[1], ctx->vu0_vf[1], _MM_SHUFFLE(3,3,3,3))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x1672d8: 0x4be231bc  vmulax.xyzw $ACC, $vf6, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[6], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x1672dc: 0xfba10150  sqc2        $vf1, 0x150($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1672dcu; WRITE128(ADD32(GPR_U32(ctx, 29), 336), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x1672e0: 0x4be238bd  vmadday.xyzw $ACC, $vf7, $vf2y
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[7], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(1,1,1,1))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x1672e4: 0x4be240be  vmaddaz.xyzw $ACC, $vf8, $vf2z
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[8], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(2,2,2,2))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x1672e8: 0x4be2208b  vmaddw.xyzw $vf2, $vf4, $vf2w
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[4], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(3,3,3,3))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[2] = _mm_blendv_ps(ctx->vu0_vf[2], res, _mm_castsi128_ps(mask)); }
        // 0x1672ec: 0x4be331bc  vmulax.xyzw $ACC, $vf6, $vf3x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[6], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(0,0,0,0))); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x1672f0: 0xfba20160  sqc2        $vf2, 0x160($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1672f0u; WRITE128(ADD32(GPR_U32(ctx, 29), 352), _mm_castps_si128(ctx->vu0_vf[2])); }
        // 0x1672f4: 0x4be338bd  vmadday.xyzw $ACC, $vf7, $vf3y
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[7], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(1,1,1,1))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x1672f8: 0x4be340be  vmaddaz.xyzw $ACC, $vf8, $vf3z
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[8], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(2,2,2,2))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x1672fc: 0x4be320cb  vmaddw.xyzw $vf3, $vf4, $vf3w
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[4], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(3,3,3,3))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[3] = _mm_blendv_ps(ctx->vu0_vf[3], res, _mm_castsi128_ps(mask)); }
        // 0x167300: 0x4be531bc  vmulax.xyzw $ACC, $vf6, $vf5x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[6], _mm_shuffle_ps(ctx->vu0_vf[5], ctx->vu0_vf[5], _MM_SHUFFLE(0,0,0,0))); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x167304: 0xfba30170  sqc2        $vf3, 0x170($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167304u; WRITE128(ADD32(GPR_U32(ctx, 29), 368), _mm_castps_si128(ctx->vu0_vf[3])); }
        // 0x167308: 0x4be538bd  vmadday.xyzw $ACC, $vf7, $vf5y
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[7], _mm_shuffle_ps(ctx->vu0_vf[5], ctx->vu0_vf[5], _MM_SHUFFLE(1,1,1,1))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x16730c: 0x4be540be  vmaddaz.xyzw $ACC, $vf8, $vf5z
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[8], _mm_shuffle_ps(ctx->vu0_vf[5], ctx->vu0_vf[5], _MM_SHUFFLE(2,2,2,2))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x167310: 0x4be5210b  vmaddw.xyzw $vf4, $vf4, $vf5w
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[4], _mm_shuffle_ps(ctx->vu0_vf[5], ctx->vu0_vf[5], _MM_SHUFFLE(3,3,3,3))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[4] = _mm_blendv_ps(ctx->vu0_vf[4], res, _mm_castsi128_ps(mask)); }
        // 0x167314: 0xfba40180  sqc2        $vf4, 0x180($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167314u; WRITE128(ADD32(GPR_U32(ctx, 29), 384), _mm_castps_si128(ctx->vu0_vf[4])); }
        // 0x167318: 0xfba10110  sqc2        $vf1, 0x110($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167318u; WRITE128(ADD32(GPR_U32(ctx, 29), 272), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x16731c: 0x34028300  ori         $v0, $zero, 0x8300
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 0) | (uint64_t)(uint16_t)33536);
        // 0x167320: 0x213fc  dsll32      $v0, $v0, 15
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) << (32 + 15));
        // 0x167324: 0xfba100d0  sqc2        $vf1, 0xD0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167324u; WRITE128(ADD32(GPR_U32(ctx, 29), 208), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x167328: 0x2821024  and         $v0, $s4, $v0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 20) & GPR_U64(ctx, 2));
        // 0x16732c: 0xfba200e0  sqc2        $vf2, 0xE0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16732cu; WRITE128(ADD32(GPR_U32(ctx, 29), 224), _mm_castps_si128(ctx->vu0_vf[2])); }
        // 0x167330: 0xfba300f0  sqc2        $vf3, 0xF0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167330u; WRITE128(ADD32(GPR_U32(ctx, 29), 240), _mm_castps_si128(ctx->vu0_vf[3])); }
        // 0x167334: 0xfba40100  sqc2        $vf4, 0x100($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167334u; WRITE128(ADD32(GPR_U32(ctx, 29), 256), _mm_castps_si128(ctx->vu0_vf[4])); }
        // 0x167338: 0xfba20120  sqc2        $vf2, 0x120($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167338u; WRITE128(ADD32(GPR_U32(ctx, 29), 288), _mm_castps_si128(ctx->vu0_vf[2])); }
        // 0x16733c: 0xfba30130  sqc2        $vf3, 0x130($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16733cu; WRITE128(ADD32(GPR_U32(ctx, 29), 304), _mm_castps_si128(ctx->vu0_vf[3])); }
        // 0x167340: 0x1040000b  beqz        $v0, . + 4 + (0xB << 2)
        {
            const bool branch_taken_0x167340 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            ctx->pc = 0x167344u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x167340u;
            // 0x167344: 0xfba40140  sqc2        $vf4, 0x140($sp) (Delay Slot)
            WRITE128(ADD32(GPR_U32(ctx, 29), 320), _mm_castps_si128(ctx->vu0_vf[4]));
            ctx->in_delay_slot = false;
            if (branch_taken_0x167340) {
                goto label_167370;
            }
        }
        // 0x167348: 0x27a400d0  addiu       $a0, $sp, 0xD0
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 29), 208));
        // 0x16734c: 0xc0595fa  jal         func_1657E8
        ctx->pc = 0x16734Cu;
        SET_GPR_U32(ctx, 31, 0x167354u);
        // 0x167350: 0x280282d  daddu       $a1, $s4, $zero (Delay Slot)
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 20) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x1657E8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x1657E8u, 0x16734Cu, 0x167354u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x167354u;
    label_167354:
        // 0x167354: 0x34028000  ori         $v0, $zero, 0x8000
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 0) | (uint64_t)(uint16_t)32768);
        // 0x167358: 0x213fc  dsll32      $v0, $v0, 15
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) << (32 + 15));
        // 0x16735c: 0x2821024  and         $v0, $s4, $v0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 20) & GPR_U64(ctx, 2));
        // 0x167360: 0x50400005  beql        $v0, $zero, . + 4 + (0x5 << 2)
        {
            const bool branch_taken_0x167360 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            if (branch_taken_0x167360) {
                ctx->pc = 0x167364u;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x167360u;
                // 0x167364: 0x8e420018  lw          $v0, 0x18($s2) (Delay Slot)
                SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 24)));
                ctx->in_delay_slot = false;
                goto label_167378;
            }
        }
        // 0x167368: 0x4be1033c  vmove.xyzw  $vf1, $vf0
        { __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], ctx->vu0_vf[0], _mm_castsi128_ps(mask)); }
        // 0x16736c: 0xfba10100  sqc2        $vf1, 0x100($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16736cu; WRITE128(ADD32(GPR_U32(ctx, 29), 256), _mm_castps_si128(ctx->vu0_vf[1])); }
    label_167370:
        // 0x167370: 0x8e420018  lw          $v0, 0x18($s2)
        { constexpr uint32_t ps2_gen_pc = 0x167370u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 24))); }
        // 0x167374: 0x0  nop
        // NOP
    label_167378:
        // 0x167378: 0x3c050036  lui         $a1, 0x36
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)54 << 16));
        // 0x16737c: 0x3c030036  lui         $v1, 0x36
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)54 << 16));
        // 0x167380: 0x8ca44014  lw          $a0, 0x4014($a1)
        SET_GPR_S32(ctx, 4, (int32_t)FAST_READ32(0x364014u));
        // 0x167384: 0x8c490104  lw          $t1, 0x104($v0)
        { constexpr uint32_t ps2_gen_pc = 0x167384u; SET_GPR_S32(ctx, 9, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 260))); }
        // 0x167388: 0x262603b8  addiu       $a2, $s1, 0x3B8
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 17), 952));
        // 0x16738c: 0x8c624018  lw          $v0, 0x4018($v1)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x364018u));
        // 0x167390: 0x382d  daddu       $a3, $zero, $zero
        SET_GPR_U64(ctx, 7, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167394: 0x24830014  addiu       $v1, $a0, 0x14
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 4), 20));
        // 0x167398: 0x95280088  lhu         $t0, 0x88($t1)
        { constexpr uint32_t ps2_gen_pc = 0x167398u; SET_GPR_ZE32(ctx, 8, (uint16_t)READ16(ADD32(GPR_U32(ctx, 9), 136))); }
        // 0x16739c: 0x449821  addu        $s3, $v0, $a0
        SET_GPR_S32(ctx, 19, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 4)));
        // 0x1673a0: 0x952a0060  lhu         $t2, 0x60($t1)
        { constexpr uint32_t ps2_gen_pc = 0x1673a0u; SET_GPR_ZE32(ctx, 10, (uint16_t)READ16(ADD32(GPR_U32(ctx, 9), 96))); }
        // 0x1673a4: 0xaca34014  sw          $v1, 0x4014($a1)
        do { uint32_t _value = static_cast<uint32_t>(GPR_U32(ctx, 3)); ps2TraceGuestWrite(rdram, 0x364014u, 4u, _value, 0u, "WRITE32", ctx); FAST_WRITE32(0x364014u, _value); } while (0);
        // 0x1673a8: 0xae660000  sw          $a2, 0x0($s3)
        { constexpr uint32_t ps2_gen_pc = 0x1673a8u; WRITE32(ADD32(GPR_U32(ctx, 19), 0), GPR_U32(ctx, 6)); }
        // 0x1673ac: 0x1100000b  beqz        $t0, . + 4 + (0xB << 2)
        {
            const bool branch_taken_0x1673ac = (GPR_U64(ctx, 8) == GPR_U64(ctx, 0));
            ctx->pc = 0x1673B0u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x1673ACu;
            // 0x1673b0: 0xae720010  sw          $s2, 0x10($s3) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 19), 16), GPR_U32(ctx, 18));
            ctx->in_delay_slot = false;
            if (branch_taken_0x1673ac) {
                goto label_1673dc;
            }
        }
        // 0x1673b4: 0x100182d  daddu       $v1, $t0, $zero
        SET_GPR_U64(ctx, 3, (uint64_t)GPR_U64(ctx, 8) + (uint64_t)GPR_U64(ctx, 0));
        // 0x1673b8: 0x71080  sll         $v0, $a3, 2
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 7), 2));
        // 0x1673bc: 0x0  nop
        // NOP
    label_1673c0:
        // 0x1673c0: 0x1221021  addu        $v0, $t1, $v0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 9), GPR_U32(ctx, 2)));
        // 0x1673c4: 0x24e70001  addiu       $a3, $a3, 0x1
        SET_GPR_S32(ctx, 7, (int32_t)ADD32(GPR_U32(ctx, 7), 1));
        // 0x1673c8: 0xac400068  sw          $zero, 0x68($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1673c8u; WRITE32(ADD32(GPR_U32(ctx, 2), 104), GPR_U32(ctx, 0)); }
        // 0x1673cc: 0xe3102b  sltu        $v0, $a3, $v1
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 7) < (uint64_t)GPR_U64(ctx, 3)) ? 1 : 0);
        // 0x1673d0: 0x0  nop
        // NOP
        // 0x1673d4: 0x1440fffa  bnez        $v0, . + 4 + (-0x6 << 2)
        {
            const bool branch_taken_0x1673d4 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x1673d8: 0x71080  sll         $v0, $a3, 2 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 7), 2));
            if (branch_taken_0x1673d4) {
                ctx->pc = 0x1673C0u;
                if (runtime->eeCheckpointDue(7u)) {
                    return;
                }
                goto label_1673c0;
            }
        }
    label_1673dc:
        // 0x1673dc: 0x9523008a  lhu         $v1, 0x8A($t1)
        { constexpr uint32_t ps2_gen_pc = 0x1673dcu; SET_GPR_ZE32(ctx, 3, (uint16_t)READ16(ADD32(GPR_U32(ctx, 9), 138))); }
        // 0x1673e0: 0x25240068  addiu       $a0, $t1, 0x68
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 9), 104));
        // 0x1673e4: 0x24050001  addiu       $a1, $zero, 0x1
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x1673e8: 0x8d26008c  lw          $a2, 0x8C($t1)
        { constexpr uint32_t ps2_gen_pc = 0x1673e8u; SET_GPR_S32(ctx, 6, (int32_t)READ32(ADD32(GPR_U32(ctx, 9), 140))); }
        // 0x1673ec: 0x31142  srl         $v0, $v1, 5
        SET_GPR_S32(ctx, 2, (int32_t)SRL32(GPR_U32(ctx, 3), 5));
        // 0x1673f0: 0x21080  sll         $v0, $v0, 2
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 2));
        // 0x1673f4: 0x3063001f  andi        $v1, $v1, 0x1F
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) & (uint64_t)(uint16_t)31);
        // 0x1673f8: 0x822021  addu        $a0, $a0, $v0
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 2)));
        // 0x1673fc: 0x652804  sllv        $a1, $a1, $v1
        SET_GPR_S32(ctx, 5, (int32_t)SLL32(GPR_U32(ctx, 5), GPR_U32(ctx, 3) & 0x1F));
        // 0x167400: 0x8c820000  lw          $v0, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167400u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 0))); }
        // 0x167404: 0x451025  or          $v0, $v0, $a1
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | GPR_U64(ctx, 5));
        // 0x167408: 0x10c00011  beqz        $a2, . + 4 + (0x11 << 2)
        {
            const bool branch_taken_0x167408 = (GPR_U64(ctx, 6) == GPR_U64(ctx, 0));
            ctx->pc = 0x16740Cu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x167408u;
            // 0x16740c: 0xac820000  sw          $v0, 0x0($a0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 4), 0), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x167408) {
                goto label_167450;
            }
        }
        // 0x167410: 0x94c20028  lhu         $v0, 0x28($a2)
        { constexpr uint32_t ps2_gen_pc = 0x167410u; SET_GPR_ZE32(ctx, 2, (uint16_t)READ16(ADD32(GPR_U32(ctx, 6), 40))); }
        // 0x167414: 0x30420002  andi        $v0, $v0, 0x2
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)2);
        // 0x167418: 0x1040000e  beqz        $v0, . + 4 + (0xE << 2)
        {
            const bool branch_taken_0x167418 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x16741c: 0x3c0d0036  lui         $t5, 0x36 (Delay Slot)
            SET_GPR_S32(ctx, 13, (int32_t)((uint32_t)54 << 16));
            if (branch_taken_0x167418) {
                goto label_167454;
            }
        }
        // 0x167420: 0x94c20004  lhu         $v0, 0x4($a2)
        { constexpr uint32_t ps2_gen_pc = 0x167420u; SET_GPR_ZE32(ctx, 2, (uint16_t)READ16(ADD32(GPR_U32(ctx, 6), 4))); }
        // 0x167424: 0x30420004  andi        $v0, $v0, 0x4
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)4);
        // 0x167428: 0x1040000a  beqz        $v0, . + 4 + (0xA << 2)
        {
            const bool branch_taken_0x167428 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x16742c: 0x3c020036  lui         $v0, 0x36 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)54 << 16));
            if (branch_taken_0x167428) {
                goto label_167454;
            }
        }
        // 0x167430: 0x8c442c54  lw          $a0, 0x2C54($v0)
        { constexpr uint32_t ps2_gen_pc = 0x167430u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 11348))); }
        // 0x167434: 0x8c8300d8  lw          $v1, 0xD8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167434u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 216))); }
        // 0x167438: 0x31080  sll         $v0, $v1, 2
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 3), 2));
        // 0x16743c: 0x821021  addu        $v0, $a0, $v0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 2)));
        // 0x167440: 0x24630001  addiu       $v1, $v1, 0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 3), 1));
        // 0x167444: 0xac4600dc  sw          $a2, 0xDC($v0)
        { constexpr uint32_t ps2_gen_pc = 0x167444u; WRITE32(ADD32(GPR_U32(ctx, 2), 220), GPR_U32(ctx, 6)); }
        // 0x167448: 0xac8300d8  sw          $v1, 0xD8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167448u; WRITE32(ADD32(GPR_U32(ctx, 4), 216), GPR_U32(ctx, 3)); }
        // 0x16744c: 0x0  nop
        // NOP
    label_167450:
        // 0x167450: 0x3c0d0036  lui         $t5, 0x36
        SET_GPR_S32(ctx, 13, (int32_t)((uint32_t)54 << 16));
    label_167454:
        // 0x167454: 0x25420002  addiu       $v0, $t2, 0x2
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 10), 2));
        // 0x167458: 0x8da44008  lw          $a0, 0x4008($t5)
        { constexpr uint32_t ps2_gen_pc = 0x167458u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 13), 16392))); }
        // 0x16745c: 0x21180  sll         $v0, $v0, 6
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 6));
        // 0x167460: 0x8c830008  lw          $v1, 0x8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167460u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 8))); }
        // 0x167464: 0x622823  subu        $a1, $v1, $v0
        SET_GPR_S32(ctx, 5, (int32_t)SUB32(GPR_U32(ctx, 3), GPR_U32(ctx, 2)));
        // 0x167468: 0xac850008  sw          $a1, 0x8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167468u; WRITE32(ADD32(GPR_U32(ctx, 4), 8), GPR_U32(ctx, 5)); }
        // 0x16746c: 0x24a70040  addiu       $a3, $a1, 0x40
        SET_GPR_S32(ctx, 7, (int32_t)ADD32(GPR_U32(ctx, 5), 64));
        // 0x167470: 0x2d420002  sltiu       $v0, $t2, 0x2
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 10) < (uint64_t)(int64_t)(int32_t)2) ? 1 : 0);
        // 0x167474: 0x144000cc  bnez        $v0, . + 4 + (0xCC << 2)
        {
            const bool branch_taken_0x167474 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x167478u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x167474u;
            // 0x167478: 0xae670008  sw          $a3, 0x8($s3) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 19), 8), GPR_U32(ctx, 7));
            ctx->in_delay_slot = false;
            if (branch_taken_0x167474) {
                goto label_1677a8;
            }
        }
        // 0x16747c: 0x3c0c0033  lui         $t4, 0x33
        SET_GPR_S32(ctx, 12, (int32_t)((uint32_t)51 << 16));
        // 0x167480: 0x8d8272ec  lw          $v0, 0x72EC($t4)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x3372ECu));
        // 0x167484: 0x1440002d  bnez        $v0, . + 4 + (0x2D << 2)
        {
            const bool branch_taken_0x167484 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x167488: 0x402d  daddu       $t0, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 8, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x167484) {
                goto label_16753c;
            }
        }
        // 0x16748c: 0xa1180  sll         $v0, $t2, 6
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 10), 6));
        // 0x167490: 0x3c060033  lui         $a2, 0x33
        SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)51 << 16));
        // 0x167494: 0x24480010  addiu       $t0, $v0, 0x10
        SET_GPR_S32(ctx, 8, (int32_t)ADD32(GPR_U32(ctx, 2), 16));
        // 0x167498: 0x8cc472e8  lw          $a0, 0x72E8($a2)
        SET_GPR_S32(ctx, 4, (int32_t)FAST_READ32(0x3372E8u));
        // 0x16749c: 0x3c027000  lui         $v0, 0x7000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)28672 << 16));
        // 0x1674a0: 0x881821  addu        $v1, $a0, $t0
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 8)));
        // 0x1674a4: 0x34423fee  ori         $v0, $v0, 0x3FEE
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)16366);
        // 0x1674a8: 0x43102b  sltu        $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 2) < (uint64_t)GPR_U64(ctx, 3)) ? 1 : 0);
        // 0x1674ac: 0x1440000e  bnez        $v0, . + 4 + (0xE << 2)
        {
            const bool branch_taken_0x1674ac = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x1674b0: 0x3c027000  lui         $v0, 0x7000 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)28672 << 16));
            if (branch_taken_0x1674ac) {
                goto label_1674e8;
            }
        }
        // 0x1674b4: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x1674b8: 0xa1880  sll         $v1, $t2, 2
        SET_GPR_S32(ctx, 3, (int32_t)SLL32(GPR_U32(ctx, 10), 2));
        // 0x1674bc: 0x621825  or          $v1, $v1, $v0
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | GPR_U64(ctx, 2));
        // 0x1674c0: 0x7103c  dsll32      $v0, $a3, 0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 7) << (32 + 0));
        // 0x1674c4: 0x431025  or          $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | GPR_U64(ctx, 3));
        // 0x1674c8: 0xfc820000  sd          $v0, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1674c8u; WRITE64(ADD32(GPR_U32(ctx, 4), 0), GPR_U64(ctx, 2)); }
        // 0x1674cc: 0x8cc272e8  lw          $v0, 0x72E8($a2)
        { constexpr uint32_t ps2_gen_pc = 0x1674ccu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 6), 29416))); }
        // 0x1674d0: 0xfc400008  sd          $zero, 0x8($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1674d0u; WRITE64(ADD32(GPR_U32(ctx, 2), 8), GPR_U64(ctx, 0)); }
        // 0x1674d4: 0x8cc272e8  lw          $v0, 0x72E8($a2)
        { constexpr uint32_t ps2_gen_pc = 0x1674d4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 6), 29416))); }
        // 0x1674d8: 0x481821  addu        $v1, $v0, $t0
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 8)));
        // 0x1674dc: 0x24470010  addiu       $a3, $v0, 0x10
        SET_GPR_S32(ctx, 7, (int32_t)ADD32(GPR_U32(ctx, 2), 16));
        // 0x1674e0: 0x10000016  b           . + 4 + (0x16 << 2)
        {
            const bool branch_taken_0x1674e0 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x1674E4u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x1674E0u;
            // 0x1674e4: 0xacc372e8  sw          $v1, 0x72E8($a2) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 6), 29416), GPR_U32(ctx, 3));
            ctx->in_delay_slot = false;
            if (branch_taken_0x1674e0) {
                goto label_16753c;
            }
        }
    label_1674e8:
        // 0x1674e8: 0x24030001  addiu       $v1, $zero, 0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x1674ec: 0xfc820000  sd          $v0, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1674ecu; WRITE64(ADD32(GPR_U32(ctx, 4), 0), GPR_U64(ctx, 2)); }
        // 0x1674f0: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x1674f4: 0xad8372ec  sw          $v1, 0x72EC($t4)
        { constexpr uint32_t ps2_gen_pc = 0x1674f4u; WRITE32(ADD32(GPR_U32(ctx, 12), 29420), GPR_U32(ctx, 3)); }
        // 0x1674f8: 0x8cc572e8  lw          $a1, 0x72E8($a2)
        { constexpr uint32_t ps2_gen_pc = 0x1674f8u; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 6), 29416))); }
        // 0x1674fc: 0x3442e010  ori         $v0, $v0, 0xE010
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)57360);
        // 0x167500: 0x24040100  addiu       $a0, $zero, 0x100
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 256));
        // 0x167504: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x167508: 0xac440000  sw          $a0, 0x0($v0)
        ctx->pc = 0x167508u;
        /* direct: D_STAT clear not needed */
        // 0x16750c: 0x3463d080  ori         $v1, $v1, 0xD080
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)53376);
        // 0x167510: 0x3c047000  lui         $a0, 0x7000
        SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)28672 << 16));
        // 0x167514: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x167518: 0xac640000  sw          $a0, 0x0($v1)
        ctx->pc = 0x167518u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D080u, GPR_U32(ctx, 4)); /* direct: SADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x16751c: 0x3442d020  ori         $v0, $v0, 0xD020
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)53280);
        // 0x167520: 0xac400000  sw          $zero, 0x0($v0)
        ctx->pc = 0x167520u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D020u, GPR_U32(ctx, 0)); /* direct: QWC in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x167524: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x167528: 0x3463d000  ori         $v1, $v1, 0xD000
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)53248);
        // 0x16752c: 0x24020104  addiu       $v0, $zero, 0x104
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 260));
        // 0x167530: 0xac620000  sw          $v0, 0x0($v1)
        ctx->pc = 0x167530u;
        (void)runtime->memory().scratchpadDirectStart(true, GPR_U32(ctx, 2), 0u, GPR_U32(ctx, 4), GPR_U32(ctx, 0)); // direct: fromSPR
        // 0x167534: 0xfca00008  sd          $zero, 0x8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x167534u; WRITE64(ADD32(GPR_U32(ctx, 5), 8), GPR_U64(ctx, 0)); }
        // 0x167538: 0xacc472e8  sw          $a0, 0x72E8($a2)
        { constexpr uint32_t ps2_gen_pc = 0x167538u; WRITE32(ADD32(GPR_U32(ctx, 6), 29416), GPR_U32(ctx, 4)); }
    label_16753c:
        // 0x16753c: 0x8e42011c  lw          $v0, 0x11C($s2)
        { constexpr uint32_t ps2_gen_pc = 0x16753cu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 284))); }
        // 0x167540: 0x21103  sra         $v0, $v0, 4
        SET_GPR_S32(ctx, 2, SRA32(GPR_S32(ctx, 2), 4));
        // 0x167544: 0x30420001  andi        $v0, $v0, 0x1
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)1);
        // 0x167548: 0x10400085  beqz        $v0, . + 4 + (0x85 << 2)
        {
            const bool branch_taken_0x167548 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x16754c: 0x3c0b0033  lui         $t3, 0x33 (Delay Slot)
            SET_GPR_S32(ctx, 11, (int32_t)((uint32_t)51 << 16));
            if (branch_taken_0x167548) {
                goto label_167760;
            }
        }
        // 0x167550: 0xc6410114  lwc1        $f1, 0x114($s2)
        { constexpr uint32_t ps2_gen_pc = 0x167550u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 18), 276)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[1] = f; } }
        // 0x167554: 0xc56072f0  lwc1        $f0, 0x72F0($t3)
        { constexpr uint32_t ps2_gen_pc = 0x167554u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 11), 29424)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x167558: 0x46000834  c.lt.s      $f1, $f0
        ctx->fcr31 = (FPU_C_OLT_S(ctx->f[1], ctx->f[0])) ? (ctx->fcr31 | 0x800000) : (ctx->fcr31 & ~0x800000);
        // 0x16755c: 0x0  nop
        // NOP
        // 0x167560: 0x4500007f  bc1f        . + 4 + (0x7F << 2)
        {
            const bool branch_taken_0x167560 = (!(ctx->fcr31 & 0x800000));
            ctx->pc = 0x167564u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x167560u;
            // 0x167564: 0x8da44008  lw          $a0, 0x4008($t5) (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 13), 16392)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x167560) {
                goto label_167760;
            }
        }
        // 0x167568: 0x96b10010  lhu         $s1, 0x10($s5)
        { constexpr uint32_t ps2_gen_pc = 0x167568u; SET_GPR_ZE32(ctx, 17, (uint16_t)READ16(ADD32(GPR_U32(ctx, 21), 16))); }
        // 0x16756c: 0x1513021  addu        $a2, $t2, $s1
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 10), GPR_U32(ctx, 17)));
        // 0x167570: 0x8c830008  lw          $v1, 0x8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167570u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 8))); }
        // 0x167574: 0x24c20002  addiu       $v0, $a2, 0x2
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 6), 2));
        // 0x167578: 0x21180  sll         $v0, $v0, 6
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 6));
        // 0x16757c: 0x621823  subu        $v1, $v1, $v0
        SET_GPR_S32(ctx, 3, (int32_t)SUB32(GPR_U32(ctx, 3), GPR_U32(ctx, 2)));
        // 0x167580: 0xac830008  sw          $v1, 0x8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167580u; WRITE32(ADD32(GPR_U32(ctx, 4), 8), GPR_U32(ctx, 3)); }
        // 0x167584: 0x24700040  addiu       $s0, $v1, 0x40
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 3), 64));
        // 0x167588: 0x8d8372ec  lw          $v1, 0x72EC($t4)
        { constexpr uint32_t ps2_gen_pc = 0x167588u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 12), 29420))); }
        // 0x16758c: 0x111180  sll         $v0, $s1, 6
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 17), 6));
        // 0x167590: 0x1024021  addu        $t0, $t0, $v0
        SET_GPR_S32(ctx, 8, (int32_t)ADD32(GPR_U32(ctx, 8), GPR_U32(ctx, 2)));
        // 0x167594: 0x14600016  bnez        $v1, . + 4 + (0x16 << 2)
        {
            const bool branch_taken_0x167594 = (GPR_U64(ctx, 3) != GPR_U64(ctx, 0));
            ctx->pc = 0x167598u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x167594u;
            // 0x167598: 0xae70000c  sw          $s0, 0xC($s3) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 19), 12), GPR_U32(ctx, 16));
            ctx->in_delay_slot = false;
            if (branch_taken_0x167594) {
                goto label_1675f0;
            }
        }
        // 0x16759c: 0x3c050033  lui         $a1, 0x33
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)51 << 16));
        // 0x1675a0: 0x3c027000  lui         $v0, 0x7000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)28672 << 16));
        // 0x1675a4: 0x8ca472e8  lw          $a0, 0x72E8($a1)
        SET_GPR_S32(ctx, 4, (int32_t)FAST_READ32(0x3372E8u));
        // 0x1675a8: 0x34423fee  ori         $v0, $v0, 0x3FEE
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)16366);
        // 0x1675ac: 0x881821  addu        $v1, $a0, $t0
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 8)));
        // 0x1675b0: 0x43102b  sltu        $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 2) < (uint64_t)GPR_U64(ctx, 3)) ? 1 : 0);
        // 0x1675b4: 0x5440000f  bnel        $v0, $zero, . + 4 + (0xF << 2)
        {
            const bool branch_taken_0x1675b4 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x1675b4) {
                ctx->pc = 0x1675B8u;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x1675B4u;
                // 0x1675b8: 0x8d220058  lw          $v0, 0x58($t1) (Delay Slot)
                SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 9), 88)));
                ctx->in_delay_slot = false;
                goto label_1675f4;
            }
        }
        // 0x1675bc: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x1675c0: 0x61880  sll         $v1, $a2, 2
        SET_GPR_S32(ctx, 3, (int32_t)SLL32(GPR_U32(ctx, 6), 2));
        // 0x1675c4: 0x621825  or          $v1, $v1, $v0
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | GPR_U64(ctx, 2));
        // 0x1675c8: 0x10103c  dsll32      $v0, $s0, 0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 16) << (32 + 0));
        // 0x1675cc: 0x431025  or          $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | GPR_U64(ctx, 3));
        // 0x1675d0: 0xfc820000  sd          $v0, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1675d0u; WRITE64(ADD32(GPR_U32(ctx, 4), 0), GPR_U64(ctx, 2)); }
        // 0x1675d4: 0x8ca272e8  lw          $v0, 0x72E8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x1675d4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 29416))); }
        // 0x1675d8: 0xfc400008  sd          $zero, 0x8($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1675d8u; WRITE64(ADD32(GPR_U32(ctx, 2), 8), GPR_U64(ctx, 0)); }
        // 0x1675dc: 0x8ca272e8  lw          $v0, 0x72E8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x1675dcu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 29416))); }
        // 0x1675e0: 0x481821  addu        $v1, $v0, $t0
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 8)));
        // 0x1675e4: 0x24500010  addiu       $s0, $v0, 0x10
        SET_GPR_S32(ctx, 16, (int32_t)ADD32(GPR_U32(ctx, 2), 16));
        // 0x1675e8: 0xaca372e8  sw          $v1, 0x72E8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x1675e8u; WRITE32(ADD32(GPR_U32(ctx, 5), 29416), GPR_U32(ctx, 3)); }
        // 0x1675ec: 0x0  nop
        // NOP
    label_1675f0:
        // 0x1675f0: 0x8d220058  lw          $v0, 0x58($t1)
        { constexpr uint32_t ps2_gen_pc = 0x1675f0u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 9), 88))); }
    label_1675f4:
        // 0x1675f4: 0x14400008  bnez        $v0, . + 4 + (0x8 << 2)
        {
            const bool branch_taken_0x1675f4 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x1675f8: 0xe0282d  daddu       $a1, $a3, $zero (Delay Slot)
            SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 7) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x1675f4) {
                goto label_167618;
            }
        }
        // 0x1675fc: 0xc56c72f0  lwc1        $f12, 0x72F0($t3)
        { constexpr uint32_t ps2_gen_pc = 0x1675fcu; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 11), 29424)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[12] = f; } }
        // 0x167600: 0x120202d  daddu       $a0, $t1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 9) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167604: 0x200302d  daddu       $a2, $s0, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167608: 0xc051216  jal         func_144858
        ctx->pc = 0x167608u;
        SET_GPR_U32(ctx, 31, 0x167610u);
        // 0x16760c: 0x27a700d0  addiu       $a3, $sp, 0xD0 (Delay Slot)
        SET_GPR_S32(ctx, 7, (int32_t)ADD32(GPR_U32(ctx, 29), 208));
        ctx->pc = 0x144858u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x144858u, 0x167608u, 0x167610u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x167610u;
    label_167610:
        // 0x167610: 0x10000006  b           . + 4 + (0x6 << 2)
        {
            const bool branch_taken_0x167610 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            if (branch_taken_0x167610) {
                goto label_16762c;
            }
        }
    label_167618:
        // 0x167618: 0xc56c72f0  lwc1        $f12, 0x72F0($t3)
        { constexpr uint32_t ps2_gen_pc = 0x167618u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 11), 29424)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[12] = f; } }
        // 0x16761c: 0x120202d  daddu       $a0, $t1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 9) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167620: 0x200302d  daddu       $a2, $s0, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167624: 0xc051392  jal         func_144E48
        ctx->pc = 0x167624u;
        SET_GPR_U32(ctx, 31, 0x16762Cu);
        // 0x167628: 0x27a700d0  addiu       $a3, $sp, 0xD0 (Delay Slot)
        SET_GPR_S32(ctx, 7, (int32_t)ADD32(GPR_U32(ctx, 29), 208));
        ctx->pc = 0x144E48u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x144E48u, 0x167624u, 0x16762Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x16762Cu;
    label_16762c:
        // 0x16762c: 0x1220009f  beqz        $s1, . + 4 + (0x9F << 2)
        {
            const bool branch_taken_0x16762c = (GPR_U64(ctx, 17) == GPR_U64(ctx, 0));
            // 0x167630: 0x24040014  addiu       $a0, $zero, 0x14 (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 20));
            if (branch_taken_0x16762c) {
                goto label_1678ac;
            }
        }
        // 0x167634: 0x96a3000a  lhu         $v1, 0xA($s5)
        { constexpr uint32_t ps2_gen_pc = 0x167634u; SET_GPR_ZE32(ctx, 3, (uint16_t)READ16(ADD32(GPR_U32(ctx, 21), 10))); }
        // 0x167638: 0x96a20008  lhu         $v0, 0x8($s5)
        { constexpr uint32_t ps2_gen_pc = 0x167638u; SET_GPR_ZE32(ctx, 2, (uint16_t)READ16(ADD32(GPR_U32(ctx, 21), 8))); }
        // 0x16763c: 0x482d  daddu       $t1, $zero, $zero
        SET_GPR_U64(ctx, 9, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167640: 0x24630001  addiu       $v1, $v1, 0x1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 3), 1));
        // 0x167644: 0x402d  daddu       $t0, $zero, $zero
        SET_GPR_U64(ctx, 8, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167648: 0x641818  mult        $v1, $v1, $a0
        { int64_t result = (int64_t)GPR_S32(ctx, 3) * (int64_t)GPR_S32(ctx, 4); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 3, (int32_t)result); }
        // 0x16764c: 0x21080  sll         $v0, $v0, 2
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 2));
        // 0x167650: 0x24420018  addiu       $v0, $v0, 0x18
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 24));
        // 0x167654: 0x2a21021  addu        $v0, $s5, $v0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 21), GPR_U32(ctx, 2)));
        // 0x167658: 0x2463ffec  addiu       $v1, $v1, -0x14
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 3), 4294967276));
        // 0x16765c: 0x12200093  beqz        $s1, . + 4 + (0x93 << 2)
        {
            const bool branch_taken_0x16765c = (GPR_U64(ctx, 17) == GPR_U64(ctx, 0));
            // 0x167660: 0x435821  addu        $t3, $v0, $v1 (Delay Slot)
            SET_GPR_S32(ctx, 11, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
            if (branch_taken_0x16765c) {
                goto label_1678ac;
            }
        }
        // 0x167664: 0x160302d  daddu       $a2, $t3, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 11) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167668: 0x96a2000e  lhu         $v0, 0xE($s5)
        { constexpr uint32_t ps2_gen_pc = 0x167668u; SET_GPR_ZE32(ctx, 2, (uint16_t)READ16(ADD32(GPR_U32(ctx, 21), 14))); }
        // 0x16766c: 0x0  nop
        // NOP
    label_167670:
        // 0x167670: 0x81980  sll         $v1, $t0, 6
        SET_GPR_S32(ctx, 3, (int32_t)SLL32(GPR_U32(ctx, 8), 6));
        // 0x167674: 0x8cca0000  lw          $t2, 0x0($a2)
        { constexpr uint32_t ps2_gen_pc = 0x167674u; SET_GPR_S32(ctx, 10, (int32_t)READ32(ADD32(GPR_U32(ctx, 6), 0))); }
        // 0x167678: 0x25290001  addiu       $t1, $t1, 0x1
        SET_GPR_S32(ctx, 9, (int32_t)ADD32(GPR_U32(ctx, 9), 1));
        // 0x16767c: 0x21180  sll         $v0, $v0, 6
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 6));
        // 0x167680: 0x24c60004  addiu       $a2, $a2, 0x4
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 6), 4));
        // 0x167684: 0x2021021  addu        $v0, $s0, $v0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 16), GPR_U32(ctx, 2)));
        // 0x167688: 0x4be0006c  vsub.xyzw   $vf1, $vf0, $vf0
        { __m128 res = PS2_VSUB(ctx->vu0_vf[0], ctx->vu0_vf[0]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = PS2_VBLEND(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x16768c: 0x432021  addu        $a0, $v0, $v1
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
        // 0x167690: 0xf8810000  sqc2        $vf1, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167690u; WRITE128(ADD32(GPR_U32(ctx, 4), 0), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x167694: 0xf8810010  sqc2        $vf1, 0x10($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167694u; WRITE128(ADD32(GPR_U32(ctx, 4), 16), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x167698: 0xf8810020  sqc2        $vf1, 0x20($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167698u; WRITE128(ADD32(GPR_U32(ctx, 4), 32), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x16769c: 0xf8810030  sqc2        $vf1, 0x30($a0)
        { constexpr uint32_t ps2_gen_pc = 0x16769cu; WRITE128(ADD32(GPR_U32(ctx, 4), 48), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x1676a0: 0x11400029  beqz        $t2, . + 4 + (0x29 << 2)
        {
            const bool branch_taken_0x1676a0 = (GPR_U64(ctx, 10) == GPR_U64(ctx, 0));
            // 0x1676a4: 0x382d  daddu       $a3, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 7, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x1676a0) {
                goto label_167748;
            }
        }
        // 0x1676a8: 0x91080  sll         $v0, $t1, 2
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 9), 2));
        // 0x1676ac: 0x4b2821  addu        $a1, $v0, $t3
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 11)));
    label_1676b0:
        // 0x1676b0: 0x8ca20000  lw          $v0, 0x0($a1)
        { constexpr uint32_t ps2_gen_pc = 0x1676b0u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 0))); }
        // 0x1676b4: 0x24a50004  addiu       $a1, $a1, 0x4
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 5), 4));
        // 0x1676b8: 0xc4a00000  lwc1        $f0, 0x0($a1)
        { constexpr uint32_t ps2_gen_pc = 0x1676b8u; { uint32_t bits = READ32(ADD32(GPR_U32(ctx, 5), 0)); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[0] = f; } }
        // 0x1676bc: 0x21180  sll         $v0, $v0, 6
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 6));
        // 0x1676c0: 0xd8820000  lqc2        $vf2, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1676c0u; ctx->vu0_vf[2] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 4), 0))); }
        // 0x1676c4: 0x501021  addu        $v0, $v0, $s0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 16)));
        // 0x1676c8: 0x440c0000  mfc1        $t4, $f0
        { uint32_t bits; std::memcpy(&bits, &ctx->f[0], sizeof(bits)); SET_GPR_U32(ctx, 12, bits); }
        // 0x1676cc: 0xd8410000  lqc2        $vf1, 0x0($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1676ccu; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 2), 0))); }
        // 0x1676d0: 0x48ac1800  qmtc2.ni    $t4, $vf3
        ctx->vu0_vf[3] = _mm_castsi128_ps(GPR_VEC(ctx, 12));
        // 0x1676d4: 0x24a50004  addiu       $a1, $a1, 0x4
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 5), 4));
        // 0x1676d8: 0x24c60008  addiu       $a2, $a2, 0x8
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 6), 8));
        // 0x1676dc: 0x25290002  addiu       $t1, $t1, 0x2
        SET_GPR_S32(ctx, 9, (int32_t)ADD32(GPR_U32(ctx, 9), 2));
        // 0x1676e0: 0xfba101c0  sqc2        $vf1, 0x1C0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1676e0u; WRITE128(ADD32(GPR_U32(ctx, 29), 448), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x1676e4: 0x4be30858  vmulx.xyzw  $vf1, $vf1, $vf3x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x1676e8: 0x4be110a8  vadd.xyzw   $vf2, $vf2, $vf1
        { __m128 res = PS2_VADD(ctx->vu0_vf[2], ctx->vu0_vf[1]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[2] = PS2_VBLEND(ctx->vu0_vf[2], res, _mm_castsi128_ps(mask)); }
        // 0x1676ec: 0xf8820000  sqc2        $vf2, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1676ecu; WRITE128(ADD32(GPR_U32(ctx, 4), 0), _mm_castps_si128(ctx->vu0_vf[2])); }
        // 0x1676f0: 0xd8410010  lqc2        $vf1, 0x10($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1676f0u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 2), 16))); }
        // 0x1676f4: 0xd8820010  lqc2        $vf2, 0x10($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1676f4u; ctx->vu0_vf[2] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 4), 16))); }
        // 0x1676f8: 0xfba101d0  sqc2        $vf1, 0x1D0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1676f8u; WRITE128(ADD32(GPR_U32(ctx, 29), 464), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x1676fc: 0x4be30858  vmulx.xyzw  $vf1, $vf1, $vf3x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167700: 0x4be110a8  vadd.xyzw   $vf2, $vf2, $vf1
        { __m128 res = PS2_VADD(ctx->vu0_vf[2], ctx->vu0_vf[1]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[2] = PS2_VBLEND(ctx->vu0_vf[2], res, _mm_castsi128_ps(mask)); }
        // 0x167704: 0xf8820010  sqc2        $vf2, 0x10($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167704u; WRITE128(ADD32(GPR_U32(ctx, 4), 16), _mm_castps_si128(ctx->vu0_vf[2])); }
        // 0x167708: 0xd8410020  lqc2        $vf1, 0x20($v0)
        { constexpr uint32_t ps2_gen_pc = 0x167708u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 2), 32))); }
        // 0x16770c: 0xd8820020  lqc2        $vf2, 0x20($a0)
        { constexpr uint32_t ps2_gen_pc = 0x16770cu; ctx->vu0_vf[2] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 4), 32))); }
        // 0x167710: 0xfba101e0  sqc2        $vf1, 0x1E0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167710u; WRITE128(ADD32(GPR_U32(ctx, 29), 480), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x167714: 0x4be30858  vmulx.xyzw  $vf1, $vf1, $vf3x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167718: 0x4be110a8  vadd.xyzw   $vf2, $vf2, $vf1
        { __m128 res = PS2_VADD(ctx->vu0_vf[2], ctx->vu0_vf[1]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[2] = PS2_VBLEND(ctx->vu0_vf[2], res, _mm_castsi128_ps(mask)); }
        // 0x16771c: 0xf8820020  sqc2        $vf2, 0x20($a0)
        { constexpr uint32_t ps2_gen_pc = 0x16771cu; WRITE128(ADD32(GPR_U32(ctx, 4), 32), _mm_castps_si128(ctx->vu0_vf[2])); }
        // 0x167720: 0xd8410030  lqc2        $vf1, 0x30($v0)
        { constexpr uint32_t ps2_gen_pc = 0x167720u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 2), 48))); }
        // 0x167724: 0xd8820030  lqc2        $vf2, 0x30($a0)
        { constexpr uint32_t ps2_gen_pc = 0x167724u; ctx->vu0_vf[2] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 4), 48))); }
        // 0x167728: 0xfba101f0  sqc2        $vf1, 0x1F0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167728u; WRITE128(ADD32(GPR_U32(ctx, 29), 496), _mm_castps_si128(ctx->vu0_vf[1])); }
        // 0x16772c: 0x4be30858  vmulx.xyzw  $vf1, $vf1, $vf3x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[3], ctx->vu0_vf[3], _MM_SHUFFLE(0,0,0,0))); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167730: 0x4be110a8  vadd.xyzw   $vf2, $vf2, $vf1
        { __m128 res = PS2_VADD(ctx->vu0_vf[2], ctx->vu0_vf[1]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[2] = PS2_VBLEND(ctx->vu0_vf[2], res, _mm_castsi128_ps(mask)); }
        // 0x167734: 0x24e70001  addiu       $a3, $a3, 0x1
        SET_GPR_S32(ctx, 7, (int32_t)ADD32(GPR_U32(ctx, 7), 1));
        // 0x167738: 0xea102b  sltu        $v0, $a3, $t2
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 7) < (uint64_t)GPR_U64(ctx, 10)) ? 1 : 0);
        // 0x16773c: 0x1440ffdc  bnez        $v0, . + 4 + (-0x24 << 2)
        {
            const bool branch_taken_0x16773c = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x167740u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x16773Cu;
            // 0x167740: 0xf8820030  sqc2        $vf2, 0x30($a0) (Delay Slot)
            WRITE128(ADD32(GPR_U32(ctx, 4), 48), _mm_castps_si128(ctx->vu0_vf[2]));
            ctx->in_delay_slot = false;
            if (branch_taken_0x16773c) {
                ctx->pc = 0x1676B0u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_1676b0;
            }
        }
        // 0x167744: 0x0  nop
        // NOP
    label_167748:
        // 0x167748: 0x25080001  addiu       $t0, $t0, 0x1
        SET_GPR_S32(ctx, 8, (int32_t)ADD32(GPR_U32(ctx, 8), 1));
        // 0x16774c: 0x111102b  sltu        $v0, $t0, $s1
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 8) < (uint64_t)GPR_U64(ctx, 17)) ? 1 : 0);
        // 0x167750: 0x5440ffc7  bnel        $v0, $zero, . + 4 + (-0x39 << 2)
        {
            const bool branch_taken_0x167750 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x167750) {
                ctx->pc = 0x167754u;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x167750u;
                // 0x167754: 0x96a2000e  lhu         $v0, 0xE($s5) (Delay Slot)
                SET_GPR_ZE32(ctx, 2, (uint16_t)READ16(ADD32(GPR_U32(ctx, 21), 14)));
                ctx->in_delay_slot = false;
                ctx->pc = 0x167670u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_167670;
            }
        }
        // 0x167758: 0x10000055  b           . + 4 + (0x55 << 2)
        {
            const bool branch_taken_0x167758 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x16775c: 0x302d  daddu       $a2, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x167758) {
                goto label_1678b0;
            }
        }
    label_167760:
        // 0x167760: 0x8d220058  lw          $v0, 0x58($t1)
        { constexpr uint32_t ps2_gen_pc = 0x167760u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 9), 88))); }
        // 0x167764: 0x27a600d0  addiu       $a2, $sp, 0xD0
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 29), 208));
        // 0x167768: 0x14400008  bnez        $v0, . + 4 + (0x8 << 2)
        {
            const bool branch_taken_0x167768 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x16776Cu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x167768u;
            // 0x16776c: 0xae60000c  sw          $zero, 0xC($s3) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 19), 12), GPR_U32(ctx, 0));
            ctx->in_delay_slot = false;
            if (branch_taken_0x167768) {
                goto label_16778c;
            }
        }
        // 0x167770: 0x3c020033  lui         $v0, 0x33
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
        // 0x167774: 0x120202d  daddu       $a0, $t1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 9) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167778: 0xc44c72f0  lwc1        $f12, 0x72F0($v0)
        { uint32_t bits = FAST_READ32(0x3372F0u); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[12] = f; }
        // 0x16777c: 0xc051066  jal         func_144198
        ctx->pc = 0x16777Cu;
        SET_GPR_U32(ctx, 31, 0x167784u);
        // 0x167780: 0xe0282d  daddu       $a1, $a3, $zero (Delay Slot)
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 7) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x144198u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x144198u, 0x16777Cu, 0x167784u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x167784u;
    label_167784:
        // 0x167784: 0x1000004a  b           . + 4 + (0x4A << 2)
        {
            const bool branch_taken_0x167784 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x167788: 0x302d  daddu       $a2, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x167784) {
                goto label_1678b0;
            }
        }
    label_16778c:
        // 0x16778c: 0x3c020033  lui         $v0, 0x33
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
        // 0x167790: 0x120202d  daddu       $a0, $t1, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 9) + (uint64_t)GPR_U64(ctx, 0));
        // 0x167794: 0xc44c72f0  lwc1        $f12, 0x72F0($v0)
        { uint32_t bits = FAST_READ32(0x3372F0u); float f; std::memcpy(&f, &bits, sizeof(f)); ctx->f[12] = f; }
        // 0x167798: 0xc051178  jal         func_1445E0
        ctx->pc = 0x167798u;
        SET_GPR_U32(ctx, 31, 0x1677A0u);
        // 0x16779c: 0xe0282d  daddu       $a1, $a3, $zero (Delay Slot)
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 7) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x1445E0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x1445E0u, 0x167798u, 0x1677A0u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1677A0u;
    label_1677a0:
        // 0x1677a0: 0x10000043  b           . + 4 + (0x43 << 2)
        {
            const bool branch_taken_0x1677a0 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x1677a4: 0x302d  daddu       $a2, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x1677a0) {
                goto label_1678b0;
            }
        }
    label_1677a8:
        // 0x1677a8: 0x7ba200d0  lq          $v0, 0xD0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1677a8u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 208))); }
        // 0x1677ac: 0x34038000  ori         $v1, $zero, 0x8000
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 0) | (uint64_t)(uint16_t)32768);
        // 0x1677b0: 0x31bfc  dsll32      $v1, $v1, 15
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) << (32 + 15));
        // 0x1677b4: 0x2831824  and         $v1, $s4, $v1
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 20) & GPR_U64(ctx, 3));
        // 0x1677b8: 0x7ca20040  sq          $v0, 0x40($a1)
        { constexpr uint32_t ps2_gen_pc = 0x1677b8u; WRITE128(ADD32(GPR_U32(ctx, 5), 64), GPR_VEC(ctx, 2)); }
        // 0x1677bc: 0x7ba200e0  lq          $v0, 0xE0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1677bcu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 224))); }
        // 0x1677c0: 0x7ce20010  sq          $v0, 0x10($a3)
        { constexpr uint32_t ps2_gen_pc = 0x1677c0u; WRITE128(ADD32(GPR_U32(ctx, 7), 16), GPR_VEC(ctx, 2)); }
        // 0x1677c4: 0x7ba200f0  lq          $v0, 0xF0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1677c4u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 240))); }
        // 0x1677c8: 0x7ce20020  sq          $v0, 0x20($a3)
        { constexpr uint32_t ps2_gen_pc = 0x1677c8u; WRITE128(ADD32(GPR_U32(ctx, 7), 32), GPR_VEC(ctx, 2)); }
        // 0x1677cc: 0x7ba20100  lq          $v0, 0x100($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1677ccu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 256))); }
        // 0x1677d0: 0x1460002d  bnez        $v1, . + 4 + (0x2D << 2)
        {
            const bool branch_taken_0x1677d0 = (GPR_U64(ctx, 3) != GPR_U64(ctx, 0));
            ctx->pc = 0x1677D4u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x1677D0u;
            // 0x1677d4: 0x7ce20030  sq          $v0, 0x30($a3) (Delay Slot)
            WRITE128(ADD32(GPR_U32(ctx, 7), 48), GPR_VEC(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x1677d0) {
                goto label_167888;
            }
        }
        // 0x1677d8: 0x8e640008  lw          $a0, 0x8($s3)
        { constexpr uint32_t ps2_gen_pc = 0x1677d8u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 19), 8))); }
        // 0x1677dc: 0x2405ffff  addiu       $a1, $zero, -0x1
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 4294967295));
        // 0x1677e0: 0x78820000  lq          $v0, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1677e0u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 4), 0))); }
        // 0x1677e4: 0x24910040  addiu       $s1, $a0, 0x40
        SET_GPR_S32(ctx, 17, (int32_t)ADD32(GPR_U32(ctx, 4), 64));
        // 0x1677e8: 0x78830010  lq          $v1, 0x10($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1677e8u; SET_GPR_VEC(ctx, 3, READ128(ADD32(GPR_U32(ctx, 4), 16))); }
        // 0x1677ec: 0x7c820040  sq          $v0, 0x40($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1677ecu; WRITE128(ADD32(GPR_U32(ctx, 4), 64), GPR_VEC(ctx, 2)); }
        // 0x1677f0: 0x7e230010  sq          $v1, 0x10($s1)
        { constexpr uint32_t ps2_gen_pc = 0x1677f0u; WRITE128(ADD32(GPR_U32(ctx, 17), 16), GPR_VEC(ctx, 3)); }
        // 0x1677f4: 0x78820020  lq          $v0, 0x20($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1677f4u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 4), 32))); }
        // 0x1677f8: 0x7e220020  sq          $v0, 0x20($s1)
        { constexpr uint32_t ps2_gen_pc = 0x1677f8u; WRITE128(ADD32(GPR_U32(ctx, 17), 32), GPR_VEC(ctx, 2)); }
        // 0x1677fc: 0x86420060  lh          $v0, 0x60($s2)
        { constexpr uint32_t ps2_gen_pc = 0x1677fcu; SET_GPR_S32(ctx, 2, (int16_t)READ16(ADD32(GPR_U32(ctx, 18), 96))); }
        // 0x167800: 0x14450003  bne         $v0, $a1, . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x167800 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 5));
            ctx->pc = 0x167804u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x167800u;
            // 0x167804: 0x8e50001c  lw          $s0, 0x1C($s2) (Delay Slot)
            SET_GPR_S32(ctx, 16, (int32_t)READ32(ADD32(GPR_U32(ctx, 18), 28)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x167800) {
                goto label_167810;
            }
        }
        // 0x167808: 0x10000009  b           . + 4 + (0x9 << 2)
        {
            const bool branch_taken_0x167808 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x16780c: 0x26420020  addiu       $v0, $s2, 0x20 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 18), 32));
            if (branch_taken_0x167808) {
                goto label_167830;
            }
        }
    label_167810:
        // 0x167810: 0x3c02002d  lui         $v0, 0x2D
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
        // 0x167814: 0xde430068  ld          $v1, 0x68($s2)
        { constexpr uint32_t ps2_gen_pc = 0x167814u; SET_GPR_U64(ctx, 3, READ64(ADD32(GPR_U32(ctx, 18), 104))); }
        // 0x167818: 0xdc457978  ld          $a1, 0x7978($v0)
        SET_GPR_U64(ctx, 5, FAST_READ64(0x2D7978u));
        // 0x16781c: 0x10650004  beq         $v1, $a1, . + 4 + (0x4 << 2)
        {
            const bool branch_taken_0x16781c = (GPR_U64(ctx, 3) == GPR_U64(ctx, 5));
            // 0x167820: 0x26420070  addiu       $v0, $s2, 0x70 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 18), 112));
            if (branch_taken_0x16781c) {
                goto label_167830;
            }
        }
        // 0x167824: 0xc04f004  jal         func_13C010
        ctx->pc = 0x167824u;
        SET_GPR_U32(ctx, 31, 0x16782Cu);
        // 0x167828: 0x240202d  daddu       $a0, $s2, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 18) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x13C010u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x13C010u, 0x167824u, 0x16782Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x16782Cu;
    label_16782c:
        // 0x16782c: 0x26420070  addiu       $v0, $s2, 0x70
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 18), 112));
    label_167830:
        // 0x167830: 0xd8420030  lqc2        $vf2, 0x30($v0)
        { constexpr uint32_t ps2_gen_pc = 0x167830u; ctx->vu0_vf[2] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 2), 48))); }
        // 0x167834: 0x8e02000c  lw          $v0, 0xC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x167834u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 12))); }
        // 0x167838: 0x602d  daddu       $t4, $zero, $zero
        SET_GPR_U64(ctx, 12, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x16783c: 0x8e060008  lw          $a2, 0x8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x16783cu; SET_GPR_S32(ctx, 6, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 8))); }
        // 0x167840: 0x70461b89  pcpyld      $v1, $v0, $a2
        SET_GPR_VEC(ctx, 3, PS2_PCPYLD(GPR_VEC(ctx, 2), GPR_VEC(ctx, 6)));
        // 0x167844: 0x8e100010  lw          $s0, 0x10($s0)
        { constexpr uint32_t ps2_gen_pc = 0x167844u; SET_GPR_S32(ctx, 16, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 16))); }
        // 0x167848: 0x71901389  pcpyld      $v0, $t4, $s0
        SET_GPR_VEC(ctx, 2, PS2_PCPYLD(GPR_VEC(ctx, 12), GPR_VEC(ctx, 16)));
        // 0x16784c: 0x704314c8  ppacw       $v0, $v0, $v1
        SET_GPR_VEC(ctx, 2, PS2_PPACW(GPR_VEC(ctx, 2), GPR_VEC(ctx, 3)));
        // 0x167850: 0x48a20800  qmtc2.ni    $v0, $vf1
        ctx->vu0_vf[1] = _mm_castsi128_ps(GPR_VEC(ctx, 2));
        // 0x167854: 0x7fa20190  sq          $v0, 0x190($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167854u; WRITE128(ADD32(GPR_U32(ctx, 29), 400), GPR_VEC(ctx, 2)); }
        // 0x167858: 0x4be110ac  vsub.xyzw   $vf2, $vf2, $vf1
        { __m128 res = PS2_VSUB(ctx->vu0_vf[2], ctx->vu0_vf[1]); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[2] = PS2_VBLEND(ctx->vu0_vf[2], res, _mm_castsi128_ps(mask)); }
        // 0x16785c: 0x7fa20200  sq          $v0, 0x200($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16785cu; WRITE128(ADD32(GPR_U32(ctx, 29), 512), GPR_VEC(ctx, 2)); }
        // 0x167860: 0xdba10000  lqc2        $vf1, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167860u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x167864: 0x4be209bc  vmulax.xyzw $ACC, $vf1, $vf2x
        { __m128 res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(0,0,0,0))); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x167868: 0xdba10010  lqc2        $vf1, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167868u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 16))); }
        // 0x16786c: 0x4be208bd  vmadday.xyzw $ACC, $vf1, $vf2y
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(1,1,1,1))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x167870: 0xdba10020  lqc2        $vf1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167870u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x167874: 0x4be208be  vmaddaz.xyzw $ACC, $vf1, $vf2z
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(2,2,2,2))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); ctx->vu0_acc = _mm_blendv_ps(ctx->vu0_acc, res, _mm_castsi128_ps(_mm_set_epi32(-1, -1, -1, -1))); }
        // 0x167878: 0xdba10030  lqc2        $vf1, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167878u; ctx->vu0_vf[1] = _mm_castsi128_ps(READ128(ADD32(GPR_U32(ctx, 29), 48))); }
        // 0x16787c: 0x4be2084b  vmaddw.xyzw $vf1, $vf1, $vf2w
        { __m128 mul_res = PS2_VMUL(ctx->vu0_vf[1], _mm_shuffle_ps(ctx->vu0_vf[2], ctx->vu0_vf[2], _MM_SHUFFLE(3,3,3,3))); __m128 res = PS2_VADD(ctx->vu0_acc, mul_res); __m128i mask = _mm_set_epi32(-1, -1, -1, -1); ctx->vu0_vf[1] = _mm_blendv_ps(ctx->vu0_vf[1], res, _mm_castsi128_ps(mask)); }
        // 0x167880: 0x1000000a  b           . + 4 + (0xA << 2)
        {
            const bool branch_taken_0x167880 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x167884u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x167880u;
            // 0x167884: 0xfa210030  sqc2        $vf1, 0x30($s1) (Delay Slot)
            WRITE128(ADD32(GPR_U32(ctx, 17), 48), _mm_castps_si128(ctx->vu0_vf[1]));
            ctx->in_delay_slot = false;
            if (branch_taken_0x167880) {
                goto label_1678ac;
            }
        }
    label_167888:
        // 0x167888: 0x7ba200d0  lq          $v0, 0xD0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167888u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 208))); }
        // 0x16788c: 0x8e630008  lw          $v1, 0x8($s3)
        { constexpr uint32_t ps2_gen_pc = 0x16788cu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 19), 8))); }
        // 0x167890: 0x7c620040  sq          $v0, 0x40($v1)
        { constexpr uint32_t ps2_gen_pc = 0x167890u; WRITE128(ADD32(GPR_U32(ctx, 3), 64), GPR_VEC(ctx, 2)); }
        // 0x167894: 0x7ba200e0  lq          $v0, 0xE0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167894u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 224))); }
        // 0x167898: 0x7c620050  sq          $v0, 0x50($v1)
        { constexpr uint32_t ps2_gen_pc = 0x167898u; WRITE128(ADD32(GPR_U32(ctx, 3), 80), GPR_VEC(ctx, 2)); }
        // 0x16789c: 0x7ba200f0  lq          $v0, 0xF0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16789cu; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 240))); }
        // 0x1678a0: 0x7c620060  sq          $v0, 0x60($v1)
        { constexpr uint32_t ps2_gen_pc = 0x1678a0u; WRITE128(ADD32(GPR_U32(ctx, 3), 96), GPR_VEC(ctx, 2)); }
        // 0x1678a4: 0x7ba20100  lq          $v0, 0x100($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1678a4u; SET_GPR_VEC(ctx, 2, READ128(ADD32(GPR_U32(ctx, 29), 256))); }
        // 0x1678a8: 0x7c620070  sq          $v0, 0x70($v1)
        { constexpr uint32_t ps2_gen_pc = 0x1678a8u; WRITE128(ADD32(GPR_U32(ctx, 3), 112), GPR_VEC(ctx, 2)); }
    label_1678ac:
        // 0x1678ac: 0x302d  daddu       $a2, $zero, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
    label_1678b0:
        // 0x1678b0: 0x32820810  andi        $v0, $s4, 0x810
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 20) & (uint64_t)(uint16_t)2064);
        // 0x1678b4: 0x10400010  beqz        $v0, . + 4 + (0x10 << 2)
        {
            const bool branch_taken_0x1678b4 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x1678b8: 0x3c020030  lui         $v0, 0x30 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)48 << 16));
            if (branch_taken_0x1678b4) {
                goto label_1678f8;
            }
        }
        // 0x1678bc: 0x3c03002d  lui         $v1, 0x2D
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)45 << 16));
        // 0x1678c0: 0x2442d610  addiu       $v0, $v0, -0x29F0
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294956560));
        // 0x1678c4: 0x8c647bfc  lw          $a0, 0x7BFC($v1)
        SET_GPR_S32(ctx, 4, (int32_t)FAST_READ32(0x2D7BFCu));
        // 0x1678c8: 0x78460000  lq          $a2, 0x0($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1678c8u; SET_GPR_VEC(ctx, 6, READ128(ADD32(GPR_U32(ctx, 2), 0))); }
        // 0x1678cc: 0x143f78  dsll        $a3, $s4, 29
        SET_GPR_U64(ctx, 7, GPR_U64(ctx, 20) << 29);
        // 0x1678d0: 0x7383f  dsra32      $a3, $a3, 0
        SET_GPR_S64(ctx, 7, GPR_S64(ctx, 7) >> (32 + 0));
        // 0x1678d4: 0x14457e  dsrl32      $t0, $s4, 21
        SET_GPR_U64(ctx, 8, GPR_U64(ctx, 20) >> (32 + 21));
        // 0x1678d8: 0x30e70001  andi        $a3, $a3, 0x1
        SET_GPR_U64(ctx, 7, GPR_U64(ctx, 7) & (uint64_t)(uint16_t)1);
        // 0x1678dc: 0x31080001  andi        $t0, $t0, 0x1
        SET_GPR_U64(ctx, 8, GPR_U64(ctx, 8) & (uint64_t)(uint16_t)1);
        // 0x1678e0: 0xc058022  jal         func_160088
        ctx->pc = 0x1678E0u;
        SET_GPR_U32(ctx, 31, 0x1678E8u);
        // 0x1678e4: 0x26450100  addiu       $a1, $s2, 0x100 (Delay Slot)
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 18), 256));
        ctx->pc = 0x160088u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x160088u, 0x1678E0u, 0x1678E8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1678E8u;
    label_1678e8:
        // 0x1678e8: 0x32830800  andi        $v1, $s4, 0x800
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 20) & (uint64_t)(uint16_t)2048);
        // 0x1678ec: 0x302d  daddu       $a2, $zero, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x1678f0: 0x43300b  movn        $a2, $v0, $v1
        if (GPR_U64(ctx, 3) != 0) SET_GPR_VEC(ctx, 6, GPR_VEC(ctx, 2));
        // 0x1678f4: 0x0  nop
        // NOP
    label_1678f8:
        // 0x1678f8: 0xde4200c0  ld          $v0, 0xC0($s2)
        { constexpr uint32_t ps2_gen_pc = 0x1678f8u; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 18), 192))); }
        // 0x1678fc: 0x3c04ffbf  lui         $a0, 0xFFBF
        SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)65471 << 16));
        // 0x167900: 0x3484ffff  ori         $a0, $a0, 0xFFFF
        SET_GPR_U64(ctx, 4, GPR_U64(ctx, 4) | (uint64_t)(uint16_t)65535);
        // 0x167904: 0x42438  dsll        $a0, $a0, 16
        SET_GPR_U64(ctx, 4, GPR_U64(ctx, 4) << 16);
        // 0x167908: 0x3484ffff  ori         $a0, $a0, 0xFFFF
        SET_GPR_U64(ctx, 4, GPR_U64(ctx, 4) | (uint64_t)(uint16_t)65535);
        // 0x16790c: 0x42438  dsll        $a0, $a0, 16
        SET_GPR_U64(ctx, 4, GPR_U64(ctx, 4) << 16);
        // 0x167910: 0x3484ffff  ori         $a0, $a0, 0xFFFF
        SET_GPR_U64(ctx, 4, GPR_U64(ctx, 4) | (uint64_t)(uint16_t)65535);
        // 0x167914: 0x264500c0  addiu       $a1, $s2, 0xC0
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 18), 192));
        // 0x167918: 0x3c030033  lui         $v1, 0x33
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)51 << 16));
        // 0x16791c: 0x441024  and         $v0, $v0, $a0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & GPR_U64(ctx, 4));
        // 0x167920: 0xac737300  sw          $s3, 0x7300($v1)
        { constexpr uint32_t ps2_gen_pc = 0x167920u; WRITE32(ADD32(GPR_U32(ctx, 3), 29440), GPR_U32(ctx, 19)); }
        // 0x167924: 0xfe4200c0  sd          $v0, 0xC0($s2)
        { constexpr uint32_t ps2_gen_pc = 0x167924u; WRITE64(ADD32(GPR_U32(ctx, 18), 192), GPR_U64(ctx, 2)); }
        // 0x167928: 0xae660004  sw          $a2, 0x4($s3)
        { constexpr uint32_t ps2_gen_pc = 0x167928u; WRITE32(ADD32(GPR_U32(ctx, 19), 4), GPR_U32(ctx, 6)); }
        // 0x16792c: 0xdca20008  ld          $v0, 0x8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x16792cu; SET_GPR_U64(ctx, 2, READ64(ADD32(GPR_U32(ctx, 5), 8))); }
        // 0x167930: 0x7bb00270  lq          $s0, 0x270($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167930u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 624))); }
        // 0x167934: 0x441024  and         $v0, $v0, $a0
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & GPR_U64(ctx, 4));
        // 0x167938: 0x7bb10260  lq          $s1, 0x260($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167938u; SET_GPR_VEC(ctx, 17, READ128(ADD32(GPR_U32(ctx, 29), 608))); }
        // 0x16793c: 0x7bb20250  lq          $s2, 0x250($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16793cu; SET_GPR_VEC(ctx, 18, READ128(ADD32(GPR_U32(ctx, 29), 592))); }
        // 0x167940: 0x7bb30240  lq          $s3, 0x240($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167940u; SET_GPR_VEC(ctx, 19, READ128(ADD32(GPR_U32(ctx, 29), 576))); }
        // 0x167944: 0x7bb40230  lq          $s4, 0x230($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167944u; SET_GPR_VEC(ctx, 20, READ128(ADD32(GPR_U32(ctx, 29), 560))); }
        // 0x167948: 0x7bb50220  lq          $s5, 0x220($sp)
        { constexpr uint32_t ps2_gen_pc = 0x167948u; SET_GPR_VEC(ctx, 21, READ128(ADD32(GPR_U32(ctx, 29), 544))); }
        // 0x16794c: 0xdfbf0210  ld          $ra, 0x210($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16794cu; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 528))); }
        // 0x167950: 0xfca20008  sd          $v0, 0x8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x167950u; WRITE64(ADD32(GPR_U32(ctx, 5), 8), GPR_U64(ctx, 2)); }
        // 0x167954: 0x3e00008  jr          $ra
        ctx->pc = 0x167954u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x167958: 0x27bd0280  addiu       $sp, $sp, 0x280 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 640));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x167954u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x16795Cu;
        // 0x16795c: 0x0  nop
        // NOP
        ctx->pc = 0x167960u;
    }

    // 0x168290: the engine's fromSPR destination chain (tags in the scratchpad) through constant-address DMA register stores, as one scratchpadDirectStart.
    // The recompiler's output (src/runner/sub_00168290_0x168290.cpp) with those stores replaced; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2SprEngine168290(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x1682d0u: goto label_1682d0;
            case 0x1682d8u: goto label_1682d8;
            case 0x168314u: goto label_168314;
            case 0x16831cu: goto label_16831c;
            default: break;
        }

        ctx->pc = 0x168290u;

        // 0x168290: 0x27bdffc0  addiu       $sp, $sp, -0x40
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967232));
        // 0x168294: 0x3c050033  lui         $a1, 0x33
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)51 << 16));
        // 0x168298: 0x7fb00030  sq          $s0, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x168298u; WRITE128(ADD32(GPR_U32(ctx, 29), 48), GPR_VEC(ctx, 16)); }
        // 0x16829c: 0x24030002  addiu       $v1, $zero, 0x2
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
        // 0x1682a0: 0x7fb10020  sq          $s1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1682a0u; WRITE128(ADD32(GPR_U32(ctx, 29), 32), GPR_VEC(ctx, 17)); }
        // 0x1682a4: 0x80802d  daddu       $s0, $a0, $zero
        SET_GPR_U64(ctx, 16, (uint64_t)GPR_U64(ctx, 4) + (uint64_t)GPR_U64(ctx, 0));
        // 0x1682a8: 0x7fb20010  sq          $s2, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1682a8u; WRITE128(ADD32(GPR_U32(ctx, 29), 16), GPR_VEC(ctx, 18)); }
        // 0x1682ac: 0x3c02002d  lui         $v0, 0x2D
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)45 << 16));
        // 0x1682b0: 0x3c110033  lui         $s1, 0x33
        SET_GPR_S32(ctx, 17, (int32_t)((uint32_t)51 << 16));
        // 0x1682b4: 0x3c127000  lui         $s2, 0x7000
        SET_GPR_S32(ctx, 18, (int32_t)((uint32_t)28672 << 16));
        // 0x1682b8: 0xffbf0000  sd          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1682b8u; WRITE64(ADD32(GPR_U32(ctx, 29), 0), GPR_U64(ctx, 31)); }
        // 0x1682bc: 0x24040008  addiu       $a0, $zero, 0x8
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 8));
        // 0x1682c0: 0xac437e90  sw          $v1, 0x7E90($v0)
        do { uint32_t _value = static_cast<uint32_t>(GPR_U32(ctx, 3)); ps2TraceGuestWrite(rdram, 0x2D7E90u, 4u, _value, 0u, "WRITE32", ctx); FAST_WRITE32(0x2D7E90u, _value); } while (0);
        // 0x1682c4: 0xaca072ec  sw          $zero, 0x72EC($a1)
        do { uint32_t _value = static_cast<uint32_t>(GPR_U32(ctx, 0)); ps2TraceGuestWrite(rdram, 0x3372ECu, 4u, _value, 0u, "WRITE32", ctx); FAST_WRITE32(0x3372ECu, _value); } while (0);
        // 0x1682c8: 0xc0b40f4  jal         func_2D03D0
        ctx->pc = 0x1682C8u;
        SET_GPR_U32(ctx, 31, 0x1682D0u);
        ctx->pc = 0x1682CCu;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x1682C8u;
        // 0x1682cc: 0xae3272e8  sw          $s2, 0x72E8($s1) (Delay Slot)
        WRITE32(ADD32(GPR_U32(ctx, 17), 29416), GPR_U32(ctx, 18));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2D03D0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2D03D0u, 0x1682C8u, 0x1682D0u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1682D0u;
    label_1682d0:
        // 0x1682d0: 0xc0b3ee8  jal         func_2CFBA0
        ctx->pc = 0x1682D0u;
        SET_GPR_U32(ctx, 31, 0x1682D8u);
        // 0x1682d4: 0x202d  daddu       $a0, $zero, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2CFBA0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2CFBA0u, 0x1682D0u, 0x1682D8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1682D8u;
    label_1682d8:
        // 0x1682d8: 0x8e0400d4  lw          $a0, 0xD4($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1682d8u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 212))); }
        // 0x1682dc: 0x8e030044  lw          $v1, 0x44($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1682dcu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 68))); }
        // 0x1682e0: 0x2402000c  addiu       $v0, $zero, 0xC
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 12));
        // 0x1682e4: 0x621818  mult        $v1, $v1, $v0
        { int64_t result = (int64_t)GPR_S32(ctx, 3) * (int64_t)GPR_S32(ctx, 2); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 3, (int32_t)result); }
        // 0x1682e8: 0x42080  sll         $a0, $a0, 2
        SET_GPR_S32(ctx, 4, (int32_t)SLL32(GPR_U32(ctx, 4), 2));
        // 0x1682ec: 0x8e020024  lw          $v0, 0x24($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1682ecu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 36))); }
        // 0x1682f0: 0x431021  addu        $v0, $v0, $v1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
        // 0x1682f4: 0x8c420000  lw          $v0, 0x0($v0)
        { constexpr uint32_t ps2_gen_pc = 0x1682f4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 0))); }
        // 0x1682f8: 0x822021  addu        $a0, $a0, $v0
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 4), GPR_U32(ctx, 2)));
        // 0x1682fc: 0x8c830000  lw          $v1, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x1682fcu; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 0))); }
        // 0x168300: 0x8c620020  lw          $v0, 0x20($v1)
        { constexpr uint32_t ps2_gen_pc = 0x168300u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 3), 32))); }
        // 0x168304: 0x84440018  lh          $a0, 0x18($v0)
        { constexpr uint32_t ps2_gen_pc = 0x168304u; SET_GPR_S32(ctx, 4, (int16_t)READ16(ADD32(GPR_U32(ctx, 2), 24))); }
        // 0x168308: 0x8c42001c  lw          $v0, 0x1C($v0)
        { constexpr uint32_t ps2_gen_pc = 0x168308u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 28))); }
        // 0x16830c: 0x40f809  jalr        $v0
        ctx->pc = 0x16830Cu;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 2);
            SET_GPR_U32(ctx, 31, 0x168314u);
            // 0x168310: 0x642021  addu        $a0, $v1, $a0 (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 3), GPR_U32(ctx, 4)));
            ctx->pc = jumpTarget;
            if (!runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x16830Cu, 0x168314u, PS2Runtime::GuestBranchKind::IndirectCall, "JALR")) {
                return;
            }
        }
        ctx->pc = 0x168314u;
    label_168314:
        // 0x168314: 0xc0b40da  jal         func_2D0368
        ctx->pc = 0x168314u;
        SET_GPR_U32(ctx, 31, 0x16831Cu);
        // 0x168318: 0x24040008  addiu       $a0, $zero, 0x8 (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 8));
        ctx->pc = 0x2D0368u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2D0368u, 0x168314u, 0x16831Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x16831Cu;
    label_16831c:
        // 0x16831c: 0x8e2472e8  lw          $a0, 0x72E8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x16831cu; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 29416))); }
        // 0x168320: 0x10920013  beq         $a0, $s2, . + 4 + (0x13 << 2)
        {
            const bool branch_taken_0x168320 = (GPR_U64(ctx, 4) == GPR_U64(ctx, 18));
            // 0x168324: 0x3c037000  lui         $v1, 0x7000 (Delay Slot)
            SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)28672 << 16));
            if (branch_taken_0x168320) {
                goto label_168370;
            }
        }
        // 0x168328: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x16832c: 0xfc830000  sd          $v1, 0x0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x16832cu; WRITE64(ADD32(GPR_U32(ctx, 4), 0), GPR_U64(ctx, 3)); }
        // 0x168330: 0x3442e010  ori         $v0, $v0, 0xE010
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)57360);
        // 0x168334: 0x24040100  addiu       $a0, $zero, 0x100
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 256));
        // 0x168338: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x16833c: 0x8e2572e8  lw          $a1, 0x72E8($s1)
        { constexpr uint32_t ps2_gen_pc = 0x16833cu; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 29416))); }
        // 0x168340: 0x3463d080  ori         $v1, $v1, 0xD080
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)53376);
        // 0x168344: 0xac440000  sw          $a0, 0x0($v0)
        ctx->pc = 0x168344u;
        /* direct: D_STAT clear not needed */
        // 0x168348: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x16834c: 0xac720000  sw          $s2, 0x0($v1)
        ctx->pc = 0x16834cu;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D080u, GPR_U32(ctx, 18)); /* direct: SADR in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x168350: 0x3442d020  ori         $v0, $v0, 0xD020
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)53280);
        // 0x168354: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x168358: 0xac400000  sw          $zero, 0x0($v0)
        ctx->pc = 0x168358u;
        if (g_gow2SprCheck) (void)runtime->memory().eeDmaStore(0x1000D020u, GPR_U32(ctx, 0)); /* direct: QWC in the start call below (latched only for GOW_SPR_CHECK) */
        // 0x16835c: 0x3463d000  ori         $v1, $v1, 0xD000
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)53248);
        // 0x168360: 0x24020104  addiu       $v0, $zero, 0x104
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 260));
        // 0x168364: 0xfca00008  sd          $zero, 0x8($a1)
        { constexpr uint32_t ps2_gen_pc = 0x168364u; WRITE64(ADD32(GPR_U32(ctx, 5), 8), GPR_U64(ctx, 0)); }
        // 0x168368: 0xac620000  sw          $v0, 0x0($v1)
        ctx->pc = 0x168368u;
        (void)runtime->memory().scratchpadDirectStart(true, GPR_U32(ctx, 2), 0u, GPR_U32(ctx, 18), GPR_U32(ctx, 0)); // direct: fromSPR
        // 0x16836c: 0x0  nop
        // NOP
    label_168370:
        // 0x168370: 0x7bb00030  lq          $s0, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x168370u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 48))); }
        // 0x168374: 0x7bb10020  lq          $s1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x168374u; SET_GPR_VEC(ctx, 17, READ128(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x168378: 0x7bb20010  lq          $s2, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x168378u; SET_GPR_VEC(ctx, 18, READ128(ADD32(GPR_U32(ctx, 29), 16))); }
        // 0x16837c: 0xdfbf0000  ld          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x16837cu; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x168380: 0x3e00008  jr          $ra
        ctx->pc = 0x168380u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x168384: 0x27bd0040  addiu       $sp, $sp, 0x40 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 64));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x168380u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x168388u;
    }

    void installDirectHardware4(PS2Runtime &runtime)
    {
        // GOW_DIRECT_SPR=0: the engine's scratchpad copies on the register path (oracle)
        if (const char *v = std::getenv("GOW_DIRECT_SPR"); v && v[0] == '0')
        {
            std::fprintf(stderr, "[gow2-hw] GOW_DIRECT_SPR=0: engine scratchpad copies on the register path\n");
            return;
        }
        for (const uint32_t address : {0x00101808u, 0x00101898u, 0x001018B0u, 0x001018F0u})
            runtime.replaceFunction(address, gow2SprEngine101808);
        for (const uint32_t address : {0x00118FE0u, 0x00119088u})
            runtime.replaceFunction(address, gow2SprEngine118FE0);
        for (const uint32_t address : {0x00119960u, 0x001199F8u, 0x00119A10u})
            runtime.replaceFunction(address, gow2SprEngine119960);
        for (const uint32_t address : {0x0012B930u, 0x0012B96Cu, 0x0012BB0Cu, 0x0012BB70u, 0x0012BB80u, 0x0012BC04u, 0x0012BC68u, 0x0012BC9Cu, 0x0012BCE8u, 0x0012BCF8u, 0x0012BD78u, 0x0012BE20u, 0x0012BE88u, 0x0012BE98u, 0x0012BF18u})
            runtime.replaceFunction(address, gow2SprEngine12B930);
        for (const uint32_t address : {0x00167048u, 0x001670BCu, 0x001671BCu, 0x001671E8u, 0x00167250u, 0x001672A4u, 0x00167354u, 0x001673C0u, 0x00167610u, 0x0016762Cu, 0x00167670u, 0x001676B0u, 0x00167784u, 0x001677A0u, 0x0016782Cu, 0x001678E8u})
            runtime.replaceFunction(address, gow2SprEngine167048);
        for (const uint32_t address : {0x00168290u, 0x001682D0u, 0x001682D8u, 0x00168314u, 0x0016831Cu})
            runtime.replaceFunction(address, gow2SprEngine168290);
    }
#endif

#ifdef PS2X_DIRECT_HW

    // 0x191CA0: the movie decoder's IPU stop (D_ENABLEW suspend, IPU_FROM / IPU_TO CHCR and QWC = 0, resume): the native MPEG
    // decoder runs no IPU transfer and DMA is never suspended, so there is nothing to stop.
    // The recompiler's output (src/runner/sub_00191CA0_0x191ca0.cpp) with those accesses replaced; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2MovieIpuStop(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x191d00u: goto label_191d00;
            case 0x191d50u: goto label_191d50;
            case 0x191d60u: goto label_191d60;
            case 0x191d6cu: goto label_191d6c;
            case 0x191d80u: goto label_191d80;
            case 0x191e40u: goto label_191e40;
            case 0x191e48u: goto label_191e48;
            case 0x191e74u: goto label_191e74;
            case 0x191e94u: goto label_191e94;
            case 0x191ea4u: goto label_191ea4;
            case 0x191eb8u: goto label_191eb8;
            case 0x191ec0u: goto label_191ec0;
            case 0x191ec8u: goto label_191ec8;
            case 0x191f98u: goto label_191f98;
            case 0x191fb0u: goto label_191fb0;
            case 0x191fd4u: goto label_191fd4;
            case 0x191fecu: goto label_191fec;
            case 0x192004u: goto label_192004;
            case 0x192018u: goto label_192018;
            case 0x192028u: goto label_192028;
            case 0x192070u: goto label_192070;
            case 0x1920a0u: goto label_1920a0;
            case 0x1920f4u: goto label_1920f4;
            case 0x192138u: goto label_192138;
            case 0x192174u: goto label_192174;
            case 0x19219cu: goto label_19219c;
            case 0x1921d8u: goto label_1921d8;
            case 0x192210u: goto label_192210;
            case 0x192220u: goto label_192220;
            default: break;
        }

        ctx->pc = 0x191ca0u;

        // 0x191ca0: 0x27bdff50  addiu       $sp, $sp, -0xB0
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967120));
        // 0x191ca4: 0x3c020033  lui         $v0, 0x33
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
        // 0x191ca8: 0x7fb000a0  sq          $s0, 0xA0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191ca8u; WRITE128(ADD32(GPR_U32(ctx, 29), 160), GPR_VEC(ctx, 16)); }
        // 0x191cac: 0xa0802d  daddu       $s0, $a1, $zero
        SET_GPR_U64(ctx, 16, (uint64_t)GPR_U64(ctx, 5) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191cb0: 0x7fb10090  sq          $s1, 0x90($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191cb0u; WRITE128(ADD32(GPR_U32(ctx, 29), 144), GPR_VEC(ctx, 17)); }
        // 0x191cb4: 0x7fb20080  sq          $s2, 0x80($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191cb4u; WRITE128(ADD32(GPR_U32(ctx, 29), 128), GPR_VEC(ctx, 18)); }
        // 0x191cb8: 0x100882d  daddu       $s1, $t0, $zero
        SET_GPR_U64(ctx, 17, (uint64_t)GPR_U64(ctx, 8) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191cbc: 0x7fb30070  sq          $s3, 0x70($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191cbcu; WRITE128(ADD32(GPR_U32(ctx, 29), 112), GPR_VEC(ctx, 19)); }
        // 0x191cc0: 0x80902d  daddu       $s2, $a0, $zero
        SET_GPR_U64(ctx, 18, (uint64_t)GPR_U64(ctx, 4) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191cc4: 0x7fb40060  sq          $s4, 0x60($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191cc4u; WRITE128(ADD32(GPR_U32(ctx, 29), 96), GPR_VEC(ctx, 20)); }
        // 0x191cc8: 0xe0982d  daddu       $s3, $a3, $zero
        SET_GPR_U64(ctx, 19, (uint64_t)GPR_U64(ctx, 7) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191ccc: 0x7fb50050  sq          $s5, 0x50($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191cccu; WRITE128(ADD32(GPR_U32(ctx, 29), 80), GPR_VEC(ctx, 21)); }
        // 0x191cd0: 0xc0a02d  daddu       $s4, $a2, $zero
        SET_GPR_U64(ctx, 20, (uint64_t)GPR_U64(ctx, 6) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191cd4: 0x7fb60040  sq          $s6, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191cd4u; WRITE128(ADD32(GPR_U32(ctx, 29), 64), GPR_VEC(ctx, 22)); }
        // 0x191cd8: 0x160a82d  daddu       $s5, $t3, $zero
        SET_GPR_U64(ctx, 21, (uint64_t)GPR_U64(ctx, 11) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191cdc: 0x7fb70030  sq          $s7, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191cdcu; WRITE128(ADD32(GPR_U32(ctx, 29), 48), GPR_VEC(ctx, 23)); }
        // 0x191ce0: 0x140b02d  daddu       $s6, $t2, $zero
        SET_GPR_U64(ctx, 22, (uint64_t)GPR_U64(ctx, 10) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191ce4: 0x7fbe0020  sq          $fp, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191ce4u; WRITE128(ADD32(GPR_U32(ctx, 29), 32), GPR_VEC(ctx, 30)); }
        // 0x191ce8: 0x120b82d  daddu       $s7, $t1, $zero
        SET_GPR_U64(ctx, 23, (uint64_t)GPR_U64(ctx, 9) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191cec: 0xffbf0010  sd          $ra, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191cecu; WRITE64(ADD32(GPR_U32(ctx, 29), 16), GPR_U64(ctx, 31)); }
        // 0x191cf0: 0xac507700  sw          $s0, 0x7700($v0)
        do { uint32_t _value = static_cast<uint32_t>(GPR_U32(ctx, 16)); ps2TraceGuestWrite(rdram, 0x337700u, 4u, _value, 0u, "WRITE32", ctx); FAST_WRITE32(0x337700u, _value); } while (0);
        // 0x191cf4: 0xafa00000  sw          $zero, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191cf4u; WRITE32(ADD32(GPR_U32(ctx, 29), 0), GPR_U32(ctx, 0)); }
        // 0x191cf8: 0xc0b5366  jal         func_2D4D98
        ctx->pc = 0x191CF8u;
        SET_GPR_U32(ctx, 31, 0x191D00u);
        ctx->pc = 0x191CFCu;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x191CF8u;
        // 0x191cfc: 0x8fbe00c8  lw          $fp, 0xC8($sp) (Delay Slot)
        SET_GPR_S32(ctx, 30, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 200)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x2D4D98u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2D4D98u, 0x191CF8u, 0x191D00u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191D00u;
    label_191d00:
        // 0x191d00: 0x3c051000  lui         $a1, 0x1000
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)4096 << 16));
        // 0x191d04: 0x3c030001  lui         $v1, 0x1
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)1 << 16));
        // 0x191d08: 0x34a5f590  ori         $a1, $a1, 0xF590
        SET_GPR_U64(ctx, 5, GPR_U64(ctx, 5) | (uint64_t)(uint16_t)62864);
        // 0x191d0c: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x191d10: 0xaca30000  sw          $v1, 0x0($a1)
        ctx->pc = 0x191d10u;
        /* direct: D_ENABLEW store not needed */
        // 0x191d14: 0x3442b000  ori         $v0, $v0, 0xB000
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)45056);
        // 0x191d18: 0x3c031000  lui         $v1, 0x1000
        SET_GPR_S32(ctx, 3, (int32_t)((uint32_t)4096 << 16));
        // 0x191d1c: 0xac400000  sw          $zero, 0x0($v0)
        ctx->pc = 0x191d1cu;
        /* direct: IPU_FROM CHCR store not needed */
        // 0x191d20: 0x3463b020  ori         $v1, $v1, 0xB020
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | (uint64_t)(uint16_t)45088);
        // 0x191d24: 0x3c041000  lui         $a0, 0x1000
        SET_GPR_S32(ctx, 4, (int32_t)((uint32_t)4096 << 16));
        // 0x191d28: 0xac600000  sw          $zero, 0x0($v1)
        ctx->pc = 0x191d28u;
        /* direct: IPU_FROM QWC store not needed */
        // 0x191d2c: 0x3484b400  ori         $a0, $a0, 0xB400
        SET_GPR_U64(ctx, 4, GPR_U64(ctx, 4) | (uint64_t)(uint16_t)46080);
        // 0x191d30: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x191d34: 0xac800000  sw          $zero, 0x0($a0)
        ctx->pc = 0x191d34u;
        /* direct: IPU_TO CHCR store not needed */
        // 0x191d38: 0x3442b420  ori         $v0, $v0, 0xB420
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)46112);
        // 0x191d3c: 0xac400000  sw          $zero, 0x0($v0)
        ctx->pc = 0x191d3cu;
        /* direct: IPU_TO QWC store not needed */
        // 0x191d40: 0xaca00000  sw          $zero, 0x0($a1)
        ctx->pc = 0x191d40u;
        /* direct: D_ENABLEW store not needed */
        // 0x191d44: 0xf  sync
        ctx->pc = 0x191d44u;
        // SYNC instruction - memory barrier
    // In recompiled code, we don't need explicit memory barriers
        // 0x191d48: 0xc0b537a  jal         func_2D4DE8
        ctx->pc = 0x191D48u;
        SET_GPR_U32(ctx, 31, 0x191D50u);
        ctx->pc = 0x2D4DE8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2D4DE8u, 0x191D48u, 0x191D50u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191D50u;
    label_191d50:
        // 0x191d50: 0x1240001c  beqz        $s2, . + 4 + (0x1C << 2)
        {
            const bool branch_taken_0x191d50 = (GPR_U64(ctx, 18) == GPR_U64(ctx, 0));
            ctx->pc = 0x191D54u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191D50u;
            // 0x191d54: 0xae000154  sw          $zero, 0x154($s0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 16), 340), GPR_U32(ctx, 0));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191d50) {
                goto label_191dc4;
            }
        }
        // 0x191d58: 0xc0b3ee8  jal         func_2CFBA0
        ctx->pc = 0x191D58u;
        SET_GPR_U32(ctx, 31, 0x191D60u);
        // 0x191d5c: 0x202d  daddu       $a0, $zero, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2CFBA0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2CFBA0u, 0x191D58u, 0x191D60u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191D60u;
    label_191d60:
        // 0x191d60: 0x24040040  addiu       $a0, $zero, 0x40
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 64));
        // 0x191d64: 0xc064654  jal         func_191950
        ctx->pc = 0x191D64u;
        SET_GPR_U32(ctx, 31, 0x191D6Cu);
        // 0x191d68: 0x24054000  addiu       $a1, $zero, 0x4000 (Delay Slot)
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 16384));
        ctx->pc = 0x191950u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x191950u, 0x191D64u, 0x191D6Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191D6Cu;
    label_191d6c:
        // 0x191d6c: 0x10400036  beqz        $v0, . + 4 + (0x36 << 2)
        {
            const bool branch_taken_0x191d6c = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            ctx->pc = 0x191D70u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191D6Cu;
            // 0x191d70: 0xae020048  sw          $v0, 0x48($s0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 16), 72), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191d6c) {
                goto label_191e48;
            }
        }
        // 0x191d74: 0x24040040  addiu       $a0, $zero, 0x40
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 64));
        // 0x191d78: 0xc064654  jal         func_191950
        ctx->pc = 0x191D78u;
        SET_GPR_U32(ctx, 31, 0x191D80u);
        // 0x191d7c: 0x3c050004  lui         $a1, 0x4 (Delay Slot)
        SET_GPR_S32(ctx, 5, (int32_t)((uint32_t)4 << 16));
        ctx->pc = 0x191950u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x191950u, 0x191D78u, 0x191D80u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191D80u;
    label_191d80:
        // 0x191d80: 0x10400031  beqz        $v0, . + 4 + (0x31 << 2)
        {
            const bool branch_taken_0x191d80 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            ctx->pc = 0x191D84u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191D80u;
            // 0x191d84: 0xae0200e8  sw          $v0, 0xE8($s0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 16), 232), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191d80) {
                goto label_191e48;
            }
        }
        // 0x191d88: 0xae150060  sw          $s5, 0x60($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191d88u; WRITE32(ADD32(GPR_U32(ctx, 16), 96), GPR_U32(ctx, 21)); }
        // 0x191d8c: 0x3c020004  lui         $v0, 0x4
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4 << 16));
        // 0x191d90: 0xae160064  sw          $s6, 0x64($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191d90u; WRITE32(ADD32(GPR_U32(ctx, 16), 100), GPR_U32(ctx, 22)); }
        // 0x191d94: 0xae170148  sw          $s7, 0x148($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191d94u; WRITE32(ADD32(GPR_U32(ctx, 16), 328), GPR_U32(ctx, 23)); }
        // 0x191d98: 0xae0200ec  sw          $v0, 0xEC($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191d98u; WRITE32(ADD32(GPR_U32(ctx, 16), 236), GPR_U32(ctx, 2)); }
        // 0x191d9c: 0x8fa200c0  lw          $v0, 0xC0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191d9cu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 192))); }
        // 0x191da0: 0xae02006c  sw          $v0, 0x6C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191da0u; WRITE32(ADD32(GPR_U32(ctx, 16), 108), GPR_U32(ctx, 2)); }
        // 0x191da4: 0x8fa200b0  lw          $v0, 0xB0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191da4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 176))); }
        // 0x191da8: 0xae14013c  sw          $s4, 0x13C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191da8u; WRITE32(ADD32(GPR_U32(ctx, 16), 316), GPR_U32(ctx, 20)); }
        // 0x191dac: 0xae020068  sw          $v0, 0x68($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191dacu; WRITE32(ADD32(GPR_U32(ctx, 16), 104), GPR_U32(ctx, 2)); }
        // 0x191db0: 0xae130140  sw          $s3, 0x140($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191db0u; WRITE32(ADD32(GPR_U32(ctx, 16), 320), GPR_U32(ctx, 19)); }
        // 0x191db4: 0xae110144  sw          $s1, 0x144($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191db4u; WRITE32(ADD32(GPR_U32(ctx, 16), 324), GPR_U32(ctx, 17)); }
        // 0x191db8: 0xae1e014c  sw          $fp, 0x14C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191db8u; WRITE32(ADD32(GPR_U32(ctx, 16), 332), GPR_U32(ctx, 30)); }
        // 0x191dbc: 0x8fa400b8  lw          $a0, 0xB8($sp)
        { constexpr uint32_t ps2_gen_pc = 0x191dbcu; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 184))); }
        // 0x191dc0: 0xae040150  sw          $a0, 0x150($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191dc0u; WRITE32(ADD32(GPR_U32(ctx, 16), 336), GPR_U32(ctx, 4)); }
    label_191dc4:
        // 0x191dc4: 0x8e0200e8  lw          $v0, 0xE8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191dc4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 232))); }
        // 0x191dc8: 0xae00004c  sw          $zero, 0x4C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191dc8u; WRITE32(ADD32(GPR_U32(ctx, 16), 76), GPR_U32(ctx, 0)); }
        // 0x191dcc: 0x24430040  addiu       $v1, $v0, 0x40
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 2), 64));
        // 0x191dd0: 0xae0200f4  sw          $v0, 0xF4($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191dd0u; WRITE32(ADD32(GPR_U32(ctx, 16), 244), GPR_U32(ctx, 2)); }
        // 0x191dd4: 0xae0300f8  sw          $v1, 0xF8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191dd4u; WRITE32(ADD32(GPR_U32(ctx, 16), 248), GPR_U32(ctx, 3)); }
        // 0x191dd8: 0x12200021  beqz        $s1, . + 4 + (0x21 << 2)
        {
            const bool branch_taken_0x191dd8 = (GPR_U64(ctx, 17) == GPR_U64(ctx, 0));
            ctx->pc = 0x191DDCu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191DD8u;
            // 0x191ddc: 0xae0300f0  sw          $v1, 0xF0($s0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 16), 240), GPR_U32(ctx, 3));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191dd8) {
                goto label_191e60;
            }
        }
        // 0x191de0: 0x1240001b  beqz        $s2, . + 4 + (0x1B << 2)
        {
            const bool branch_taken_0x191de0 = (GPR_U64(ctx, 18) == GPR_U64(ctx, 0));
            // 0x191de4: 0x24020002  addiu       $v0, $zero, 0x2 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
            if (branch_taken_0x191de0) {
                goto label_191e50;
            }
        }
        // 0x191de8: 0x8e030144  lw          $v1, 0x144($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191de8u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 324))); }
        // 0x191dec: 0x1062000c  beq         $v1, $v0, . + 4 + (0xC << 2)
        {
            const bool branch_taken_0x191dec = (GPR_U64(ctx, 3) == GPR_U64(ctx, 2));
            // 0x191df0: 0x28620003  slti        $v0, $v1, 0x3 (Delay Slot)
            SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 3) < (int64_t)(int32_t)3) ? 1 : 0);
            if (branch_taken_0x191dec) {
                goto label_191e20;
            }
        }
        // 0x191df4: 0x10400005  beqz        $v0, . + 4 + (0x5 << 2)
        {
            const bool branch_taken_0x191df4 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x191df8: 0x24020001  addiu       $v0, $zero, 0x1 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
            if (branch_taken_0x191df4) {
                goto label_191e0c;
            }
        }
        // 0x191dfc: 0x1062000a  beq         $v1, $v0, . + 4 + (0xA << 2)
        {
            const bool branch_taken_0x191dfc = (GPR_U64(ctx, 3) == GPR_U64(ctx, 2));
            // 0x191e00: 0x3c020001  lui         $v0, 0x1 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)1 << 16));
            if (branch_taken_0x191dfc) {
                goto label_191e28;
            }
        }
        // 0x191e04: 0x1000000c  b           . + 4 + (0xC << 2)
        {
            const bool branch_taken_0x191e04 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x191E08u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191E04u;
            // 0x191e08: 0x8e050100  lw          $a1, 0x100($s0) (Delay Slot)
            SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 256)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191e04) {
                goto label_191e38;
            }
        }
    label_191e0c:
        // 0x191e0c: 0x24020003  addiu       $v0, $zero, 0x3
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 3));
        // 0x191e10: 0x10620005  beq         $v1, $v0, . + 4 + (0x5 << 2)
        {
            const bool branch_taken_0x191e10 = (GPR_U64(ctx, 3) == GPR_U64(ctx, 2));
            // 0x191e14: 0x3c020001  lui         $v0, 0x1 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)1 << 16));
            if (branch_taken_0x191e10) {
                goto label_191e28;
            }
        }
        // 0x191e18: 0x10000007  b           . + 4 + (0x7 << 2)
        {
            const bool branch_taken_0x191e18 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x191E1Cu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191E18u;
            // 0x191e1c: 0x8e050100  lw          $a1, 0x100($s0) (Delay Slot)
            SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 256)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191e18) {
                goto label_191e38;
            }
        }
    label_191e20:
        // 0x191e20: 0x10000002  b           . + 4 + (0x2 << 2)
        {
            const bool branch_taken_0x191e20 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x191e24: 0x34028000  ori         $v0, $zero, 0x8000 (Delay Slot)
            SET_GPR_U64(ctx, 2, GPR_U64(ctx, 0) | (uint64_t)(uint16_t)32768);
            if (branch_taken_0x191e20) {
                goto label_191e2c;
            }
        }
    label_191e28:
        // 0x191e28: 0x34429000  ori         $v0, $v0, 0x9000
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)36864);
    label_191e2c:
        // 0x191e2c: 0xae020100  sw          $v0, 0x100($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191e2cu; WRITE32(ADD32(GPR_U32(ctx, 16), 256), GPR_U32(ctx, 2)); }
        // 0x191e30: 0x8e050100  lw          $a1, 0x100($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191e30u; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 256))); }
        // 0x191e34: 0x0  nop
        // NOP
    label_191e38:
        // 0x191e38: 0xc064654  jal         func_191950
        ctx->pc = 0x191E38u;
        SET_GPR_U32(ctx, 31, 0x191E40u);
        // 0x191e3c: 0x24040040  addiu       $a0, $zero, 0x40 (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 64));
        ctx->pc = 0x191950u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x191950u, 0x191E38u, 0x191E40u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191E40u;
    label_191e40:
        // 0x191e40: 0x14400004  bnez        $v0, . + 4 + (0x4 << 2)
        {
            const bool branch_taken_0x191e40 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x191E44u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191E40u;
            // 0x191e44: 0xae0200fc  sw          $v0, 0xFC($s0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 16), 252), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191e40) {
                goto label_191e54;
            }
        }
    label_191e48:
        // 0x191e48: 0x100000f6  b           . + 4 + (0xF6 << 2)
        {
            const bool branch_taken_0x191e48 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x191e4c: 0x102d  daddu       $v0, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 2, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x191e48) {
                goto label_192224;
            }
        }
    label_191e50:
        // 0x191e50: 0xae000100  sw          $zero, 0x100($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191e50u; WRITE32(ADD32(GPR_U32(ctx, 16), 256), GPR_U32(ctx, 0)); }
    label_191e54:
        // 0x191e54: 0xae000104  sw          $zero, 0x104($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191e54u; WRITE32(ADD32(GPR_U32(ctx, 16), 260), GPR_U32(ctx, 0)); }
        // 0x191e58: 0xae000108  sw          $zero, 0x108($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191e58u; WRITE32(ADD32(GPR_U32(ctx, 16), 264), GPR_U32(ctx, 0)); }
        // 0x191e5c: 0xae000138  sw          $zero, 0x138($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191e5cu; WRITE32(ADD32(GPR_U32(ctx, 16), 312), GPR_U32(ctx, 0)); }
    label_191e60:
        // 0x191e60: 0x8e020064  lw          $v0, 0x64($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191e60u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 100))); }
        // 0x191e64: 0x50400004  beql        $v0, $zero, . + 4 + (0x4 << 2)
        {
            const bool branch_taken_0x191e64 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            if (branch_taken_0x191e64) {
                ctx->pc = 0x191E68u;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x191E64u;
                // 0x191e68: 0xae000054  sw          $zero, 0x54($s0) (Delay Slot)
                WRITE32(ADD32(GPR_U32(ctx, 16), 84), GPR_U32(ctx, 0));
                ctx->in_delay_slot = false;
                goto label_191e78;
            }
        }
        // 0x191e6c: 0x40f809  jalr        $v0
        ctx->pc = 0x191E6Cu;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 2);
            SET_GPR_U32(ctx, 31, 0x191E74u);
            ctx->pc = 0x191E70u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191E6Cu;
            // 0x191e70: 0x8fa400b0  lw          $a0, 0xB0($sp) (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 176)));
            ctx->in_delay_slot = false;
            ctx->pc = jumpTarget;
            if (!runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x191E6Cu, 0x191E74u, PS2Runtime::GuestBranchKind::IndirectCall, "JALR")) {
                return;
            }
        }
        ctx->pc = 0x191E74u;
    label_191e74:
        // 0x191e74: 0xae000054  sw          $zero, 0x54($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191e74u; WRITE32(ADD32(GPR_U32(ctx, 16), 84), GPR_U32(ctx, 0)); }
    label_191e78:
        // 0x191e78: 0x12400011  beqz        $s2, . + 4 + (0x11 << 2)
        {
            const bool branch_taken_0x191e78 = (GPR_U64(ctx, 18) == GPR_U64(ctx, 0));
            // 0x191e7c: 0xa82d  daddu       $s5, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 21, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x191e78) {
                goto label_191ec0;
            }
        }
        // 0x191e80: 0x24020001  addiu       $v0, $zero, 0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x191e84: 0x1682000e  bne         $s4, $v0, . + 4 + (0xE << 2)
        {
            const bool branch_taken_0x191e84 = (GPR_U64(ctx, 20) != GPR_U64(ctx, 2));
            if (branch_taken_0x191e84) {
                goto label_191ec0;
            }
        }
        // 0x191e8c: 0xc052dac  jal         func_14B6B0
        ctx->pc = 0x191E8Cu;
        SET_GPR_U32(ctx, 31, 0x191E94u);
        ctx->pc = 0x14B6B0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x14B6B0u, 0x191E8Cu, 0x191E94u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191E94u;
    label_191e94:
        // 0x191e94: 0x40202d  daddu       $a0, $v0, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191e98: 0x24052800  addiu       $a1, $zero, 0x2800
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 10240));
        // 0x191e9c: 0xc052cca  jal         func_14B328
        ctx->pc = 0x191E9Cu;
        SET_GPR_U32(ctx, 31, 0x191EA4u);
        // 0x191ea0: 0x24060080  addiu       $a2, $zero, 0x80 (Delay Slot)
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 0), 128));
        ctx->pc = 0x14B328u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x14B328u, 0x191E9Cu, 0x191EA4u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191EA4u;
    label_191ea4:
        // 0x191ea4: 0x40a82d  daddu       $s5, $v0, $zero
        SET_GPR_U64(ctx, 21, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191ea8: 0x200202d  daddu       $a0, $s0, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191eac: 0x2a0282d  daddu       $a1, $s5, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 21) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191eb0: 0xc0aacf8  jal         func_2AB3E0
        ctx->pc = 0x191EB0u;
        SET_GPR_U32(ctx, 31, 0x191EB8u);
        // 0x191eb4: 0x24062800  addiu       $a2, $zero, 0x2800 (Delay Slot)
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 0), 10240));
        ctx->pc = 0x2AB3E0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AB3E0u, 0x191EB0u, 0x191EB8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191EB8u;
    label_191eb8:
        // 0x191eb8: 0xc0649e4  jal         func_192790
        ctx->pc = 0x191EB8u;
        SET_GPR_U32(ctx, 31, 0x191EC0u);
        ctx->pc = 0x191EBCu;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x191EB8u;
        // 0x191ebc: 0x8e040148  lw          $a0, 0x148($s0) (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 328)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x192790u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x192790u, 0x191EB8u, 0x191EC0u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191EC0u;
    label_191ec0:
        // 0x191ec0: 0xc064b48  jal         func_192D20
        ctx->pc = 0x191EC0u;
        SET_GPR_U32(ctx, 31, 0x191EC8u);
        // 0x191ec4: 0x24040001  addiu       $a0, $zero, 0x1 (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        ctx->pc = 0x192D20u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x192D20u, 0x191EC0u, 0x191EC8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191EC8u;
    label_191ec8:
        // 0x191ec8: 0x1040ffdf  beqz        $v0, . + 4 + (-0x21 << 2)
        {
            const bool branch_taken_0x191ec8 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x191ecc: 0x2e650002  sltiu       $a1, $s3, 0x2 (Delay Slot)
            SET_GPR_U64(ctx, 5, ((uint64_t)GPR_U64(ctx, 19) < (uint64_t)(int64_t)(int32_t)2) ? 1 : 0);
            if (branch_taken_0x191ec8) {
                ctx->pc = 0x191E48u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_191e48;
            }
        }
        // 0x191ed0: 0x10a0000e  beqz        $a1, . + 4 + (0xE << 2)
        {
            const bool branch_taken_0x191ed0 = (GPR_U64(ctx, 5) == GPR_U64(ctx, 0));
            if (branch_taken_0x191ed0) {
                goto label_191f0c;
            }
        }
        // 0x191ed8: 0x12400009  beqz        $s2, . + 4 + (0x9 << 2)
        {
            const bool branch_taken_0x191ed8 = (GPR_U64(ctx, 18) == GPR_U64(ctx, 0));
            ctx->pc = 0x191EDCu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191ED8u;
            // 0x191edc: 0x8e0200f8  lw          $v0, 0xF8($s0) (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 248)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191ed8) {
                goto label_191f00;
            }
        }
        // 0x191ee0: 0x94430008  lhu         $v1, 0x8($v0)
        { constexpr uint32_t ps2_gen_pc = 0x191ee0u; SET_GPR_ZE32(ctx, 3, (uint16_t)READ16(ADD32(GPR_U32(ctx, 2), 8))); }
        // 0x191ee4: 0x9444000a  lhu         $a0, 0xA($v0)
        { constexpr uint32_t ps2_gen_pc = 0x191ee4u; SET_GPR_ZE32(ctx, 4, (uint16_t)READ16(ADD32(GPR_U32(ctx, 2), 10))); }
        // 0x191ee8: 0xae030058  sw          $v1, 0x58($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191ee8u; WRITE32(ADD32(GPR_U32(ctx, 16), 88), GPR_U32(ctx, 3)); }
        // 0x191eec: 0xae04005c  sw          $a0, 0x5C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191eecu; WRITE32(ADD32(GPR_U32(ctx, 16), 92), GPR_U32(ctx, 4)); }
        // 0x191ef0: 0x8c42000c  lw          $v0, 0xC($v0)
        { constexpr uint32_t ps2_gen_pc = 0x191ef0u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 12))); }
        // 0x191ef4: 0xae020050  sw          $v0, 0x50($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191ef4u; WRITE32(ADD32(GPR_U32(ctx, 16), 80), GPR_U32(ctx, 2)); }
        // 0x191ef8: 0x8e0200f8  lw          $v0, 0xF8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191ef8u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 248))); }
        // 0x191efc: 0x0  nop
        // NOP
    label_191f00:
        // 0x191f00: 0x24420010  addiu       $v0, $v0, 0x10
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 16));
        // 0x191f04: 0x10000010  b           . + 4 + (0x10 << 2)
        {
            const bool branch_taken_0x191f04 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x191F08u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191F04u;
            // 0x191f08: 0xae0200f8  sw          $v0, 0xF8($s0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 16), 248), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191f04) {
                goto label_191f48;
            }
        }
    label_191f0c:
        // 0x191f0c: 0x12400010  beqz        $s2, . + 4 + (0x10 << 2)
        {
            const bool branch_taken_0x191f0c = (GPR_U64(ctx, 18) == GPR_U64(ctx, 0));
            // 0x191f10: 0x24020002  addiu       $v0, $zero, 0x2 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
            if (branch_taken_0x191f0c) {
                goto label_191f50;
            }
        }
        // 0x191f14: 0x8e0400f8  lw          $a0, 0xF8($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191f14u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 248))); }
        // 0x191f18: 0x90830004  lbu         $v1, 0x4($a0)
        { constexpr uint32_t ps2_gen_pc = 0x191f18u; SET_GPR_ZE32(ctx, 3, (uint8_t)READ8(ADD32(GPR_U32(ctx, 4), 4))); }
        // 0x191f1c: 0x90820005  lbu         $v0, 0x5($a0)
        { constexpr uint32_t ps2_gen_pc = 0x191f1cu; SET_GPR_ZE32(ctx, 2, (uint8_t)READ8(ADD32(GPR_U32(ctx, 4), 5))); }
        // 0x191f20: 0x31900  sll         $v1, $v1, 4
        SET_GPR_S32(ctx, 3, (int32_t)SLL32(GPR_U32(ctx, 3), 4));
        // 0x191f24: 0x21102  srl         $v0, $v0, 4
        SET_GPR_S32(ctx, 2, (int32_t)SRL32(GPR_U32(ctx, 2), 4));
        // 0x191f28: 0x621825  or          $v1, $v1, $v0
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 3) | GPR_U64(ctx, 2));
        // 0x191f2c: 0xae030058  sw          $v1, 0x58($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191f2cu; WRITE32(ADD32(GPR_U32(ctx, 16), 88), GPR_U32(ctx, 3)); }
        // 0x191f30: 0x90820005  lbu         $v0, 0x5($a0)
        { constexpr uint32_t ps2_gen_pc = 0x191f30u; SET_GPR_ZE32(ctx, 2, (uint8_t)READ8(ADD32(GPR_U32(ctx, 4), 5))); }
        // 0x191f34: 0x90830006  lbu         $v1, 0x6($a0)
        { constexpr uint32_t ps2_gen_pc = 0x191f34u; SET_GPR_ZE32(ctx, 3, (uint8_t)READ8(ADD32(GPR_U32(ctx, 4), 6))); }
        // 0x191f38: 0x3042000f  andi        $v0, $v0, 0xF
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)15);
        // 0x191f3c: 0x21200  sll         $v0, $v0, 8
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 2), 8));
        // 0x191f40: 0x431025  or          $v0, $v0, $v1
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | GPR_U64(ctx, 3));
        // 0x191f44: 0xae02005c  sw          $v0, 0x5C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191f44u; WRITE32(ADD32(GPR_U32(ctx, 16), 92), GPR_U32(ctx, 2)); }
    label_191f48:
        // 0x191f48: 0x24020002  addiu       $v0, $zero, 0x2
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
        // 0x191f4c: 0x0  nop
        // NOP
    label_191f50:
        // 0x191f50: 0x12620003  beq         $s3, $v0, . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x191f50 = (GPR_U64(ctx, 19) == GPR_U64(ctx, 2));
            // 0x191f54: 0x24020001  addiu       $v0, $zero, 0x1 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
            if (branch_taken_0x191f50) {
                goto label_191f60;
            }
        }
        // 0x191f58: 0x16820033  bne         $s4, $v0, . + 4 + (0x33 << 2)
        {
            const bool branch_taken_0x191f58 = (GPR_U64(ctx, 20) != GPR_U64(ctx, 2));
            if (branch_taken_0x191f58) {
                goto label_192028;
            }
        }
    label_191f60:
        // 0x191f60: 0x1240002f  beqz        $s2, . + 4 + (0x2F << 2)
        {
            const bool branch_taken_0x191f60 = (GPR_U64(ctx, 18) == GPR_U64(ctx, 0));
            if (branch_taken_0x191f60) {
                goto label_192020;
            }
        }
        // 0x191f68: 0x14a00008  bnez        $a1, . + 4 + (0x8 << 2)
        {
            const bool branch_taken_0x191f68 = (GPR_U64(ctx, 5) != GPR_U64(ctx, 0));
            // 0x191f6c: 0x24112800  addiu       $s1, $zero, 0x2800 (Delay Slot)
            SET_GPR_S32(ctx, 17, (int32_t)ADD32(GPR_U32(ctx, 0), 10240));
            if (branch_taken_0x191f68) {
                goto label_191f8c;
            }
        }
        // 0x191f70: 0x8e02005c  lw          $v0, 0x5C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191f70u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 92))); }
        // 0x191f74: 0x8e030058  lw          $v1, 0x58($s0)
        { constexpr uint32_t ps2_gen_pc = 0x191f74u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 88))); }
        // 0x191f78: 0x621818  mult        $v1, $v1, $v0
        { int64_t result = (int64_t)GPR_S32(ctx, 3) * (int64_t)GPR_S32(ctx, 2); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 3, (int32_t)result); }
        // 0x191f7c: 0x310c0  sll         $v0, $v1, 3
        SET_GPR_S32(ctx, 2, (int32_t)SLL32(GPR_U32(ctx, 3), 3));
        // 0x191f80: 0x431021  addu        $v0, $v0, $v1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 3)));
        // 0x191f84: 0x21042  srl         $v0, $v0, 1
        SET_GPR_S32(ctx, 2, (int32_t)SRL32(GPR_U32(ctx, 2), 1));
        // 0x191f88: 0x24512800  addiu       $s1, $v0, 0x2800
        SET_GPR_S32(ctx, 17, (int32_t)ADD32(GPR_U32(ctx, 2), 10240));
    label_191f8c:
        // 0x191f8c: 0x24040080  addiu       $a0, $zero, 0x80
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 128));
        // 0x191f90: 0xc064654  jal         func_191950
        ctx->pc = 0x191F90u;
        SET_GPR_U32(ctx, 31, 0x191F98u);
        // 0x191f94: 0x220282d  daddu       $a1, $s1, $zero (Delay Slot)
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x191950u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x191950u, 0x191F90u, 0x191F98u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191F98u;
    label_191f98:
        // 0x191f98: 0x1040ffab  beqz        $v0, . + 4 + (-0x55 << 2)
        {
            const bool branch_taken_0x191f98 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            ctx->pc = 0x191F9Cu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x191F98u;
            // 0x191f9c: 0xae0200a4  sw          $v0, 0xA4($s0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 16), 164), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x191f98) {
                ctx->pc = 0x191E48u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_191e48;
            }
        }
        // 0x191fa0: 0x40282d  daddu       $a1, $v0, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191fa4: 0x220302d  daddu       $a2, $s1, $zero
        SET_GPR_U64(ctx, 6, (uint64_t)GPR_U64(ctx, 17) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191fa8: 0xc0aacf8  jal         func_2AB3E0
        ctx->pc = 0x191FA8u;
        SET_GPR_U32(ctx, 31, 0x191FB0u);
        // 0x191fac: 0x200202d  daddu       $a0, $s0, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2AB3E0u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AB3E0u, 0x191FA8u, 0x191FB0u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191FB0u;
    label_191fb0:
        // 0x191fb0: 0x24020002  addiu       $v0, $zero, 0x2
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
        // 0x191fb4: 0x1662000e  bne         $s3, $v0, . + 4 + (0xE << 2)
        {
            const bool branch_taken_0x191fb4 = (GPR_U64(ctx, 19) != GPR_U64(ctx, 2));
            // 0x191fb8: 0x3c060019  lui         $a2, 0x19 (Delay Slot)
            SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)25 << 16));
            if (branch_taken_0x191fb4) {
                goto label_191ff0;
            }
        }
        // 0x191fbc: 0x3c060019  lui         $a2, 0x19
        SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)25 << 16));
        // 0x191fc0: 0x200202d  daddu       $a0, $s0, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191fc4: 0x24c62ba8  addiu       $a2, $a2, 0x2BA8
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 6), 11176));
        // 0x191fc8: 0x24050001  addiu       $a1, $zero, 0x1
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x191fcc: 0xc0ab01c  jal         func_2AC070
        ctx->pc = 0x191FCCu;
        SET_GPR_U32(ctx, 31, 0x191FD4u);
        // 0x191fd0: 0x382d  daddu       $a3, $zero, $zero (Delay Slot)
        SET_GPR_U64(ctx, 7, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2AC070u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AC070u, 0x191FCCu, 0x191FD4u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191FD4u;
    label_191fd4:
        // 0x191fd4: 0x3c060019  lui         $a2, 0x19
        SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)25 << 16));
        // 0x191fd8: 0x200202d  daddu       $a0, $s0, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191fdc: 0x24c62ce0  addiu       $a2, $a2, 0x2CE0
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 6), 11488));
        // 0x191fe0: 0x24050004  addiu       $a1, $zero, 0x4
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 0), 4));
        // 0x191fe4: 0xc0ab01c  jal         func_2AC070
        ctx->pc = 0x191FE4u;
        SET_GPR_U32(ctx, 31, 0x191FECu);
        // 0x191fe8: 0x200382d  daddu       $a3, $s0, $zero (Delay Slot)
        SET_GPR_U64(ctx, 7, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2AC070u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AC070u, 0x191FE4u, 0x191FECu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x191FECu;
    label_191fec:
        // 0x191fec: 0x3c060019  lui         $a2, 0x19
        SET_GPR_S32(ctx, 6, (int32_t)((uint32_t)25 << 16));
    label_191ff0:
        // 0x191ff0: 0x200202d  daddu       $a0, $s0, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191ff4: 0x24c62d18  addiu       $a2, $a2, 0x2D18
        SET_GPR_S32(ctx, 6, (int32_t)ADD32(GPR_U32(ctx, 6), 11544));
        // 0x191ff8: 0x282d  daddu       $a1, $zero, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x191ffc: 0xc0ab01c  jal         func_2AC070
        ctx->pc = 0x191FFCu;
        SET_GPR_U32(ctx, 31, 0x192004u);
        // 0x192000: 0x382d  daddu       $a3, $zero, $zero (Delay Slot)
        SET_GPR_U64(ctx, 7, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2AC070u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AC070u, 0x191FFCu, 0x192004u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x192004u;
    label_192004:
        // 0x192004: 0x24020001  addiu       $v0, $zero, 0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        // 0x192008: 0x16820007  bne         $s4, $v0, . + 4 + (0x7 << 2)
        {
            const bool branch_taken_0x192008 = (GPR_U64(ctx, 20) != GPR_U64(ctx, 2));
            if (branch_taken_0x192008) {
                goto label_192028;
            }
        }
        // 0x192010: 0xc0649e4  jal         func_192790
        ctx->pc = 0x192010u;
        SET_GPR_U32(ctx, 31, 0x192018u);
        ctx->pc = 0x192014u;
        ctx->in_delay_slot = true;
        ctx->branch_pc = 0x192010u;
        // 0x192014: 0x8e040148  lw          $a0, 0x148($s0) (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 328)));
        ctx->in_delay_slot = false;
        ctx->pc = 0x192790u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x192790u, 0x192010u, 0x192018u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x192018u;
    label_192018:
        // 0x192018: 0x10000003  b           . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x192018 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            if (branch_taken_0x192018) {
                goto label_192028;
            }
        }
    label_192020:
        // 0x192020: 0xc0aaff6  jal         func_2ABFD8
        ctx->pc = 0x192020u;
        SET_GPR_U32(ctx, 31, 0x192028u);
        // 0x192024: 0x200202d  daddu       $a0, $s0, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 16) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x2ABFD8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2ABFD8u, 0x192020u, 0x192028u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x192028u;
    label_192028:
        // 0x192028: 0x1240000e  beqz        $s2, . + 4 + (0xE << 2)
        {
            const bool branch_taken_0x192028 = (GPR_U64(ctx, 18) == GPR_U64(ctx, 0));
            // 0x19202c: 0x2bc20100  slti        $v0, $fp, 0x100 (Delay Slot)
            SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 30) < (int64_t)(int32_t)256) ? 1 : 0);
            if (branch_taken_0x192028) {
                goto label_192064;
            }
        }
        // 0x192030: 0x1440000b  bnez        $v0, . + 4 + (0xB << 2)
        {
            const bool branch_taken_0x192030 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x192034: 0x24040020  addiu       $a0, $zero, 0x20 (Delay Slot)
            SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 32));
            if (branch_taken_0x192030) {
                goto label_192060;
            }
        }
        // 0x192038: 0x2bc20102  slti        $v0, $fp, 0x102
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 30) < (int64_t)(int32_t)258) ? 1 : 0);
        // 0x19203c: 0x14400008  bnez        $v0, . + 4 + (0x8 << 2)
        {
            const bool branch_taken_0x19203c = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x19203c) {
                goto label_192060;
            }
        }
        // 0x192044: 0x2bc20104  slti        $v0, $fp, 0x104
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 30) < (int64_t)(int32_t)260) ? 1 : 0);
        // 0x192048: 0x50400006  beql        $v0, $zero, . + 4 + (0x6 << 2)
        {
            const bool branch_taken_0x192048 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            if (branch_taken_0x192048) {
                ctx->pc = 0x19204Cu;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x192048u;
                // 0x19204c: 0xafa40000  sw          $a0, 0x0($sp) (Delay Slot)
                WRITE32(ADD32(GPR_U32(ctx, 29), 0), GPR_U32(ctx, 4));
                ctx->in_delay_slot = false;
                goto label_192064;
            }
        }
        // 0x192050: 0x24020010  addiu       $v0, $zero, 0x10
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 16));
        // 0x192054: 0x10000003  b           . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x192054 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x192058u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x192054u;
            // 0x192058: 0xafa20000  sw          $v0, 0x0($sp) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 29), 0), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x192054) {
                goto label_192064;
            }
        }
        // 0x19205c: 0x0  nop
        // NOP
    label_192060:
        // 0x192060: 0xafa40000  sw          $a0, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192060u; WRITE32(ADD32(GPR_U32(ctx, 29), 0), GPR_U32(ctx, 4)); }
    label_192064:
        // 0x192064: 0xa02d  daddu       $s4, $zero, $zero
        SET_GPR_U64(ctx, 20, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
        // 0x192068: 0x1000005d  b           . + 4 + (0x5D << 2)
        {
            const bool branch_taken_0x192068 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x19206c: 0x982d  daddu       $s3, $zero, $zero (Delay Slot)
            SET_GPR_U64(ctx, 19, (uint64_t)GPR_U64(ctx, 0) + (uint64_t)GPR_U64(ctx, 0));
            if (branch_taken_0x192068) {
                goto label_1921e0;
            }
        }
    label_192070:
        // 0x192070: 0x24040010  addiu       $a0, $zero, 0x10
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 16));
        // 0x192074: 0x8e02005c  lw          $v0, 0x5C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x192074u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 92))); }
        // 0x192078: 0x31902  srl         $v1, $v1, 4
        SET_GPR_S32(ctx, 3, (int32_t)SRL32(GPR_U32(ctx, 3), 4));
        // 0x19207c: 0x21102  srl         $v0, $v0, 4
        SET_GPR_S32(ctx, 2, (int32_t)SRL32(GPR_U32(ctx, 2), 4));
        // 0x192080: 0x622818  mult        $a1, $v1, $v0
        { int64_t result = (int64_t)GPR_S32(ctx, 3) * (int64_t)GPR_S32(ctx, 2); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 5, (int32_t)result); }
        // 0x192084: 0x8fa20000  lw          $v0, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192084u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x192088: 0x54440002  bnel        $v0, $a0, . + 4 + (0x2 << 2)
        {
            const bool branch_taken_0x192088 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 4));
            if (branch_taken_0x192088) {
                // 0x19208c: 0x52a80  sll         $a1, $a1, 10 (Delay Slot)
                SET_GPR_S32(ctx, 5, (int32_t)SLL32(GPR_U32(ctx, 5), 10));
                goto label_192094;
            }
        }
        // 0x192090: 0x52a40  sll         $a1, $a1, 9
        SET_GPR_S32(ctx, 5, (int32_t)SLL32(GPR_U32(ctx, 5), 9));
    label_192094:
        // 0x192094: 0x24040040  addiu       $a0, $zero, 0x40
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 64));
        // 0x192098: 0xc064654  jal         func_191950
        ctx->pc = 0x192098u;
        SET_GPR_U32(ctx, 31, 0x1920A0u);
        // 0x19209c: 0x26110094  addiu       $s1, $s0, 0x94 (Delay Slot)
        SET_GPR_S32(ctx, 17, (int32_t)ADD32(GPR_U32(ctx, 16), 148));
        ctx->pc = 0x191950u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x191950u, 0x192098u, 0x1920A0u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1920A0u;
    label_1920a0:
        // 0x1920a0: 0x2331821  addu        $v1, $s1, $s3
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 17), GPR_U32(ctx, 19)));
        // 0x1920a4: 0x1040ff68  beqz        $v0, . + 4 + (-0x98 << 2)
        {
            const bool branch_taken_0x1920a4 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            ctx->pc = 0x1920A8u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x1920A4u;
            // 0x1920a8: 0xac620000  sw          $v0, 0x0($v1) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 3), 0), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x1920a4) {
                ctx->pc = 0x191E48u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_191e48;
            }
        }
        // 0x1920ac: 0x8e02014c  lw          $v0, 0x14C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1920acu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 332))); }
        // 0x1920b0: 0x2442fefe  addiu       $v0, $v0, -0x102
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), 4294967038));
        // 0x1920b4: 0x2c420002  sltiu       $v0, $v0, 0x2
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 2) < (uint64_t)(int64_t)(int32_t)2) ? 1 : 0);
        // 0x1920b8: 0x10400011  beqz        $v0, . + 4 + (0x11 << 2)
        {
            const bool branch_taken_0x1920b8 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x1920bc: 0x24020002  addiu       $v0, $zero, 0x2 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
            if (branch_taken_0x1920b8) {
                goto label_192100;
            }
        }
        // 0x1920c0: 0x8e030140  lw          $v1, 0x140($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1920c0u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 320))); }
        // 0x1920c4: 0x5462000f  bnel        $v1, $v0, . + 4 + (0xF << 2)
        {
            const bool branch_taken_0x1920c4 = (GPR_U64(ctx, 3) != GPR_U64(ctx, 2));
            if (branch_taken_0x1920c4) {
                ctx->pc = 0x1920C8u;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x1920C4u;
                // 0x1920c8: 0x8e020140  lw          $v0, 0x140($s0) (Delay Slot)
                SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 320)));
                ctx->in_delay_slot = false;
                goto label_192104;
            }
        }
        // 0x1920cc: 0x8e050058  lw          $a1, 0x58($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1920ccu; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 88))); }
        // 0x1920d0: 0x24030180  addiu       $v1, $zero, 0x180
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 384));
        // 0x1920d4: 0x8e02005c  lw          $v0, 0x5C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1920d4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 92))); }
        // 0x1920d8: 0x52902  srl         $a1, $a1, 4
        SET_GPR_S32(ctx, 5, (int32_t)SRL32(GPR_U32(ctx, 5), 4));
        // 0x1920dc: 0x21102  srl         $v0, $v0, 4
        SET_GPR_S32(ctx, 2, (int32_t)SRL32(GPR_U32(ctx, 2), 4));
        // 0x1920e0: 0xa22818  mult        $a1, $a1, $v0
        { int64_t result = (int64_t)GPR_S32(ctx, 5) * (int64_t)GPR_S32(ctx, 2); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 5, (int32_t)result); }
        // 0x1920e4: 0xa30018  mult        $zero, $a1, $v1
        { int64_t result = (int64_t)GPR_S32(ctx, 5) * (int64_t)GPR_S32(ctx, 3); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); }
        // 0x1920e8: 0x2812  mflo        $a1
        SET_GPR_U64(ctx, 5, ctx->lo);
        // 0x1920ec: 0xc064654  jal         func_191950
        ctx->pc = 0x1920ECu;
        SET_GPR_U32(ctx, 31, 0x1920F4u);
        // 0x1920f0: 0x24040040  addiu       $a0, $zero, 0x40 (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 64));
        ctx->pc = 0x191950u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x191950u, 0x1920ECu, 0x1920F4u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1920F4u;
    label_1920f4:
        // 0x1920f4: 0x2131821  addu        $v1, $s0, $s3
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 16), GPR_U32(ctx, 19)));
        // 0x1920f8: 0x1040ff53  beqz        $v0, . + 4 + (-0xAD << 2)
        {
            const bool branch_taken_0x1920f8 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            ctx->pc = 0x1920FCu;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x1920F8u;
            // 0x1920fc: 0xac62009c  sw          $v0, 0x9C($v1) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 3), 156), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x1920f8) {
                ctx->pc = 0x191E48u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_191e48;
            }
        }
    label_192100:
        // 0x192100: 0x8e020140  lw          $v0, 0x140($s0)
        { constexpr uint32_t ps2_gen_pc = 0x192100u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 320))); }
    label_192104:
        // 0x192104: 0x1440001d  bnez        $v0, . + 4 + (0x1D << 2)
        {
            const bool branch_taken_0x192104 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x192108u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x192104u;
            // 0x192108: 0x8e050058  lw          $a1, 0x58($s0) (Delay Slot)
            SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 88)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x192104) {
                goto label_19217c;
            }
        }
        // 0x19210c: 0x8e02005c  lw          $v0, 0x5C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x19210cu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 92))); }
        // 0x192110: 0x24030006  addiu       $v1, $zero, 0x6
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 0), 6));
        // 0x192114: 0x24040040  addiu       $a0, $zero, 0x40
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 64));
        // 0x192118: 0x21102  srl         $v0, $v0, 4
        SET_GPR_S32(ctx, 2, (int32_t)SRL32(GPR_U32(ctx, 2), 4));
        // 0x19211c: 0x431018  mult        $v0, $v0, $v1
        { int64_t result = (int64_t)GPR_S32(ctx, 2) * (int64_t)GPR_S32(ctx, 3); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 2, (int32_t)result); }
        // 0x192120: 0x52902  srl         $a1, $a1, 4
        SET_GPR_S32(ctx, 5, (int32_t)SRL32(GPR_U32(ctx, 5), 4));
        // 0x192124: 0xa22818  mult        $a1, $a1, $v0
        { int64_t result = (int64_t)GPR_S32(ctx, 5) * (int64_t)GPR_S32(ctx, 2); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 5, (int32_t)result); }
        // 0x192128: 0x24a50008  addiu       $a1, $a1, 0x8
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 5), 8));
        // 0x19212c: 0x52882  srl         $a1, $a1, 2
        SET_GPR_S32(ctx, 5, (int32_t)SRL32(GPR_U32(ctx, 5), 2));
        // 0x192130: 0xc064654  jal         func_191950
        ctx->pc = 0x192130u;
        SET_GPR_U32(ctx, 31, 0x192138u);
        // 0x192134: 0x52980  sll         $a1, $a1, 6 (Delay Slot)
        SET_GPR_S32(ctx, 5, (int32_t)SLL32(GPR_U32(ctx, 5), 6));
        ctx->pc = 0x191950u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x191950u, 0x192130u, 0x192138u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x192138u;
    label_192138:
        // 0x192138: 0x141940  sll         $v1, $s4, 5
        SET_GPR_S32(ctx, 3, (int32_t)SLL32(GPR_U32(ctx, 20), 5));
        // 0x19213c: 0x2332821  addu        $a1, $s1, $s3
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 17), GPR_U32(ctx, 19)));
        // 0x192140: 0x2031821  addu        $v1, $s0, $v1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 16), GPR_U32(ctx, 3)));
        // 0x192144: 0x24080002  addiu       $t0, $zero, 0x2
        SET_GPR_S32(ctx, 8, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
        // 0x192148: 0xac6200a8  sw          $v0, 0xA8($v1)
        { constexpr uint32_t ps2_gen_pc = 0x192148u; WRITE32(ADD32(GPR_U32(ctx, 3), 168), GPR_U32(ctx, 2)); }
        // 0x19214c: 0x8fa40000  lw          $a0, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x19214cu; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x192150: 0x8e060058  lw          $a2, 0x58($s0)
        { constexpr uint32_t ps2_gen_pc = 0x192150u; SET_GPR_S32(ctx, 6, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 88))); }
        // 0x192154: 0x8e07005c  lw          $a3, 0x5C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x192154u; SET_GPR_S32(ctx, 7, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 92))); }
        // 0x192158: 0x38830010  xori        $v1, $a0, 0x10
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 4) ^ (uint64_t)(uint16_t)16);
        // 0x19215c: 0x8ca50000  lw          $a1, 0x0($a1)
        { constexpr uint32_t ps2_gen_pc = 0x19215cu; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 0))); }
        // 0x192160: 0x40202d  daddu       $a0, $v0, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 0));
        // 0x192164: 0x3400b  movn        $t0, $zero, $v1
        if (GPR_U64(ctx, 3) != 0) SET_GPR_VEC(ctx, 8, GPR_VEC(ctx, 0));
        // 0x192168: 0x63102  srl         $a2, $a2, 4
        SET_GPR_S32(ctx, 6, (int32_t)SRL32(GPR_U32(ctx, 6), 4));
        // 0x19216c: 0xc0aabe6  jal         func_2AAF98
        ctx->pc = 0x19216Cu;
        SET_GPR_U32(ctx, 31, 0x192174u);
        // 0x192170: 0x73902  srl         $a3, $a3, 4 (Delay Slot)
        SET_GPR_S32(ctx, 7, (int32_t)SRL32(GPR_U32(ctx, 7), 4));
        ctx->pc = 0x2AAF98u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AAF98u, 0x19216Cu, 0x192174u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x192174u;
    label_192174:
        // 0x192174: 0x10000019  b           . + 4 + (0x19 << 2)
        {
            const bool branch_taken_0x192174 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x192178: 0x26730004  addiu       $s3, $s3, 0x4 (Delay Slot)
            SET_GPR_S32(ctx, 19, (int32_t)ADD32(GPR_U32(ctx, 19), 4));
            if (branch_taken_0x192174) {
                goto label_1921dc;
            }
        }
    label_19217c:
        // 0x19217c: 0x24020006  addiu       $v0, $zero, 0x6
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 6));
        // 0x192180: 0x24040040  addiu       $a0, $zero, 0x40
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 64));
        // 0x192184: 0x52902  srl         $a1, $a1, 4
        SET_GPR_S32(ctx, 5, (int32_t)SRL32(GPR_U32(ctx, 5), 4));
        // 0x192188: 0xa22818  mult        $a1, $a1, $v0
        { int64_t result = (int64_t)GPR_S32(ctx, 5) * (int64_t)GPR_S32(ctx, 2); ctx->lo = (uint64_t)(int64_t)(int32_t)result; ctx->hi = (uint64_t)(int64_t)(int32_t)(result >> 32); SET_GPR_S32(ctx, 5, (int32_t)result); }
        // 0x19218c: 0x24a50008  addiu       $a1, $a1, 0x8
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 5), 8));
        // 0x192190: 0x52882  srl         $a1, $a1, 2
        SET_GPR_S32(ctx, 5, (int32_t)SRL32(GPR_U32(ctx, 5), 2));
        // 0x192194: 0xc064654  jal         func_191950
        ctx->pc = 0x192194u;
        SET_GPR_U32(ctx, 31, 0x19219Cu);
        // 0x192198: 0x52980  sll         $a1, $a1, 6 (Delay Slot)
        SET_GPR_S32(ctx, 5, (int32_t)SLL32(GPR_U32(ctx, 5), 6));
        ctx->pc = 0x191950u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x191950u, 0x192194u, 0x19219Cu, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x19219Cu;
    label_19219c:
        // 0x19219c: 0x141940  sll         $v1, $s4, 5
        SET_GPR_S32(ctx, 3, (int32_t)SLL32(GPR_U32(ctx, 20), 5));
        // 0x1921a0: 0x2332821  addu        $a1, $s1, $s3
        SET_GPR_S32(ctx, 5, (int32_t)ADD32(GPR_U32(ctx, 17), GPR_U32(ctx, 19)));
        // 0x1921a4: 0x2031821  addu        $v1, $s0, $v1
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 16), GPR_U32(ctx, 3)));
        // 0x1921a8: 0x24080002  addiu       $t0, $zero, 0x2
        SET_GPR_S32(ctx, 8, (int32_t)ADD32(GPR_U32(ctx, 0), 2));
        // 0x1921ac: 0xac6200a8  sw          $v0, 0xA8($v1)
        { constexpr uint32_t ps2_gen_pc = 0x1921acu; WRITE32(ADD32(GPR_U32(ctx, 3), 168), GPR_U32(ctx, 2)); }
        // 0x1921b0: 0x8fa40000  lw          $a0, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x1921b0u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x1921b4: 0x8e060058  lw          $a2, 0x58($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1921b4u; SET_GPR_S32(ctx, 6, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 88))); }
        // 0x1921b8: 0x8e07005c  lw          $a3, 0x5C($s0)
        { constexpr uint32_t ps2_gen_pc = 0x1921b8u; SET_GPR_S32(ctx, 7, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 92))); }
        // 0x1921bc: 0x38830010  xori        $v1, $a0, 0x10
        SET_GPR_U64(ctx, 3, GPR_U64(ctx, 4) ^ (uint64_t)(uint16_t)16);
        // 0x1921c0: 0x8ca50000  lw          $a1, 0x0($a1)
        { constexpr uint32_t ps2_gen_pc = 0x1921c0u; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 5), 0))); }
        // 0x1921c4: 0x40202d  daddu       $a0, $v0, $zero
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 2) + (uint64_t)GPR_U64(ctx, 0));
        // 0x1921c8: 0x3400b  movn        $t0, $zero, $v1
        if (GPR_U64(ctx, 3) != 0) SET_GPR_VEC(ctx, 8, GPR_VEC(ctx, 0));
        // 0x1921cc: 0x63102  srl         $a2, $a2, 4
        SET_GPR_S32(ctx, 6, (int32_t)SRL32(GPR_U32(ctx, 6), 4));
        // 0x1921d0: 0xc0aac5a  jal         func_2AB168
        ctx->pc = 0x1921D0u;
        SET_GPR_U32(ctx, 31, 0x1921D8u);
        // 0x1921d4: 0x73902  srl         $a3, $a3, 4 (Delay Slot)
        SET_GPR_S32(ctx, 7, (int32_t)SRL32(GPR_U32(ctx, 7), 4));
        ctx->pc = 0x2AB168u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AB168u, 0x1921D0u, 0x1921D8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x1921D8u;
    label_1921d8:
        // 0x1921d8: 0x26730004  addiu       $s3, $s3, 0x4
        SET_GPR_S32(ctx, 19, (int32_t)ADD32(GPR_U32(ctx, 19), 4));
    label_1921dc:
        // 0x1921dc: 0x26940001  addiu       $s4, $s4, 0x1
        SET_GPR_S32(ctx, 20, (int32_t)ADD32(GPR_U32(ctx, 20), 1));
    label_1921e0:
        // 0x1921e0: 0x12400009  beqz        $s2, . + 4 + (0x9 << 2)
        {
            const bool branch_taken_0x1921e0 = (GPR_U64(ctx, 18) == GPR_U64(ctx, 0));
            ctx->pc = 0x1921E4u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x1921E0u;
            // 0x1921e4: 0x8fa200b8  lw          $v0, 0xB8($sp) (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 29), 184)));
            ctx->in_delay_slot = false;
            if (branch_taken_0x1921e0) {
                goto label_192208;
            }
        }
        // 0x1921e8: 0x10400005  beqz        $v0, . + 4 + (0x5 << 2)
        {
            const bool branch_taken_0x1921e8 = (GPR_U64(ctx, 2) == GPR_U64(ctx, 0));
            // 0x1921ec: 0x2a820002  slti        $v0, $s4, 0x2 (Delay Slot)
            SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 20) < (int64_t)(int32_t)2) ? 1 : 0);
            if (branch_taken_0x1921e8) {
                goto label_192200;
            }
        }
        // 0x1921f0: 0x5440ff9f  bnel        $v0, $zero, . + 4 + (-0x61 << 2)
        {
            const bool branch_taken_0x1921f0 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x1921f0) {
                ctx->pc = 0x1921F4u;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x1921F0u;
                // 0x1921f4: 0x8e030058  lw          $v1, 0x58($s0) (Delay Slot)
                SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 88)));
                ctx->in_delay_slot = false;
                ctx->pc = 0x192070u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_192070;
            }
        }
        // 0x1921f8: 0x10000003  b           . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x1921f8 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            if (branch_taken_0x1921f8) {
                goto label_192208;
            }
        }
    label_192200:
        // 0x192200: 0x5a80ff9b  blezl       $s4, . + 4 + (-0x65 << 2)
        {
            const bool branch_taken_0x192200 = (GPR_S64(ctx, 20) <= 0);
            if (branch_taken_0x192200) {
                ctx->pc = 0x192204u;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x192200u;
                // 0x192204: 0x8e030058  lw          $v1, 0x58($s0) (Delay Slot)
                SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 88)));
                ctx->in_delay_slot = false;
                ctx->pc = 0x192070u;
                if (runtime->eeCheckpointDue(32u)) {
                    return;
                }
                goto label_192070;
            }
        }
    label_192208:
        // 0x192208: 0xc0ad4f6  jal         func_2B53D8
        ctx->pc = 0x192208u;
        SET_GPR_U32(ctx, 31, 0x192210u);
        // 0x19220c: 0x26040070  addiu       $a0, $s0, 0x70 (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 16), 112));
        ctx->pc = 0x2B53D8u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2B53D8u, 0x192208u, 0x192210u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x192210u;
    label_192210:
        // 0x192210: 0x12a00004  beqz        $s5, . + 4 + (0x4 << 2)
        {
            const bool branch_taken_0x192210 = (GPR_U64(ctx, 21) == GPR_U64(ctx, 0));
            // 0x192214: 0x24020001  addiu       $v0, $zero, 0x1 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
            if (branch_taken_0x192210) {
                goto label_192224;
            }
        }
        // 0x192218: 0xc052c92  jal         func_14B248
        ctx->pc = 0x192218u;
        SET_GPR_U32(ctx, 31, 0x192220u);
        // 0x19221c: 0x2a0202d  daddu       $a0, $s5, $zero (Delay Slot)
        SET_GPR_U64(ctx, 4, (uint64_t)GPR_U64(ctx, 21) + (uint64_t)GPR_U64(ctx, 0));
        ctx->pc = 0x14B248u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x14B248u, 0x192218u, 0x192220u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x192220u;
    label_192220:
        // 0x192220: 0x24020001  addiu       $v0, $zero, 0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
    label_192224:
        // 0x192224: 0x7bb000a0  lq          $s0, 0xA0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192224u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 160))); }
        // 0x192228: 0x7bb10090  lq          $s1, 0x90($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192228u; SET_GPR_VEC(ctx, 17, READ128(ADD32(GPR_U32(ctx, 29), 144))); }
        // 0x19222c: 0x7bb20080  lq          $s2, 0x80($sp)
        { constexpr uint32_t ps2_gen_pc = 0x19222cu; SET_GPR_VEC(ctx, 18, READ128(ADD32(GPR_U32(ctx, 29), 128))); }
        // 0x192230: 0x7bb30070  lq          $s3, 0x70($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192230u; SET_GPR_VEC(ctx, 19, READ128(ADD32(GPR_U32(ctx, 29), 112))); }
        // 0x192234: 0x7bb40060  lq          $s4, 0x60($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192234u; SET_GPR_VEC(ctx, 20, READ128(ADD32(GPR_U32(ctx, 29), 96))); }
        // 0x192238: 0x7bb50050  lq          $s5, 0x50($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192238u; SET_GPR_VEC(ctx, 21, READ128(ADD32(GPR_U32(ctx, 29), 80))); }
        // 0x19223c: 0x7bb60040  lq          $s6, 0x40($sp)
        { constexpr uint32_t ps2_gen_pc = 0x19223cu; SET_GPR_VEC(ctx, 22, READ128(ADD32(GPR_U32(ctx, 29), 64))); }
        // 0x192240: 0x7bb70030  lq          $s7, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192240u; SET_GPR_VEC(ctx, 23, READ128(ADD32(GPR_U32(ctx, 29), 48))); }
        // 0x192244: 0x7bbe0020  lq          $fp, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192244u; SET_GPR_VEC(ctx, 30, READ128(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x192248: 0xdfbf0010  ld          $ra, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192248u; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 16))); }
        // 0x19224c: 0x3e00008  jr          $ra
        ctx->pc = 0x19224Cu;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x192250: 0x27bd00b0  addiu       $sp, $sp, 0xB0 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 176));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x19224Cu, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x192254u;
        // 0x192254: 0x0  nop
        // NOP
        ctx->pc = 0x192258u;
    }

    // 0x192BA8: the movie decoder's feed step tests IPU_TO CHCR.STR (a transfer still running): native transfers are complete
    // when started, so STR is never set (the register path returned the latched CHCR, STR cleared).
    // The recompiler's output (src/runner/sub_00192BA8_0x192ba8.cpp) with those accesses replaced; registered for its
    // entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2MovieIpuBusy(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {

        switch (ctx->pc) {
            case 0x192bf0u: goto label_192bf0;
            case 0x192bf8u: goto label_192bf8;
            case 0x192c98u: goto label_192c98;
            default: break;
        }

        ctx->pc = 0x192ba8u;

        // 0x192ba8: 0x27bdffc0  addiu       $sp, $sp, -0x40
        SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 4294967232));
        // 0x192bac: 0x3c021000  lui         $v0, 0x1000
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)4096 << 16));
        // 0x192bb0: 0x7fb00030  sq          $s0, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192bb0u; WRITE128(ADD32(GPR_U32(ctx, 29), 48), GPR_VEC(ctx, 16)); }
        // 0x192bb4: 0x3442b400  ori         $v0, $v0, 0xB400
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) | (uint64_t)(uint16_t)46080);
        // 0x192bb8: 0x7fb10020  sq          $s1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192bb8u; WRITE128(ADD32(GPR_U32(ctx, 29), 32), GPR_VEC(ctx, 17)); }
        // 0x192bbc: 0x7fb20010  sq          $s2, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192bbcu; WRITE128(ADD32(GPR_U32(ctx, 29), 16), GPR_VEC(ctx, 18)); }
        // 0x192bc0: 0xffbf0000  sd          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192bc0u; WRITE64(ADD32(GPR_U32(ctx, 29), 0), GPR_U64(ctx, 31)); }
        // 0x192bc4: 0x8c420000  lw          $v0, 0x0($v0)
        ctx->pc = 0x192bc4u;
        SET_GPR_S32(ctx, 2, 0); // direct: IPU_TO CHCR, STR never set
        // 0x192bc8: 0x30420100  andi        $v0, $v0, 0x100
        SET_GPR_U64(ctx, 2, GPR_U64(ctx, 2) & (uint64_t)(uint16_t)256);
        // 0x192bcc: 0x1440003e  bnez        $v0, . + 4 + (0x3E << 2)
        {
            const bool branch_taken_0x192bcc = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x192bd0: 0x24020001  addiu       $v0, $zero, 0x1 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
            if (branch_taken_0x192bcc) {
                goto label_192cc8;
            }
        }
        // 0x192bd4: 0x3c100033  lui         $s0, 0x33
        SET_GPR_S32(ctx, 16, (int32_t)((uint32_t)51 << 16));
        // 0x192bd8: 0x8e047700  lw          $a0, 0x7700($s0)
        SET_GPR_S32(ctx, 4, (int32_t)FAST_READ32(0x337700u));
        // 0x192bdc: 0x8c8200f8  lw          $v0, 0xF8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x192bdcu; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 248))); }
        // 0x192be0: 0x8c8300f0  lw          $v1, 0xF0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x192be0u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 240))); }
        // 0x192be4: 0x10000010  b           . + 4 + (0x10 << 2)
        {
            const bool branch_taken_0x192be4 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            ctx->pc = 0x192BE8u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x192BE4u;
            // 0x192be8: 0xac8200f4  sw          $v0, 0xF4($a0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 4), 244), GPR_U32(ctx, 2));
            ctx->in_delay_slot = false;
            if (branch_taken_0x192be4) {
                goto label_192c28;
            }
        }
        // 0x192bec: 0x0  nop
        // NOP
    label_192bf0:
        // 0x192bf0: 0xc064b48  jal         func_192D20
        ctx->pc = 0x192BF0u;
        SET_GPR_U32(ctx, 31, 0x192BF8u);
        // 0x192bf4: 0x24040001  addiu       $a0, $zero, 0x1 (Delay Slot)
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
        ctx->pc = 0x192D20u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x192D20u, 0x192BF0u, 0x192BF8u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x192BF8u;
    label_192bf8:
        // 0x192bf8: 0x54400009  bnel        $v0, $zero, . + 4 + (0x9 << 2)
        {
            const bool branch_taken_0x192bf8 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x192bf8) {
                ctx->pc = 0x192BFCu;
                ctx->in_delay_slot = true;
                ctx->branch_pc = 0x192BF8u;
                // 0x192bfc: 0x8e047700  lw          $a0, 0x7700($s0) (Delay Slot)
                SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 16), 30464)));
                ctx->in_delay_slot = false;
                goto label_192c20;
            }
        }
        // 0x192c00: 0x3c020033  lui         $v0, 0x33
        SET_GPR_S32(ctx, 2, (int32_t)((uint32_t)51 << 16));
        // 0x192c04: 0x8c427700  lw          $v0, 0x7700($v0)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x337700u));
        // 0x192c08: 0x8c420154  lw          $v0, 0x154($v0)
        { constexpr uint32_t ps2_gen_pc = 0x192c08u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 340))); }
        // 0x192c0c: 0x1440002e  bnez        $v0, . + 4 + (0x2E << 2)
        {
            const bool branch_taken_0x192c0c = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            // 0x192c10: 0x24020001  addiu       $v0, $zero, 0x1 (Delay Slot)
            SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
            if (branch_taken_0x192c0c) {
                goto label_192cc8;
            }
        }
        // 0x192c14: 0x1000000c  b           . + 4 + (0xC << 2)
        {
            const bool branch_taken_0x192c14 = (GPR_U64(ctx, 0) == GPR_U64(ctx, 0));
            // 0x192c18: 0x2652000f  addiu       $s2, $s2, 0xF (Delay Slot)
            SET_GPR_S32(ctx, 18, (int32_t)ADD32(GPR_U32(ctx, 18), 15));
            if (branch_taken_0x192c14) {
                goto label_192c48;
            }
        }
        // 0x192c1c: 0x0  nop
        // NOP
    label_192c20:
        // 0x192c20: 0x8c8300f0  lw          $v1, 0xF0($a0)
        { constexpr uint32_t ps2_gen_pc = 0x192c20u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 240))); }
        // 0x192c24: 0x8c8200f8  lw          $v0, 0xF8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x192c24u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 248))); }
    label_192c28:
        // 0x192c28: 0x629023  subu        $s2, $v1, $v0
        SET_GPR_S32(ctx, 18, (int32_t)SUB32(GPR_U32(ctx, 3), GPR_U32(ctx, 2)));
        // 0x192c2c: 0x6410004  bgez        $s2, . + 4 + (0x4 << 2)
        {
            const bool branch_taken_0x192c2c = (GPR_S64(ctx, 18) >= 0);
            // 0x192c30: 0x2a422000  slti        $v0, $s2, 0x2000 (Delay Slot)
            SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 18) < (int64_t)(int32_t)8192) ? 1 : 0);
            if (branch_taken_0x192c2c) {
                goto label_192c40;
            }
        }
        // 0x192c34: 0x8c8200ec  lw          $v0, 0xEC($a0)
        { constexpr uint32_t ps2_gen_pc = 0x192c34u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 236))); }
        // 0x192c38: 0x2429021  addu        $s2, $s2, $v0
        SET_GPR_S32(ctx, 18, (int32_t)ADD32(GPR_U32(ctx, 18), GPR_U32(ctx, 2)));
        // 0x192c3c: 0x2a422000  slti        $v0, $s2, 0x2000
        SET_GPR_U64(ctx, 2, ((int64_t)GPR_S64(ctx, 18) < (int64_t)(int32_t)8192) ? 1 : 0);
    label_192c40:
        // 0x192c40: 0x1440ffeb  bnez        $v0, . + 4 + (-0x15 << 2)
        {
            const bool branch_taken_0x192c40 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            if (branch_taken_0x192c40) {
                ctx->pc = 0x192BF0u;
                if (runtime->eeCheckpointDue(22u)) {
                    return;
                }
                goto label_192bf0;
            }
        }
    label_192c48:
        // 0x192c48: 0x3c110033  lui         $s1, 0x33
        SET_GPR_S32(ctx, 17, (int32_t)((uint32_t)51 << 16));
        // 0x192c4c: 0x3c10ffff  lui         $s0, 0xFFFF
        SET_GPR_S32(ctx, 16, (int32_t)((uint32_t)65535 << 16));
        // 0x192c50: 0x8e227700  lw          $v0, 0x7700($s1)
        SET_GPR_S32(ctx, 2, (int32_t)FAST_READ32(0x337700u));
        // 0x192c54: 0x3610fff0  ori         $s0, $s0, 0xFFF0
        SET_GPR_U64(ctx, 16, GPR_U64(ctx, 16) | (uint64_t)(uint16_t)65520);
        // 0x192c58: 0x2508024  and         $s0, $s2, $s0
        SET_GPR_U64(ctx, 16, GPR_U64(ctx, 18) & GPR_U64(ctx, 16));
        // 0x192c5c: 0x24042000  addiu       $a0, $zero, 0x2000
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 8192));
        // 0x192c60: 0x8c4600f4  lw          $a2, 0xF4($v0)
        { constexpr uint32_t ps2_gen_pc = 0x192c60u; SET_GPR_S32(ctx, 6, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 244))); }
        // 0x192c64: 0x2e032001  sltiu       $v1, $s0, 0x2001
        SET_GPR_U64(ctx, 3, ((uint64_t)GPR_U64(ctx, 16) < (uint64_t)(int64_t)(int32_t)8193) ? 1 : 0);
        // 0x192c68: 0x8c4700ec  lw          $a3, 0xEC($v0)
        { constexpr uint32_t ps2_gen_pc = 0x192c68u; SET_GPR_S32(ctx, 7, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 236))); }
        // 0x192c6c: 0x83800a  movz        $s0, $a0, $v1
        if (GPR_U64(ctx, 3) == 0) SET_GPR_VEC(ctx, 16, GPR_VEC(ctx, 4));
        // 0x192c70: 0x8c4200e8  lw          $v0, 0xE8($v0)
        { constexpr uint32_t ps2_gen_pc = 0x192c70u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 2), 232))); }
        // 0x192c74: 0xd01821  addu        $v1, $a2, $s0
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 6), GPR_U32(ctx, 16)));
        // 0x192c78: 0xc0282d  daddu       $a1, $a2, $zero
        SET_GPR_U64(ctx, 5, (uint64_t)GPR_U64(ctx, 6) + (uint64_t)GPR_U64(ctx, 0));
        // 0x192c7c: 0x24040004  addiu       $a0, $zero, 0x4
        SET_GPR_S32(ctx, 4, (int32_t)ADD32(GPR_U32(ctx, 0), 4));
        // 0x192c80: 0x471021  addu        $v0, $v0, $a3
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 7)));
        // 0x192c84: 0x43182b  sltu        $v1, $v0, $v1
        SET_GPR_U64(ctx, 3, ((uint64_t)GPR_U64(ctx, 2) < (uint64_t)GPR_U64(ctx, 3)) ? 1 : 0);
        // 0x192c88: 0x461023  subu        $v0, $v0, $a2
        SET_GPR_S32(ctx, 2, (int32_t)SUB32(GPR_U32(ctx, 2), GPR_U32(ctx, 6)));
        // 0x192c8c: 0x43800b  movn        $s0, $v0, $v1
        if (GPR_U64(ctx, 3) != 0) SET_GPR_VEC(ctx, 16, GPR_VEC(ctx, 2));
        // 0x192c90: 0xc0aab94  jal         func_2AAE50
        ctx->pc = 0x192C90u;
        SET_GPR_U32(ctx, 31, 0x192C98u);
        // 0x192c94: 0x103102  srl         $a2, $s0, 4 (Delay Slot)
        SET_GPR_S32(ctx, 6, (int32_t)SRL32(GPR_U32(ctx, 16), 4));
        ctx->pc = 0x2AAE50u;
        if (!runtime->dispatchGuestBranch(rdram, ctx, 0x2AAE50u, 0x192C90u, 0x192C98u, PS2Runtime::GuestBranchKind::DirectCall, "JAL")) {
            return;
        }
        ctx->pc = 0x192C98u;
    label_192c98:
        // 0x192c98: 0x8e247700  lw          $a0, 0x7700($s1)
        { constexpr uint32_t ps2_gen_pc = 0x192c98u; SET_GPR_S32(ctx, 4, (int32_t)READ32(ADD32(GPR_U32(ctx, 17), 30464))); }
        // 0x192c9c: 0x8c8500ec  lw          $a1, 0xEC($a0)
        { constexpr uint32_t ps2_gen_pc = 0x192c9cu; SET_GPR_S32(ctx, 5, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 236))); }
        // 0x192ca0: 0x8c8300f4  lw          $v1, 0xF4($a0)
        { constexpr uint32_t ps2_gen_pc = 0x192ca0u; SET_GPR_S32(ctx, 3, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 244))); }
        // 0x192ca4: 0x8c8200e8  lw          $v0, 0xE8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x192ca4u; SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 232))); }
        // 0x192ca8: 0x701821  addu        $v1, $v1, $s0
        SET_GPR_S32(ctx, 3, (int32_t)ADD32(GPR_U32(ctx, 3), GPR_U32(ctx, 16)));
        // 0x192cac: 0x451021  addu        $v0, $v0, $a1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 2), GPR_U32(ctx, 5)));
        // 0x192cb0: 0x62102b  sltu        $v0, $v1, $v0
        SET_GPR_U64(ctx, 2, ((uint64_t)GPR_U64(ctx, 3) < (uint64_t)GPR_U64(ctx, 2)) ? 1 : 0);
        // 0x192cb4: 0x14400003  bnez        $v0, . + 4 + (0x3 << 2)
        {
            const bool branch_taken_0x192cb4 = (GPR_U64(ctx, 2) != GPR_U64(ctx, 0));
            ctx->pc = 0x192CB8u;
            ctx->in_delay_slot = true;
            ctx->branch_pc = 0x192CB4u;
            // 0x192cb8: 0xac8300f8  sw          $v1, 0xF8($a0) (Delay Slot)
            WRITE32(ADD32(GPR_U32(ctx, 4), 248), GPR_U32(ctx, 3));
            ctx->in_delay_slot = false;
            if (branch_taken_0x192cb4) {
                goto label_192cc4;
            }
        }
        // 0x192cbc: 0x651023  subu        $v0, $v1, $a1
        SET_GPR_S32(ctx, 2, (int32_t)SUB32(GPR_U32(ctx, 3), GPR_U32(ctx, 5)));
        // 0x192cc0: 0xac8200f8  sw          $v0, 0xF8($a0)
        { constexpr uint32_t ps2_gen_pc = 0x192cc0u; WRITE32(ADD32(GPR_U32(ctx, 4), 248), GPR_U32(ctx, 2)); }
    label_192cc4:
        // 0x192cc4: 0x24020001  addiu       $v0, $zero, 0x1
        SET_GPR_S32(ctx, 2, (int32_t)ADD32(GPR_U32(ctx, 0), 1));
    label_192cc8:
        // 0x192cc8: 0x7bb00030  lq          $s0, 0x30($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192cc8u; SET_GPR_VEC(ctx, 16, READ128(ADD32(GPR_U32(ctx, 29), 48))); }
        // 0x192ccc: 0x7bb10020  lq          $s1, 0x20($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192cccu; SET_GPR_VEC(ctx, 17, READ128(ADD32(GPR_U32(ctx, 29), 32))); }
        // 0x192cd0: 0x7bb20010  lq          $s2, 0x10($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192cd0u; SET_GPR_VEC(ctx, 18, READ128(ADD32(GPR_U32(ctx, 29), 16))); }
        // 0x192cd4: 0xdfbf0000  ld          $ra, 0x0($sp)
        { constexpr uint32_t ps2_gen_pc = 0x192cd4u; SET_GPR_U64(ctx, 31, READ64(ADD32(GPR_U32(ctx, 29), 0))); }
        // 0x192cd8: 0x3e00008  jr          $ra
        ctx->pc = 0x192CD8u;
        {
            const uint32_t jumpTarget = GPR_U32(ctx, 31);
            // 0x192cdc: 0x27bd0040  addiu       $sp, $sp, 0x40 (Delay Slot)
            SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 64));
            ctx->pc = jumpTarget;
            #if defined(PS2X_STRICT_RETURN_DIAGNOSTICS) && PS2X_STRICT_RETURN_DIAGNOSTICS
            (void)runtime->dispatchGuestBranch(rdram, ctx, jumpTarget, 0x192CD8u, 0u, PS2Runtime::GuestBranchKind::Return, "JR $ra");
            return;
            #else
            ctx->pc = jumpTarget;
            return;
            #endif
        }
        ctx->pc = 0x192CE0u;
    }

    void installDirectHardware5(PS2Runtime &runtime)
    {
        // GOW_DIRECT_IPU=0: the movie decoder's IPU channel stop / busy test on the register path (oracle)
        if (const char *v = std::getenv("GOW_DIRECT_IPU"); v && v[0] == '0')
        {
            std::fprintf(stderr, "[gow2-hw] GOW_DIRECT_IPU=0: movie IPU channel stop / busy test on the register path\n");
            return;
        }
        for (const uint32_t address : {0x00191CA0u, 0x00191D00u, 0x00191D50u, 0x00191D60u, 0x00191D6Cu, 0x00191D80u, 0x00191E40u, 0x00191E48u, 0x00191E74u, 0x00191E94u, 0x00191EA4u, 0x00191EB8u, 0x00191EC0u, 0x00191EC8u, 0x00191F98u, 0x00191FB0u, 0x00191FD4u, 0x00191FECu, 0x00192004u, 0x00192018u, 0x00192028u, 0x00192070u, 0x001920A0u, 0x001920F4u, 0x00192138u, 0x00192174u, 0x0019219Cu, 0x001921D8u, 0x00192210u, 0x00192220u})
            runtime.replaceFunction(address, gow2MovieIpuStop);
        for (const uint32_t address : {0x00192BA8u, 0x00192BF0u, 0x00192BF8u, 0x00192C98u})
            runtime.replaceFunction(address, gow2MovieIpuBusy);
    }
#endif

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
#ifdef PS2X_DIRECT_HW
        installDirectHardware(runtime);
#endif
#ifdef GOW2_NATIVE_MC2
        // libmc2 3.0.1 (docs/saves.md): the entry points the game calls (0x26CBF0-0x26DF20, 0x1886B0)
        {
            ps2_native_mc2::Addresses mc2;
            mc2.init = 0x002B81F0u;
            mc2.createSocket = 0x002B8470u;
            mc2.format = 0x002B8500u;
            mc2.getInfo = 0x002B85B0u;
            mc2.readFile = 0x002B8670u;
            mc2.writeFile = 0x002B8790u;
            mc2.createFile = 0x002B88B0u;
            mc2.deleteEntry = 0x002B89A8u;
            mc2.getDir = 0x002B8A90u;
            mc2.mkdir = 0x002B8BC0u;
            mc2.checkCore = 0x002B8F80u;
            mc2.initFlag = 0x002DB250u;
            ps2_native_mc2::install(runtime, mc2);
        }
#endif
        if (std::getenv("GOW_DL_DIAG") && (g_closeTagOriginal = runtime.lookupFunction(0x0014D000u)) != nullptr)
            runtime.replaceFunction(0x0014D000u, gow2CloseTagDiag);
        if (std::getenv("GOW_DL_DIAG") && (g_flipKickOriginal = runtime.lookupFunction(0x0014E380u)) != nullptr)
            runtime.replaceFunction(0x0014E380u, gow2FlipKickDiag);
        if (std::getenv("GOW_DL_DIAG") && (g_movieListOriginal = runtime.lookupFunction(0x00126148u)) != nullptr)
            runtime.replaceFunction(0x00126148u, gow2MovieListDiag);
        // vid::WaitForDMAComplete without the host spinning through its countdown (GOW_DMAWAIT_SKIP=0: the generated code)
        if (!(std::getenv("GOW_DMAWAIT_SKIP") && std::getenv("GOW_DMAWAIT_SKIP")[0] == '0'))
            for (const uint32_t address : {0x00186E08u, 0x00186E18u, 0x00186E20u, 0x00186E28u, 0x00186E90u, 0x00186E94u,
                                           0x00186EECu, 0x00186EF4u})
                runtime.replaceFunction(address, gow2VidWaitDmaComplete);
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
        {
            if (!(std::getenv("GOW_DMAWAIT_SKIP") && std::getenv("GOW_DMAWAIT_SKIP")[0] == '0'))
            {
                g_vsyncWaitOriginal = gow2VidWaitVSyncBody; // its countdown without the host spinning
                for (const uint32_t address : {0x00186D68u, 0x00186D6Cu, 0x00186DC0u, 0x00186DC4u})
                    runtime.replaceFunction(address, gow2VidWaitVSyncBody);
            }
            runtime.replaceFunction(0x00186D38u, gow2VsyncWait); // vid VSync wait (GoW1 0x17A1D0), frame counter
        }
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
