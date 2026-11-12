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
