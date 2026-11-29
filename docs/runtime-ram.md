# The runtime's own EE RAM (what the port writes that the game did not ask for)

Agent gow2-ram, 2026-11-29, ext branch `gow2-ram` (worktree `ext/PS2Recomp-cmp`, off gow2-switch 99d7b3c). Same class
of bug as the RHOD50 / Zeus hang ([fullcheck.md](fullcheck.md)): anything the runtime keeps in guest RAM must sit where
GoW II never puts data. On a real PS2 the kernel owns 0x0-0x80000 and the game cannot allocate there; GoW II's ELF
loads at 0x100000-0x37FE00 and the game manages everything above it up to the main thread stack at the top of RAM.

## Map (gow2-ram)
| range | owner | what | since |
|---|---|---|---|
| 0x2F0 / 0x2F8 | runtime | syscall table probe words (`initializeEeKernelState`) | old |
| 0x11D80-0x12180 | runtime | syscall table mirror (0x80011F80 +- 4 * n, only overridden entries) | old |
| 0x14000-0x30000 | runtime | interrupt / callback (EE invocation) stacks, 16 KB each, first arena | gow2-ram |
| 0x30000-0x61000 | runtime | RPC packet / dummy RPC server / TLS / boot-mode pools (Kernel/Syscalls/Helpers/State.h) | c9f467b |
| 0x62000-0x74000 | runtime | invocation stacks, second arena | gow2-ram |
| **0x75000-0x75330** | **game** | 0x330 bytes of GoW II's own code copied from ELF 0x2DDA60 (an SDK kernel patch, `lui v0,0x8007 ...`) | - |
| 0xA0000-0xFF000 | runtime | private guest heap (`guestMalloc`: SIF packets, MPEG callback data, thread stacks the game leaves to the kernel, IOP host allocations; set by `setPrivateGuestHeap` in port/overrides/gow2_overrides.cpp, as GoW1) | old |
| 0x100000-0x37FE00 | game | ELF | - |
| 0x37FE00-0x2000000 | game | level data, heaps, main thread stack (SetupThread stack -1: top of RAM) | - |

Before: the invocation stacks were carved from below the main thread's stack (`limitAsyncCallbackStackTop`: 0x01FE8000
in GoW II) down to 0x01F31000, and the pools sat at 0x01F00000-0x01F31000; both ranges are game memory (RAM dumps:
100 % non-zero in RHOD50, see below). The first layout of gow2-ram (0c0c031) put the stacks at 0x62000-0x80000 top down:
the third stack would have landed on the game's kernel patch at 0x75000 (found in the RAM dumps; GoW II used only two
stacks in every run, so it never happened); 318391f moved the arenas below it.

Not runtime-owned (the game asked for them): the main thread stack, SetupThread's argument block, VSync flag / tick
words, CD / SIF / pad / memory-card result buffers, every DMA target.

## Guard / diagnostics (ps2_runtime.cpp, EeScheduler.cpp)
- `[rt-mem] runtime EE RAM: ...` at the first check: the map above + the ELF range; `[rt-mem] ERROR` if the ELF
  reaches into the kernel area or the private heap overlaps it.
- `[rt-mem] invocation stack <n>: <lo>-<hi>` per new stack; arenas exhausted = explicit error (was: silent overlap).
- A stack range that is not all zero when it is taken (game data) is reported and skipped.
- Each stack's lowest 64 bytes hold a canary, checked every 16 vsyncs (EeScheduler VBlankStart ->
  `ps2RuntimeCheckGuestAreas`); an overrun (a handler deeper than 16 KB) is reported once per stack. `GOW_RTMEM_CHECK=0`
  skips the canary checks.
- Earlier tools: `GOW_EEW_WATCH=<lo>:<hi>` (IOP-side writes into an EE range), `[rpc-fallback]`, `GOW_RAMDUMP=t1,t2`
  (port/overrides/gow2_overrides.cpp) + `port/ram/ramuse.py <dump>...` (non-zero pages per range).

## Verification
(see the sections below)
