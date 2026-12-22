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

## Verification (PC, port/ram/runs, exe port/fullcheck/bin_ram = 0c0c031, bin_ram2 = 318391f)
- RAM dumps (`GOW_RAMDUMP`, `port/ram/ramuse.py`) on RHOD50 (r50, r50b), PAL80, BOG225, PEGA50 (SPIR20 went into its
  intro FMV, no dump): **0x01F00000-0x01FE8000 (the old pools + old stack range) is 100 % non-zero game data in every
  level**, the main stack range 83 %. Kernel area: only the runtime's own words (probe 0x2F0 / 0x2F8, syscall mirror
  0x12080-0x12280, pools 0x40000 page, the stack canaries / frames) and the game's kernel patch 0x75000-0x7532C;
  0x80000-0xA0000 zero; private heap 0xA0000-0xA2000 used.
- Stacks in use: 2 (RHOD50, PAL80, PEGA50, PEGA40) or 3 (BOG225, SPIR20, the movie runs); never an `[rt-mem] ERROR`
  (canary, exhaustion, non-empty range). With 0c0c031's order the third stack would have hit the kernel patch.
- RHOD50 scene into gameplay and the Zeus fight (z50 / z50b, 183 s scripted fighting): 0 unhandled VIFcodes, 59-60 fps.
- Not run (wrap-up requested): the fight tees with / without RAWCPU on bin_ram2 and `fullcheck.py run --quick`
  (port/ram/seq4.sh is ready: tees, quick set with state.json backed up / restored, the four movie items --redo).
  The change does not touch the GS / VU1 / mesh path, so the tees are expected to stay 0 / 121.

## Console (update_ram2, main md5 0f7e11abecdb57077bdb1314383623af, port/ram/c1.log)
c1 `M 1b Pb Pb 1b 3` (handheld): ACCEPT ok in every test run, menu / intro movie / fight pictures fine
(port/ram/c1_montage.jpg), `[rt-mem]` map + stacks at 0x2C000 in the console log, md5 read back = update_comb3, SD =
log.txt, log_prev.txt, users, lang. Fight fps (gssum) test 46.3 / 45.9 vs default 52.7 / 50.1 (gameplay 51.9 / 52.9
vs 53.9 / 53.1): lower in both pairs, while nothing on the hot path changed (one call per 16 vsyncs, a mutex and three
canaries; guest stack addresses take the same RAM path everywhere). Earlier pairs of identical-path builds spread
40-53 fps (history/status-2026-11.md, comb c1-c3), so 2 pairs do not decide it: **not the default yet**; next: 2-4 more
pairs (port/ram/conwait.sh c2 "1b Pb Pb 1b", console_hw_ram.sh), and if still lower, A/B with GOW_RTMEM_CHECK=0.
Phase 3 (the RHOD50 card st_RHOD50.ps2 as hw_mig) loaded the save but the script stops 20 s after the load (still
"Loading"): port/ram/console_hw_ram.sh adds `LOAD_STAY=<s>` to stay and shoot (not run yet).

## GoW1
The same runtime code (top-of-RAM invocation stacks, `limitAsyncCallbackStackTop`) is in GoW1's ext: port-back
candidate together with c9f467b (GoW1 RAM dumps needed first: which kernel-area ranges GoW1 writes).

## Load from the main menu hung on the console (gow2-comb4, 2026-12-22)
Found while checking the combined candidate (gow2-mipmesh + gow2-ram): on the console a Load from the main menu (phase 3
of console_hw: boot, Load slot 1) stayed on "Loading..." for good: game state stuck at 9 (`[gow2-save] ... 6 -> 9`, no
`9 -> 11`), EE busy, 0 flips. The log has `[IOP] IRX code reached at 0x2787c (caller 0x4345c ...)`: 989snd + 0x177c
(the 0x4d batch, `snd989Batch`) entered as IRX code with `$ra` = 989snd + 0x1d35c (the synthetic resume address), i.e.
the native batch handed the whole batch over; the Switch build has no IRX code (PS2X_IOP_IRX=OFF), so the sound RPC
never returns. Console results (port/comb4/c*/run3): hang with update_comb3 (the default), update_mip2, update_comb4,
update_ram2 (all on the fullcheck start cards st_RHOD50 / st_BOG80); loads with update_sh24 / update_sh20 (standard
hw_mig card) - see "Trigger" below: update_sh24 hangs on the RHOD50 card as well.
- The PC hides it: the PC build has the IRX code (compiled) and runs it silently. With `PS2X_IOP_NATIVE_STATS=1` the
  same Load shows `[snd989-batch] ... IRX 2` and `stops: w13c0/7958:2; by decline line: 7958/L0` and one window
  `compiled 989nomid_irx=244 smpd_irx=1014` (port/comb4/runs/irx_comb4): the 0x4c plugin call to SMPD 0x7958, which
  had no native handler.
- SMPD 0x7958(slot) = the vag bank slot free, fn 03's (0x7878) counterpart: s0 = 0x72b8(slot) (0x9bf4 + 12 slot),
  0x4394([s0 + 4], [s0 + 8]) = 0x4190(address, size, 0, 0x10) (the IOP RAM block back to SMPD's pool, merged with free
  neighbours), [s0] = [s0] == 2 ? 3 : 0, 0x2a10(1) (the status block to the EE), returns 0. The Load releases the
  title screen's vag bank slots (2 calls per Load, PC).
- **Fix (ext gow2-comb4 608fd31)**: case 0x7958 in `smpdFn` (iop_native_snd989_set.cpp) and `smpdPoolFree(kind)`:
  smpdSpuFree's body (0x4330 = kind 1) generalised to kind 0 (no 0x40 guard, no #76; the branch at 0x4234 skips
  0x423c .. 0x4248); cycles counted per instruction as the IRX path. `GOW_NATIVE_SMPD_7958=0` declines (old
  behaviour). PC: BOG80 / RHOD50 Load `IRX 0`, `smpd7958 slot free:2`, 9 -> 11 (port/comb4/runs/fix_*).
- Trigger: **the save, not a code change**. Console cross-check (phase 3, port/comb4/c11, c12): update_sh24 (before
  c9f467b) hangs the same way on the RHOD50 card; update_comb3 loads the standard hw_mig card (9 -> 11). The PC build
  with c9f467b's pools put back at 0x01F00000 (ext gow2-comb4-pooltest, diagnosis only, port/comb4/runs/irx_pool) still
  makes both 0x7958 calls. So every earlier build hung on these saves (the fullcheck level start cards st_RHOD50 /
  st_BOG80, made on the PC); the console checks only loaded hw_mig, whose Load frees no vag bank slot. Nothing in
  gow2-ram or c9f467b is involved; a player save in such a spot would have hung the console default too.
- New checks so it cannot come back unseen: fullcheck runs every item with `PS2X_IOP_NATIVE_STATS=1` and judges
  `IRXCODE` when any IRX code ran (a path the Switch cannot run); QUICK now has level:RHOD50 and
  boss:Zeus_Blade_of_Olympus ([fullcheck.md](fullcheck.md)). The console scripts (port/ee1/console_hw.sh,
  port/hw/console_hw.sh, port/ram/console_hw_ram.sh) print `LOADCHK ok` / `LOADCHK FAIL` after every phase 2 / 3 Load (game state 9 -> 11).
- The new IRXCODE judge found a second such path at once: the fullcheck PEGA10 warp ran 989snd batch w1410/2ea0 into
  IRX code (decline `L100037` = 989snd grain type 37 not transcribed). Grain 37 (0x5808) is a random goto: label =
  rand() (0xc750) % (byte 1 - byte 0 + 1) + byte 0, then the label grain (type 35) as grain 36; native since ext
  gow2-comb4 6d5635c (PC: PEGA10 warp IRX 0; 989snd shadow 0 mismatches, port/comb4/g37chk.sh). Every build before it
  would hang the Switch where such a sound plays.
