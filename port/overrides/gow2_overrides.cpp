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
#include <thread>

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
    }
}

PS2_REGISTER_GAME_OVERRIDE("God of War II (SCUS-97481)", "SCUS_974.81", 0x00100008u, 0u, applyGow2Overrides)
