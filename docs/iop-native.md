# IOP, memory card and hardware access: what is native, what is still emulated

User order (2026-11-11): everything still emulated becomes native, except the EE game code (stays recompiled).
Agent gow2-iopn. Ext branch **gow2-iop** (worktree `ext/PS2Recomp-iop`, on gow2-switch 1655058), merged into
**gow2-switch 68ad9d4**. GoW1's method and
history: GoW1 `docs/native-port.md` (IOP sections), GoW1 `docs/memory-card.md`, GoW1 `docs/sound.md`.

## Where things stand (2026-11-11)

| Piece | Before | Now (gow2-iop) |
|---|---|---|
| SIO2MAN, SIO2D, DBCMAN, DS2U_D, MC2_D (pad / card IRX) | compiled IRX code (iopn_*) on the IOP run loop + HLE kernel | **not loaded**; DBCMAN's RPC servers and MC2_D's card commands answered by C++ (`NativeDbcService`, ps2xIOP/src/modules/dbcman.cpp), GoW1 nat-iop1 code, the five IRX are byte-identical in GoW II |
| LIBSD | compiled IRX + GoW II-hash overrides | **not loaded**; native import library (989snd / SMPD's libsd imports call C++), GoW1 nat-iop2 |
| 989NOMID (989snd), SMPD | compiled IRX code on the IOP run loop | unchanged (next, see "Remaining") |
| IOP kernel (threads, semaphores, timrman, sifcmd, ...) | HLE in ps2xIOP/src/emulator | unchanged (needed while 989NOMID / SMPD run) |
| Memory card | MC2_D compiled code on the card image | native MC2_D command service on the same `play.mcd` image (format unchanged: no migration needed) |
| EE timers / IPU / DMA / GS privileged | native register services | unchanged; inventory below |

`GOW_NATIVE_PADMC=0` loads the pad / card IRX again, `GOW_NATIVE_LIBSD=0` loads LIBSD again (the oracles).
On the Switch `GOW_NATIVE_PADMC=0` / `GOW_NATIVE_LIBSD=0` go in env.txt like any other variable.

## Measurements (PC oracle, ext gow2-iop, RelWithDebInfo, 2026-11-11)
Runs: `port/iopnat/inv.sh` (not in git; logs `port/iopnat/<run>.log`, summaries `tools/iop/invsum.py`).
- A = boot, title, New Game, in-engine scenes, intro movie (game fps 0.2 while it plays), combat tutorial, fights
  (480 s, no Skip Cutscenes).
- B = Skip Cutscenes, New Game, debug save menu (`GOW_DEBUG_SAVE`) on a missing card file: format + save (105 s).
- C = boot with B's card, Load from the main menu (left stick down at 12 s, X at 15 s), gameplay at 24 s (80 s).

### IOP interpreted share (`PS2X_IOP_NATIVE_STATS=1`)
**0 interpreted instructions** in all three scenarios: A 1.09 G native / 0 interpreted, B 232 M / 0, C 246 M / 0
(the 8 IRX all load at their compiled bases with matching hashes; the stats line now also lists any interpreted code
by module + offset, `interp_pcs=`). So no interpreter path is reached; what remains of "IOP emulation" is the R3000
context / run loop and the HLE kernel around compiled code, not interpretation.
IOP time on the PC (5 s windows, IOP thread): 95-170 ms total, of it 40-140 ms in IRX code, ~7-20 ms in the sound
mixer.

### Hardware-access inventory (`GOW_IO_HIST=30 GOW_IOP_IO_HIST=30`)
`GOW_IO_HIST` now runs for the whole process: each new (op, address, pc, ra) is printed when first seen
(`[io-first] t=...`), the cumulative table every 30 s; it also lists the accesses served by the native register
services (`timR32/timW32` with the stored mode / compare value, `dmaR32/dmaW32`, `gsW64/gsR64`; pc = 0 there).
`GOW_IOP_IO_HIST` likewise for the IOP.
- **IOP: 0 hardware accesses** in A, B and C (the compiled IRX code reaches no IOP register; LIBSD's bus setup is a
  native override, the SPU2 is the native SoundEngine).
- **EE, A (all phases): 83 sites**, B (save, format) the same 83 sites, C (load) a subset (30). Saving and loading add
  no hardware access (the card is an IOP service reached by SIF RPC).
  - EE timers: T0 count ~93k reads, T1 count ~13k reads (native EE clock `eeTimerLoad`), T0 / T1 mode written once
    at boot. **No T2 / T3 and no compare / overflow interrupt use** (libkernel's alarm timer system 0x2D5428 / 0x2D5588
    is overridden as no-ops): no event-mode timer is reached.
  - **IPU registers (0x10002000-0x10002030): never accessed.** The 65 constant IPU accesses in libmpeg are dead; the
    movie decoder is the native libmpeg2 path. The IPU DMA channels are touched only at movie open (IPU_TO
    0x1000B400/10/20 from 0x192C98, 14 times; IPU_FROM once at 22.7 s): served by the native DMA service.
  - Movie display / DMA layer (0x2A8D5C-0x2AAF3C, from 0x2A91D0 / 0x2A9214 / 0x2AAD48 / 0x192C98, one set per picture,
    3759 pictures): VIF1 0x10009000/20/30 and GIF 0x1000A000/20/30 channel stores, D_STAT clears (0x1000E010),
    SMODE2 / DISPFB / DISPLAY (0x12000020/80/90/A0) stores. The register address is in a GPR, so the recompiled code
    goes through the generic `runtime->Store32/64` path, which hands them to the same native DMA / display services.
  - Scratchpad DMA polling 0x190208-0x1902B4 (from 0x1905A0): SPR channel CHCR / MADR / QWC reads and stores,
    ~27k each (generic path -> native DMA service).
  - GS CSR: FINISH handler 0x18A314 writes CSR (26.5k, generic path); the native display service (`gsW64` / `gsR64`)
    takes ~17k PMODE / SMODE2 / DISPFB / DISPLAY stores and ~30k CSR reads.
  - Not accessed: VIF / GIF registers, SIF registers, INTC, SIO, the IOP.
  (`[other]` R128 reads of 0x1721E0-0x172240 from 0x1919D4 are EE RAM, not hardware.)

## Native pad / card / LIBSD: verification (PC)
- Load lines: `[IOP:native] 'cdrom0:\MC2_D.IRX;1' served natively, IRX not loaded` (SIO2MAN, DBCMAN, SIO2D, MC2_D,
  DS2U_D, LIBSD); 989NOMID and SMPD still load at 0x26100 / 0x4CD00 (their compiled bases: the five pad / card IRX and
  LIBSD keep their IOP RAM range reserved) and run 100 % compiled code.
- Save / load: B (format + save) gives the same game-state sequence as the IRX build (17 -> 19 -> 20 -> 11); the card
  has the same directory tree (`BASCUS-97481GOWII`, index + data00-09.bin); 872 bytes differ between the two cards
  (save times, ECC). **Saves are interchangeable**: the native build loads the IRX build's save and the IRX build
  loads the native build's (C runs, gameplay at 24.1 s both ways).
- Sound: LIBSD call traces (`GOW_SND_LIBSDLOG`, `tools/iop/sndtrace_cmp.py` from GoW1). Gameplay with fights (Skip
  Cutscenes, 180 s, both builds side by side, `port/iopnat/sndgp.sh`): **99.3 % of RPC segments with equal LIBSD calls**,
  PCM RMS per 10 s within 3 %, Note2Pitch 159,584 calls checked against LIBSD.IRX, 0 mismatches. Title + New Game + scenes,
  75 s: IRX LIBSD vs native **96.8 % of RPC segments with equal LIBSD calls**, native vs native (run-to-run noise)
  97.4 %, once the IOP RAM source addresses are normalised (without the LIBSD / pad IRX the IOP heap starts lower, so
  the VoiceTrans source buffers move: 0x11E888 -> 0x11A008, same bytes, same SPU addresses). Note2Pitch: 1861 calls
  checked against LIBSD.IRX, 0 mismatches.

## Console verification (handheld, max clocks, 2026-11-11, test package update_iopn1)
Package `port/switch/out/update_iopn1` (ext gow2-iop a26c51a, main md5 29339829..., ELF /root/elf_iopn1.elf; built
in its own WSL dirs `/root/src-gow2-iop`, `/root/gow2-iop-build`). Scripts `port/iopnat/console.sh` (scripted run) and
`port/iopnat/console_ctl.sh setup|restore` (interactive), logs `port/iopnat/sw1..sw3/` (not in git). Saves only on a
test card copy (`GOW_MC0=sdmc:/switch/gow2/iopn_test.mcd`, the PC-made card with one save in slot 1); the users'
`users/*/play.mcd` were not touched.
- Log: the six IRX `served natively, IRX not loaded`; `PS2X_IOP_NATIVE_STATS`: 0 interpreted instructions.
- Save: New Game -> debug save menu -> Yes -> slot 1 shows the PC save, slot 2 Empty -> **Save Complete** (game states
  17 -> 19 -> 20 -> 11). The card read back over FTP: 135 bytes changed (slot 2 + directory times).
- Load: fresh boot, title menu (the d-pad moves the cursor; the bot's `setStick` did not), Load -> slot 2 (the console's
  save) -> gameplay (states 3 -> 5 -> 6 -> 9 -> 11). The PC IRX build (oracle) loads the same console-written slot 2.
- Sound: `[audio-stats]` missing = 0 in every 5 s window after boot (one boot window as always); music and SFX levels
  as on the PC (level 4900-6000 in fights).
- Numbers once (no tuning, user's priority): fights 33-40 fps (`[gs-hw-present]`; update_ee2 fights 31-35 in earlier
  sessions), `iop_ms` 615-650 per 5 s window in fights (~3.7 ms per frame at 33 fps; gow2-ee measured ~3.6 ms per
  frame on update_ee2).
- Console left: update_ee2 back (md5 dedd201e... read back), test env.txt / gow2.pnach / iopn_test.mcd (+ its .bak)
  deleted, `lang/` kept, lock removed.

## Remaining (the order for the next agent)
1. 989NOMID (989snd) and SMPD as native services at their RPC API level (0x123456 main, 0x123457 loader, SMPD's SIDs):
   GoW1's nat-iop3..9 started this routine by routine (GoW1 docs/sound.md, ext agent/natiop2: status commands
   0x41/0x42/0x4a/0x4b, SMPD fn 02/1a/0b, part of the tick) and did not finish it (weeks of work). GoW II's 989NOMID
   differs from GoW1's by 100 bytes, SMPD more (GoW II reads the TOC through ioman).
2. With no IRX code left: the IOP kernel HLE, run loop and IOP clock go (GoW1 docs/native-port.md "Plan: the IOP OS HLE
   and the guest IOP clock"); the tick and stream refills are driven by the audio output.
3. Memory card at the libmc2 level (sceMc2* on the EE to a host save store): today the EE's libmc2 (Sony library code,
   recompiled with the game) builds the PS2 card file system over the native MC2_D page service. A host store needs a
   lossless play.mcd -> host-files migration (tools/mcls.py already walks the card).
4. The movie display / DMA layer, the scratchpad DMA polling and the FINISH CSR store (inventory above) as direct
   native calls instead of the generic register path.
