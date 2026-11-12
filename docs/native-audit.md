# Hardware-model audit of the shipped path (gow2-hw4, 2026-11-12)

Question: which PS2 hardware models (register files, DMA controller, chip state machines) does the shipped Switch /
PC path still use, and how often? User order: no emulation in the shipped path, everything native (EE game code stays
recompiled). Scope of this audit: VIF / GIF / DMA register paths, SIF, GS registers and memory, EE timers / INTC,
CDVD, pad / SIO2, SPU2 registers. Two areas belong to other agents and are only listed here: the VU1 packet path
(VIF1 command walker, VU1 programs: [vu1.md](vu1.md), gow2-nat*) and the IOP side (989snd / SMPD IRX code, IOP kernel
HLE, IOP CDVD / sound: [iop-native.md](iop-native.md), gow2-iopn*).

## How it is measured
`GOW_IO_HIST=<s>` (ps2_runtime.cpp `ioHistKey`): every EE access that reaches a hardware address is counted per
(op, address, pc, ra); the native services count their own entries too (`dmaW32` / `dmaR32` = the DMA service's
register-shaped entry `eeDmaStore` / `eeDmaLoad`, `timR32` / `timW32` = EE timer service, `gsW64` / `gsR64` = display
service, `dmaC` / `dmaN` / `sprTo` / `sprFrom` / `sprToS` / `sprFromS` / `dmaCfgR` / `dmaCfgW` / `gsFinR` / `gsFinW` =
the direct calls). `R32` / `W32` / `W64` lines with a pc are accesses on the generic register path (the recompiler
did not resolve the address). The IOP side has `GOW_IOP_IO_HIST` (0 accesses since gow2-iopn).
Run: `port/hw4/run.sh A <name> GOW_IO_HIST=60` (not in git: boot, title, New Game, scenes, intro movie, combat
tutorial, fights; 480 s; the cumulative table at 420 s below).

## Result (PC, ext gow2-hw 931eaab + master 549492f, run A, counts in 420 s)

| Area | What the shipped path does now | Count (old path -> now) |
|---|---|---|
| Generic register path (address in a GPR) | **none left**: the last one, VIF1 CHCR read + store at boot (0x14D130 / 0x14D140), is now `dmaDirectChannelConfig` / `dmaDirectSetChannelConfig` | 2 -> 0 |
| Engine scratchpad copies (0x101808, 0x118FE0, 0x119960, 0x12B930 toSPR; 0x167048, 0x168290 fromSPR chain) | one `scratchpadDirectStart` per copy (was 4-5 constant-address register stores each: MADR / QWC / SADR / D_STAT / CHCR latched, CHCR.STR started the copy) | ~148k register stores -> 39k direct calls |
| D_STAT clears (0x1000E010) | dropped with the sites above (no DMA status is kept) | 40.6k -> 0 |
| VIF0 chain at boot (0x18AE28) | `dmaDirectSetChannelConfig` (TTE) + `dmaDirectChain` | 5 -> 0 register stores |
| Movie DMA / display / scratchpad deinterleave / GS FINISH | direct calls since gow2-hw1 ([iop-native.md](iop-native.md) "Direct hardware calls") | unchanged |
| Movie IPU channels (0x191CA0 stop, 0x192BA8 busy test) | no access (nothing runs on the IPU channels natively; STR never set) | 6 stores + 14 loads per movie -> 0 |
| VIF1 / GIF packets (sceDmaSend, the movie chains) | native DMA data path: `sendDmaChain` / `sendDma` straight from the call; no channel state except the named TTE set-up | (not register accesses) |
| GS privileged registers | display service (`gsDisplayStore` on a named `GSDisplayState`, `gsStatusLoad`), reached by the recompiler's constant-address 64-bit stores / loads and the direct calls | ~17k stores per register, 3.8k CSR loads |
| GS memory | no 4 MiB GS memory image since gow2-gstex ([gs.md](gs.md) "Native texture store") | - |
| EE timers | T0 / T1 written once at boot (modes 0x82 / 0x83: count only, no compare / overflow); the count reads (T0 92k, T1 13k) are the recompiler's constant-address calls of the timer service, which computes the count from the guest cycle total (native clock); no stepping, no timer interrupt (libkernel's alarm system 0x2D5428 / 0x2D5588 overridden) | unchanged |
| INTC, SIF registers, VIF / GIF registers, IPU registers, SIO | **never accessed** by game code (0 in runs A, B, C); interrupt handlers are called by the runtime (DMA-end causes queued by the services); SIF RPC is C++ (`Kernel/Stubs/SIF.cpp`, no SIF DMA channel or register) | 0 |
| CDVD (EE side) | `sceCd*` stubs read the extracted disc files (no CDVD register model) | - |
| Pad / card (EE side) | scePad2 / libmc2 overrides (native pad, native save store); SIO2 / pad / card IRX not loaded | - |

What remains of a "register model" in the runtime code (not reached by GoW II): `PS2Memory::readIORegister` /
`writeIORegister` keep a generic `m_ioRegisters` map, the VIF1 register file (`vif1_regs`, written by 0x10003Cxx stores),
GIF_STAT composition and fixed SIF register answers. They serve only the generic register path, which GoW II no longer
reaches (0 accesses); a new access would show up in `GOW_IO_HIST` as an `R32` / `W32` line with its pc. The DMA service
still latches register-shaped stores (`eeDmaStore`) for the oracle switches below and for any constant-address site not
overridden; in run A only the oracle / check stores reach it.

Out of scope (listed only):
- VU1 packet path (gow2-nat15): `processVIF1Data` (VIF1 command walker: UNPACK / MSCAL / DIRECT / MSKPATH3), the VU1
  programs (typed decoders, families, particle program), the 16 KB VU1 data memory and register file as carried state.
- IOP (gow2-iopn15): 989NOMID / SMPD compiled IRX code on the IOP run loop, the IOP kernel HLE (threads, semaphores,
  sifcmd, timrman), IOP-side CDVD reads for streams, the SPU2 as the native SoundEngine fed by the native LIBSD.

## Oracle switches (all default on = direct)
- `GOW_DIRECT_HW=0`: every direct-hardware override off (gow2-hw1's and these).
- `GOW_DIRECT_DMACFG=0`: boot VIF1 TTE set-up (0x14D0D8) and VIF0 chain (0x18AE28) on the register path.
- `GOW_DIRECT_SPR=0`: the engine's six scratchpad copy sites on the register path.
- `GOW_DIRECT_IPU=0`: the movie decoder's IPU stop / busy test on the register path.
- `GOW_SPR_CHECK=1`: the scratchpad overrides also latch MADR / QWC / SADR as before and `scratchpadDirectStart`
  compares its arguments with them (`[spr-check] calls=... mismatches=...`).

## Verification (PC, run A)
- Direct vs oracle (`GOW_DIRECT_SPR=0 GOW_DIRECT_DMACFG=0`): same register-path sites except the converted ones, the
  same 3760 movie pictures (VIF1 chains) and 7518 GIF chains, gameplay and fights at 60 fps on both, screenshots
  matching scene for scene.
- `GOW_SPR_CHECK=1`: 39 159 scratchpad copies (26 186 toSPR, 12 973 fromSPR chain), **0 mismatches**: every direct
  call carries the values the register path latched. The copy itself is the same code on both paths
  (`scratchpadNormalCopy` / `scratchpadChainCopy`, split out of the register path's handler).
- The VIF1 TTE set-up: `dmaCfgR` / `dmaCfgW` once at boot, after which every VIF1 chain sends its tags as before
  (the chain sender reads TTE from the same named word on both paths).

## Verification (PC, run M = intro movie at once, all four switches off vs on; ext + master 1cb76fd)
- `GOW_IO_HIST` after 180 s, direct: **no `dmaW32` / `dmaR32` and no generic `R32` / `W32` line at all**; left are the
  direct calls, the display service (`gsW64` / `gsR64`) and the timer service (`timR32` / `timW32`). Oracle: the 2
  generic VIF1 accesses, ~38k DMA register stores (scratchpad sites, D_STAT), the IPU stores / 14 loads.
- Movie: 3758 pictures served, `ended=1` on both; the 400 `GetPicture` diagnostics (frame, pts, sum) identical;
  `missing_audible=0` in every audio window on both.
- `GOW_SPR_DIAG=1` (the movie sound's deinterleave copies, gow2-hw1's direct path on both): all 26 870 copies with the
  same arguments and the same destination bytes; one source hash differs (it spans the interleave's skipped quadwords,
  i.e. the other channels' data, filled at another moment).
- Save / load (`port/hw4/run.sh B` with the menu driven relative to the save request, then `C` on that store): format +
  first save (game states 17 -> 19 -> 20 -> 11, the store created with its 14 files), then Load
  from the title menu into gameplay.

## Console (handheld, 2026-11-12, update_hw4a / update_hw4b = gow2-switch 801a049, now the default)
Intro movie 3758 pictures + ended, `missing_audible=0` in all 36 windows, all 26 870 movie scratchpad copies
byte-equal to the PC oracle; save into slot 2 of a migrated card copy and Load into gameplay; fight 39.5 fps vs 37.2
on update_iopn15b in the same session. Details in status.md (gow2-hw4 section).
