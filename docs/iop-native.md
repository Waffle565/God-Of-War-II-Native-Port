# IOP, memory card and hardware access: what is native, what is still emulated

User order (2026-11-11): everything still emulated becomes native, except the EE game code (stays recompiled).
Agent gow2-iopn. Ext branch **gow2-iop** (worktree `ext/PS2Recomp-iop`, on gow2-switch 1655058), merged into
**gow2-switch 68ad9d4**, again at **fa50046** (b0bc546: 989snd / SMPD pieces) and **1ea2d19** (bd2358b: audio clock), **ad32f8f** (758c781: SMPD fn 0b methods, stream channel step; Switch inputs
`/root/g2sw/inputs/iopn` updated, the old 989NOMID file in `inputs/iopn.pre-gow2-iopn4`), **02ca8f2** (e9f21fb: 989snd's whole tick, cmd 0x5a; inputs `iopn.pre-gow2-iopn5`).
GoW1's method and
history: GoW1 `docs/native-port.md` (IOP sections), GoW1 `docs/memory-card.md`, GoW1 `docs/sound.md`.

## Where things stand (2026-11-11)

| Piece | Before | Now (gow2-iop) |
|---|---|---|
| SIO2MAN, SIO2D, DBCMAN, DS2U_D, MC2_D (pad / card IRX) | compiled IRX code (iopn_*) on the IOP run loop + HLE kernel | **not loaded**; DBCMAN's RPC servers and MC2_D's card commands answered by C++ (`NativeDbcService`, ps2xIOP/src/modules/dbcman.cpp), GoW1 nat-iop1 code, the five IRX are byte-identical in GoW II |
| LIBSD | compiled IRX + GoW II-hash overrides | **not loaded**; native import library (989snd / SMPD's libsd imports call C++), GoW1 nat-iop2 |
| 989NOMID (989snd), SMPD | compiled IRX code on the IOP run loop | **native in the Switch build** (no IRX code since gow2-iopn33; images loaded as data, see "Audio: final state" below); history: the per-frame paths are hand-written C++ overrides (GoW1 natiop2, remapped, plus GoW II pieces), since gow2-iopn5 989snd's whole tick 0x108c4 (voices, sound list, stream ticks, sound ends) in one native call, since gow2-iopn6 with its last fallbacks (only 0x391c's effect depth ramps decline) and the batch 0x4d as one native call, since gow2-iopn7 grain 4, SMPD fn 0c / 1c / 1d / 1f and cmds 0x0b / 0x64 / 0x4e; since gow2-iopn17..19 SMPD's boot 0x3050, the loader thread 0x4718 with 989snd #129, the tick thread 0x7810 / alarms 0x7844 / 0xf50 and 989snd's RPC function 0x1878: see "989snd / SMPD native pieces" |
| IOP kernel (threads, semaphores, timrman, sifcmd, ...) | HLE in ps2xIOP/src/emulator | unchanged: C++ HLE, it schedules the native thread state machines; **no IRX code in the Switch build since gow2-iopn33** (`PS2X_IOP_IRX=OFF`: no compiled modules, no interpreter; the IRX images are data) |
| IOP clock | EE guest cycles / 8 only | EE grants with a floor set by the audio output ("Audio clock"); **since gow2-iopn33 the audio output alone after the first audible sample** (EE grants only for boot) |
| Memory card | MC2_D compiled code on the card image | native MC2_D command service on the same `play.mcd` image; **since gow2-hw1 (ext gow2-hw) the EE's libmc2 calls are native on a host save store `play.saves/` (plain files), the image migrated once and kept: [saves.md](saves.md)**; `GOW_NATIVE_MC2=0` = libmc2 + MC2_D on the image (oracle) |
| EE timers / IPU / DMA / GS privileged | native register services | unchanged, except (gow2-hw1) the movie DMA / display layer, the scratchpad copy and the GS FINISH handler: direct native calls, see "Direct hardware calls" below |

`GOW_NATIVE_PADMC=0` loads the pad / card IRX again, `GOW_NATIVE_LIBSD=0` loads LIBSD again (the oracles).
On the Switch `GOW_NATIVE_PADMC=0` / `GOW_NATIVE_LIBSD=0` go in env.txt like any other variable.

## Audio: final state (gow2-iopn42, 2026-11-17)
The audio work is finished: everything the Switch build runs for sound is C++; the IRX code survives only as the PC
oracle.
- **Switch build** (`PS2X_IOP_IRX=OFF`, the shipped configuration): no compiled IRX module and no R3000 interpreter are
  built (`PS2X_IOP_NO_IRX`, registry `iop_native_none.cpp`). Native: the pad / card services (DBCMAN, MC2_D; libmc2 on
  the host save store, [saves.md](saves.md)), LIBSD as a typed C++ library, 989snd (989NOMID) and SMPD - their RPC
  function and batches (0x4d, cmd 0x68's plugin calls incl. SMPD fn 0b), the tick 0x108c4, the request / stream loader
  / voice transfer / fill-done threads, SMPD's boot, reader, CD, loader and tick threads, the external (movie) streams
  - on the C++ IOP kernel services (threads, semaphores, sifcmd: they schedule the native thread state machines; no pc
  / ra since gow2-iopn37, no sp since gow2-iopn40), the audio clock and the C++ SPU2 mixer (`SoundEngine`, mixer lanes).
  The IRX images are still loaded as **data**: the native code reads 989snd's / SMPD's tables and state at base +
  offset (IOP RAM is the shared state the EE sees through SIF), and the import stubs in the module text route the
  kernel calls. Paths never reached by GoW II stay unconverted (989snd's loader RPC server 0x1964, the CD recovery
  0x230 on a drive error, the error / decline paths listed per section): reaching IRX code is an error
  (`[IOP] IRX code reached`, `irx_reached=` - 0 in every PC and console check), never interpreted.
- **PC oracle build** (`PS2X_IOP_IRX=ON`, PC only): additionally builds the compiled IRX modules (`iopn_*.cpp`, generated
  by tools/iop/iopn_sync.sh), the R3000 interpreter and the IRX-shaped stack frames (`IopOracleAddr`, `IOP_IRX_ONLY`);
  used only to check the native code: the shadows (`GOW_SND989_SHADOW=1`, `GOW_SMPD_SHADOW=1`: native prediction vs
  the IRX code per call), the `GOW_NATIVE_*=0` / `GOW_NATIVE_PADMC=0` / `GOW_NATIVE_LIBSD=0` fallbacks, `PS2X_IOP_COVER`.
- **Cost** (console fights, update_iopn42b): the IOP's share of the EE thread `iop_ms` ~145 ms per 5 s; SMPD fn 0b
  ~29.5 us per call after the gow2-iopn42 cut ("SMPD fn 0b's cost" in "Step 6"); what is left there is the Engine's
  generic byte-overlay work, a structural item (a word-granular store log), not a local hot spot.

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

### Direct hardware calls (gow2-hw1, ext gow2-hw, master gow2_overrides.cpp `installDirectHardware`)
The three register-path items of the inventory are game overrides that call the runtime's native services with the
values the code would have stored (new `PS2Memory` entry points, `PS2X_DIRECT_HW`): no channel, D_STAT, D_SQWC, CSR or
display register is written or read on these paths. `GOW_DIRECT_HW=0` = the recompiled helpers on the register path.
- Movie DMA helpers (Sony movie sample library, channel table 0x2D9340, mode table 0x33E9D8): 0x2AAEC8 send chain ->
  `dmaDirectChain` (VIF1 / GIF picture packets), 0x2AAE50 send normal -> `dmaDirectNormal` (IPU: nothing to move),
  0x2AAE08 set mode: D_SQWC not stored.
- Movie display: 0x2AA880 (per picture SMODE2 / DISPFB1 / DISPLAY1, left on the generic path by the recompiler) and
  0x2A8C78 (DISPFB2) -> `gsDisplayStore`.
- Scratchpad copy 0x1901E8 (movie sound ADPCM deinterleave) -> two `scratchpadDirect` calls (toSPR interleave, fromSPR).
- GS: 0x18A278 (FINISH handler) and 0x18A328 (its install, CSR = 6) -> `gsFinishPending` / `gsFinishAck`.
Overrides of game code are the recompiler's own output with only those accesses replaced (registered for the entry and
every resume pc; regenerate them if the recompiler changes); the pure helpers are C++.
Check (PC, intro movie at once, `port/hw/run.sh M`): movie 3758 pictures served and ended on both paths, audio missing
in 1 of 78 windows on both; `GOW_SPR_DIAG=1`: all 26 870 scratchpad copies with the same arguments and the same
destination bytes (FNV) on both paths; `GOW_IO_HIST`: register-path accesses 732k -> 200k per 180 s, the generic sites
in 0x2AAxxx / 0x1902xx / 0x18A314 / 0x18A35C / 0x2AA92C-0x2AA950 / 0x2A8D5C / 0x2AAE3C gone (left: one VIF1 CHCR read +
store at boot, 0x14D130 / 0x14D140, and the native services' own counters); save + load and gameplay unchanged.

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

## 989snd / SMPD native pieces (agent gow2-snd, 2026-11-11)
Step 1 of the user's order (989snd + SMPD as native services, IRX not needed) is a long transcription (GoW1 took seven
agents for part of it). This agent brought over everything GoW1 had done and added GoW II pieces; the IRX stays
loaded and runs whatever is not transcribed yet (each native piece declines a call it cannot serve; the IRX code then
runs that call, compiled, never interpreted).

**How GoW1's code was ported** (ext gow2-iop, ps2xIOP/src/native/iop_native_snd989.cpp, iop_native_snd989_set.cpp,
iop_native_smpd.cpp + the shadow / dispatcher glue of GoW1 agent/natiop2 569d093..4848b52):
- GoW II's 989NOMID is the same 989snd build with a few edits: aligning the two images instruction by instruction
  with relocations masked (`.rel.text` of disc/989NOMID.IRX), 31 741 of 31 841 words are equal; the differences are
  0x1f2c (4 words), 0x4808-0x495c (inside the block-sound step 0x4738), 0xe648-0xe750, 0x144f4-0x14848 and
  0x1554c-0x15738. Code offsets map through the alignment (e.g. GoW1 0x4748 -> 0x4738, 0x1a878 -> 0x1a8d0), data /
  bss offsets through the lui/lo pairs of aligned instructions (+0x20 / +0x24, e.g. 0x1f184 -> 0x1f1a8). Every
  module-offset constant in the two 989snd files (code and comments) was rewritten this way; struct offsets are
  unchanged. Scripts: `tools/iop/g1map/` (irximg.py, strict.py, remap.py; see its README line in remap.py).
- SMPD differs much more (GoW II SMPD.IRX vs GoW1's loaded SMPD_IOP: 5030 of 8128 words equal; other object layout:
  handle at +0, vtable at +4; 0x5c0-byte status block with 0x38-byte stream entries). GoW1's SMPD code was redone for
  GoW II where needed (below); the plugin table (.data 0x8bcc, 0x23 functions) maps GoW1's fn 00-1c one to one
  except fn 02 (0x3534, new) and fn 14.
- Stubs in the compiled 989NOMID code: tools/iop/native_overrides.txt, group `hash 989nomid_irx 5b8eac5fc23fa203`.

**Native now (GoW II offsets)** - `GOW_NATIVE_SND989=0` / `GOW_NATIVE_SMPD=0` run the IRX (the oracles); with
`GOW_SND989_SHADOW=1` / `GOW_SMPD_SHADOW=1` every call is predicted natively at the entry and checked at the return
(v0, reply word, stores, LIBSD calls, IOP cycles):
- 989snd commands 0x41 (0x118c), 0x42 (0x11b4), 0x4a (0x1370), 0x4b (0x1398), 0x4c (0x13c0, plugin call to a native
  SMPD function), 0x68 (0x1410, plugin call with arguments: SMPD fn 0b), and new for GoW II **0x5b** (0x113c ->
  0xb50c: sceSdGetAddr(NAX) of voice [0x1e630] minus [0x1e618], ~360 calls per second in gameplay).
- 989snd's tick pieces: ramp records 0xf684, block-sound step 0x4738 (grains 0/1/2/3/20/21/22/25/27/38 ...; grain 5
  and a few others decline), key-on / key-off flush 0x1a8d0 / 0x1a9e8, LFOs 0x2928, effect changes 0xe2c8 (idle),
  ducking 0x1c93c; the setters #117 / #41 / #32 / #122 and the voice allocator behind them; new (gow2-iopn4): the
  step of a streamed (type-4) sound's channel **0x1324c** (below) and #38 for type-4 sounds (0x19558 + 0x19724).
- SMPD fn 1a (0x3518, echo), fn 0b (0x33ec: sound handles through 989snd #25 + the setters; since gow2-iopn4 **every
  object method**: base class 0x4fbc, 0x2694, 0x771c and the stream class 0x117c, below), fn 02 (0x3534: the
  0x5c0-byte status block 0x2a10 + SIF DMA, when 0x5200's queue is empty and its semaphore free).
- A declined call no longer interprets the stub instruction: the dispatcher sets `IopCpuState::overrideBypass`, and
  the compiled code at an override stub (tools/iop/iopn_gen.py) then runs the function's own code.
- `PS2X_IOP_NATIVE_STATS=1` now also prints per 5 s window `| compiled <module>=<instructions>` (compiled IRX code)
  and `| handwritten <module>=<IOP cycles>` (cycles served by C++ overrides, kernel imports listed by library:ordinal).

**Verification (PC, ext gow2-iop b0bc546, `port/iopnat/sndgp.sh` 190 s: Skip Cutscenes, New Game, gameplay with
fights; runs `port/iopnat/s3_* .. s7_*`, not in git)**:
- Shadow run (`GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1`, s6): **0 mismatches** in
  every native path: 0x41 7201, 0x42 14402, 0x4a / 0x4b 7201, 0x4c 21454 (982 declined: SMPD loaders), 0x68 39584
  (15353 declined: SMPD object methods), ramp 718, block-sound step 315466 (53 declined: grain 5 L100005, L100024),
  key-on / key-off 46594, LFOs 46594, effects 46592, ducking 76399; SMPD fn 02 6663, fn 1a 13337, fn 0b 36000 checked
  (soundSet path 35101 with exact cycles; declined methods: stream class 0x117c 11299, 0x771c 1681, 0x2694 29).
  "interrupted" counts (ducking ~65k: another thread ran inside the checked IRX call) are not mismatches.
- Native run: `interpreted=0` in every window (declines run compiled code), no crash, PCM RMS per 10 s vs the
  oracle run within +-3 % (one fight window -5.9 %: gameplay differs run to run, as between two oracle runs).
- IOP profile (`PS2X_IOP_NATIVE_STATS`, s7, 5 s windows): hand-written 989snd cycles 2.3-11.8 M vs compiled 989NOMID
  3.5-15 M instructions per window (scene-dependent: ~15 % in fights, ~75 % in quieter scenes); SMPD compiled
  0.2-0.6 M. Hottest compiled entries: 989NOMID 0x10aa8 (the tick loop around the native pieces), 0x1331c
  (streaming), 0xf5fc (sound list step), 0x10758 / 0x105e0 / 0x106e8 / 0x1086c / 0x10810 (locks / list helpers),
  0x19ba0 / 0x191d0 (voices), SMPD 0x24ac (stream class), 0x182c (RPC server), 0xcdb4 (#25).
- Sound-trace comparison (tools/iop/sndtrace_cmp.py, first 400 000 lines of each trace, ~25 min per pair): native
  (s6_nat) vs oracle (s6_shadow): RPC segments with equal LIBSD calls **98.85 %**, differing LIBSD calls 2.46 %; two
  oracle runs (s5_shadow vs s6_shadow), the run-to-run noise: **98.12 %**, 2.20 %. Native is within the noise. The
  one systematic difference: LIBSD #13 (Note2Pitch) 10 838 in the oracle, 83 native (the native code computes the
  pitch itself, no LIBSD call to trace). Reports `port/iopnat/s6_cmp400k.txt`, `s56_oracle_cmp400k.txt` (not in git).
- Console (gow2-iopn3, update_snd1 = gow2-iop b0bc546, md5 0efae810..., handheld, max clocks, test card copy;
  `port/iopnat/console_snd2.sh` = gow2-nat2's def3 script with its own lock name): title, intro movie with sound
  (GOW_MOVIE_NOW: 3750 pictures / 125.9 s), New Game, debug save **Save Complete**, fight **35.9 fps avg** (29.4-40.6,
  26 windows; update_nat2 33.1), Load from a fresh boot into gameplay; `interpreted=0` in every window, no crash. The
  audio gaps were still there (boot 22 157 frames, New Game load 14 078, movie -> game 17 983): fixed by the audio
  clock below. Console restored to update_nat2 (read back by md5).
- Switch build of gow2-iop: `BRANCH=gow2-iop SRC=/root/src-gow2-iop BUILD_DIR=/root/gow2-iop-build
  INPUTS=/root/g2sw/inputs-snd JOBS=2` (inputs-snd = /root/g2sw/inputs with this branch's regenerated iopn_*.cpp;
  /root/g2sw/inputs/iopn now holds the same files, the old ones in `inputs/iopn.pre-gow2-iop-merge`, since
  gow2-switch carries the merge). JOBS=2: two parallel builds at the default 10 jobs were killed for low memory.

**SMPD fn 0b methods and the stream channel step (agent gow2-iopn4, ext gow2-iop 3c25439 / 758c781)**, redone from the
GoW II listings (`tools/iop/irxlist.py disc/SMPD.IRX` / `disc/989NOMID.IRX`), GoW1's code as the template:
- Stream class 0x117c -> 0x21b4 (`Engine::streamParams`): GoW II layout +0x154 n, +0x158 counter, sums +0x15c..+0x170,
  parameter block +0x12c handle .. +0x140 flags; 0x1534 (`streamApply`) applies it: stereo (+0x78 & 0xf == 3) #122 per
  channel, else #41 (mode 4) + #32, then #117, **#36 and #38** (GoW1 declined these). #38 on a stream is a type-4
  sound: 0x19558 (`type4Pitch`: +0x14 = value, each keyed channel's voice and the first channel's pair voice get
  PITCH = 0x19724(value, channel +8), octave steps * 69432 / 2^16 up or * 0x1e3453a7 / 2^45 down, linear in between).
- 0x771c (an SMPD object wrapping a 989snd sound at +8; volume scale +0x10; #117, #36, #41 + #32, no #38) and 0x2694
  (table 0xa104[(handle & 0xff)] +0x1c = s16 args+8). Path names in the shadow line: m4fbc, m2694, m771c(Set), stream.
- 989snd 0x1324c (`Engine::t4Step`, new override stub `989nomid_irx 1324c` in tools/iop/native_overrides.txt: the iopn
  files must be regenerated, `python -I tools/iop/iopn_gen.py port/iop_mods <ext>/ps2xIOP/src/native`): one channel
  of a streamed sound per tick. NAX read until two reads agree (under CpuSuspendIntr), which half of the double
  buffer plays (+0x18 / +0x44, +0xc size), LSAX of both voices once (+0 & 0x200), a half change queues the played
  half's refill record on 0x1efc4 / 0x1efc8 (0x1826c) unless within 10 ticks of the last, ENVX end test (+0 & 0x40),
  bytes played (0x13784, +0xb4 / +0xbc). Error paths (callback 0x2018 with 0x34..0x37 / 0x48, the 0x79-tick printf)
  decline. It was the hottest compiled entry (0x1331c, ~0.6 M instructions per 5 s in gameplay).
- Shadow replay: the IRX code reads NAX later than the prediction at the entry (the mixer syncs to IOP time at every
  getter), so ~1 % of the calls see another position. The shadow then predicts the call again from the entry's bytes
  (channel, pair voice word, refill tail, tick) with the IRX code's own sceSdGetAddr / GetParam results
  (`iopLibsdGetterLog`, recorded while the shadow runs): only a difference then is a mismatch; the count of such calls
  is printed as `stream nax-replayed`.
- Verification (PC, sndgp 190 s, runs `port/iopnat/t*_*`): shadow t6: **0 mismatches in every path**; fn0b 48000
  calls (stream 10 867, m771cSet 1332, m2694 29, soundSet 34 807, exact cycles; 89 declined, all because 989snd's
  lock was held by another thread), stream channel 176 062 calls (1686 replayed), every earlier piece 0. Native t6: `interpreted=0`,
  `missing_audible` 0 in every window, PCM RMS per 10 s vs the shadow run within +-3 % outside the fights (+6.7 /
  -7.2 % in two fight windows: gameplay differs run to run). Compiled 989NOMID instructions per 5 s window **3.06 M ->
  1.79 M** (avg of 37 windows, s7_prof vs t6_nat), hand-written 7.95 M -> 11.45 M cycles; compiled SMPD 0.27 -> 0.22 M.
  Trace compare native vs oracle (tools/iop/sndtrace_cmp.py, `port/iopnat/t6_cmp*.txt`): the native step's NAX /
  ENVX reads are not traced (getters are read directly, like Note2Pitch), so the raw traces differ in #10 (64 750 vs
  159 252 lines in 400k) and drift apart; with the getter lines (#6 / #8 / #10 / #13) removed from both traces:
  RPC segments with equal LIBSD calls **99.58 %**, differing calls 3.74 % (t6_cmp_noget.txt, first 250k lines); two
  oracle runs filtered the same way (s5_shadow vs s6_shadow, s56_cmp_noget.txt): 98.58 %, 7.27 %. Within the noise.

**989snd's tick 0x108c4 as one native call (agent gow2-iopn5, ext gow2-iop 4289103)**: the tick thread (0x7810: SleepThread,
0x108c4, SignalSema [0x1e554]) now runs the whole tick in C++ (`Engine::tick`, new override stub `989nomid_irx 108c4`
in tools/iop/native_overrides.txt; the iopn files must be regenerated). Composed from the earlier pieces (block-sound
step, ramp records, stream channel step, key-on / key-off flush, LFOs, ducking) plus, new:
- the re-entry guard [0x1ef18], the try-lock 0x10824 (989snd's lock by PollSema; busy or voice lock [0x1f02c] held:
  only the pending sub-tick count [0x1f024] grows), the unlock 0x10744;
- the voice loop over the playing list [0x1f078]: ENVX per voice (not about to key on), released when keyed off
  (0x1aaf8: callback, 0x1b82c, key-off mask 0x1f1e8), ended after four ticks at 0 when playing (byte 0x25ab8[v],
  0x1ac8c: callback, pending key-on / key-off words);
- per pending sub-tick: counter 0x1ee88, the sound list 0xf5a4 (type 4 -> 0x12e84, type 5 -> 0x4738, records 0xf684,
  a sound that ends -> 0xf1d0), the flushes, effects 0xe2c8 (idle only), LFOs, ducking every 4th; the CD-watch counter
  [0x1e5a0];
- the type-4 (stream) tick 0x12e84: 0x1324c per channel, the refill request's SignalSema([0x1efe4]) (the stream
  loader thread: `IopNativeWrites::signal`, applied through the new `IopNativeServices::signalSemaphore`), the end of
  a stream (all voices end, noise voice +0x38, [0x1f008], the record freed), 0x11ce8's paths that start no queued stream;
- a block sound's end: 0xf1d0(sound, 1, 0, 0) (lock 0x4f, 0x4804 with the release grain 0x4974 and the grains after it,
  0x1adac(mask, 1) with the voices' callbacks under the voice lock, 0xe87c), and 0x6c94's end of a sound when its last
  voice ends (0x2364 LFO records out of [0x1e45c], 0xe87c out of the sound list [0x1ee54] / [0x1ee58]).
- a child sound's end (ext fccb164): 0x6c94 with a parent (+0x28): 0xe87c takes it out of the parent's child list
  (+0x2c / +0x30) and moves its own children to the parent; the parent ends too when it has no child, voice or grain
  left (shadow u7: tick 46 313 calls 0 mismatches, 65 declined).
Declines (the IRX tick then runs compiled, its pieces still native one by one): a looping / queued / replacement
stream, sounds with children in 0xf1d0 (recursive stop), paused sounds in 0xf1d0 (0x1af5c), ramp records left at a free
(0xf728), a pending effect change, grains 5 / 24 (`L1000tt`), callbacks other than 0x6c94, the printf paths.
The tick's stack frames stay in the Engine's overlay (`localLo / localHi`): stores below the entry's sp are not
replayed into IOP RAM.

Shadow check of the tick: at the entry the whole IOP RAM is copied (2 MB, shadow only); when the IRX tick's result
differs from the prediction (it reads ENVX / NAX later, the mixer moved), the tick is predicted again from that copy
with the IRX code's own getter results (as 0x1324c's replay). Calls the replay cannot check are counted apart as
`tick unverifiable`: another thread ran inside the checked call (its LIBSD / getter calls are recorded), or the replay
reached a path not transcribed (the IRX saw another envelope; the native tick takes its own consistent path).

Verification (PC, `port/iopnat/sndgp.sh` 190 s, ext gow2-iop 4289103 = bin18, runs `port/iopnat/u5_shadow`,
`n5_nat`, not in git; compare script `port/iopnat/cmp5.sh`):
- Shadow (u5): tick **45 998 calls, 0 mismatches**, 0 unverifiable, 94 declined (99.8 % served; 15 054 equal only in
  the getter replay); every earlier piece 0 mismatches. Declines by line: lock held by another thread 54, child sound
  28, grain 24 80 / grain 5 24 (shared with the stand-alone block step), ramp records at a free 5, ...
- Native (n5): `interpreted=0` and `missing_audible=0` in all 37 windows; compiled 989NOMID instructions per 5 s
  window **1.79 M -> 0.44 M** (t6_nat -> n5_nat), hand-written 11.45 M -> 12.58 M cycles. PCM RMS per 10 s vs the
  oracle run u5: -1.0 .. +5.9 % (two oracle runs, u5 vs u3: -0.9 .. +4.6 %; u5 vs the previous native t6: -1.6 ..
  +5.3 %): within the run-to-run spread. Trace compare without the getter lines (#6 / #8 / #10 / #13, read directly by
  the native code; first 150 000 lines each, `port/iopnat/u5n5_cmp_noget.txt`): RPC segments with equal LIBSD calls
  **99.61 %**, differing calls 4.81 % (gow2-iopn4's native vs oracle 99.58 % / 3.74 %, two oracle runs 98.58 % /
  7.27 %): within the noise.
- cmd 0x5a (ext e9f21fb, shadow u6 with bin19): 904 calls, 0 mismatches; tick 46 113 calls 0 mismatches, 3
  unverifiable (76k-92k cycles vs 5-7k: another thread ran inside).
- Console (update_iopn5 = ext gow2-def10 753ac8d = gow2-switch 49ac341 + gow2-iop e9f21fb, main md5
  6ada03ed0d53822e38ac809979b5a82a; handheld, max clocks, test card copy; `port/iopnat/console_snd4.sh`, logs
  `port/iopnat/con_iopn5/`): intro movie 3758 pictures served and ended, with sound; New Game, debug save **Save
  Complete** (states 17 -> 19 -> 20 -> 11), fight **38.1 fps avg** (31.0-42.2, 34 windows; update_gstex4 35.9,
  update_pktt3 38.0), Load from a fresh boot into gameplay (3 -> 5 -> 6 -> 9 -> 11); `interpreted=0` and
  `missing_audible=0` in every window of the three runs; compiled 989NOMID instructions 0.24 M per 5 s (movie run).
  Console restored to update_gstex4 (read back), test files deleted, `lang/` kept. Merged into **gow2-switch 02ca8f2**;
  Switch inputs `/root/g2sw/inputs/iopn` updated (old ones in `inputs/iopn.pre-gow2-iopn5`).

**The tick's last fallbacks (agent gow2-iopn6, ext gow2-iop 537b3be, da8f4a1, 8827158)**: of the declines listed
above only 0x391c's effect depth ramps (none seen) and another thread holding 989snd's lock remain. New native pieces (all in `Engine`, iop_native_snd989_set.cpp):
- grain 24 (0x5178: `jr ra; li v0, -1`, the sound runs no further grain this tick) and grain 9 (the same handler as 1);
- grain 5 (0x5d9c, `grainChild`): a child sound. Its record (word 0 & 0xffffff in the bank's +0x34 table) gives the
  volume / pan argument words (>= 0 the value; -1..-4 a sound register +0x4c, -5 random, below a global register
  0x1e47c[-v - 6]; magnitudes clamped to 127, a register pan scaled * 360 / 127) and the index in the bank (< 0: the
  16-byte name looked up by 0xd8d8 in every loaded bank [0x1e5fc], then in the own one; hash 0xda84 = |sum of the s8
  bytes 0, 4, 8, 12| % 32). 0x3f94 (`soundStart`, also behind 989snd's play exports) starts it with the parent's
  volume (+0x3a * +0xc / 127), +0x3e, +0x46, +0x42 and registers (parameter block flags 0x8000007c): the template
  (+6 |= 0x4000; +6 & 2 stops the template's other sounds first, 0xf3f0 / 0xed40), lock 0x1a, a block-sound record
  (0xe764: the instance limit 0xe614 may stop a quieter / older victim with 0xf1d0(victim, 1, 0, 1); 0xe538 from the
  pool 0x1fc38), its fields and LFO records, its first grains at once (0x6378 while +0x48 == 0), the sound list
  (0xe7d8); a sound that does nothing is stopped again. The parent gets it as its last child (0xeb40).
- 0xf1d0 in general (`soundStop(sound, children, now, flag)`): children stopped first (recursion), an already stopping
  sound, types 2 / 4 / 5, `now` or a paused sound: 0x1af5c (`voicesOff`: callbacks, VOLL / VOLR 0, out of the key-on
  word), a type-4 sound: 0x12918 (`type4Stop`: volume 0 through 0x18ec4, +0x16 |= 4);
- a type-4 sound waiting to stop (+0x16 & 4): nothing while the loader refills one of its halves (0x129e8 [0x1efd4] /
  [0x1efd8], 0x1298c [0x1efcc]), else 0x12a78 (`t4StopNow`: guard [0x1f010], the queued streams' +0 = 0 (0x18634), the
  noise voice and every channel's voice off (VOLL / VOLR / PITCH 0, 0x1ac8c with interrupts suspended, 0x1b770), both
  halves out of the loader's lists (0x1847c [0x1efc4], 0x183d0 [0x1efbc]), [0x1f008] - 1 per channel, the replacement
  stream's channels the same, the sound freed, the loader's semaphore [0x1efe0] signalled);
- a sound freed with ramp records (+8): 0xf728 frees the list from its end.
The effect change (ext gow2-iop 8827158, `effectsTick`): per core the state [0x1ee20 + 4 * core]: -1 = a new effect
work area is to be set: a free sound-DMA channel (0xae34: [0x1e5a4 + 4 * ch] <= 0 -> 1 and
sceSdSetTransIntrHandler(ch, 0, 0); none free: retry next tick), sceSdSetEffectWorkArea(core, ch, [0x1edf0 + 4 *
core]), state = ch + 1; ch + 1 = once sceSdVoiceTransStatus(ch, 0) reports the transfer done (the native LIBSD's
transfers end at once: 1), EVOL L / R ([0x1ee08 + 2 * core] / [0x1ee0c + 2 * core]) and sceSdSetCoreAttr(2 + core, 1)
under CpuSuspendIntr, the channel freed (0xaefc: [0x1e5a4 + 4 * ch] = -2, a queued refill wakes the stream loader
[0x1efe4]), state 0. `IopNativeWrites::Sd` got a third argument `a2` for the three-argument LIBSD calls (26, 31:
recorded from $a2 and compared only for these). Only 0x391c's effect depth ramps still decline (none seen in sndgp).
Shadow v7 (bin28 = ext 8827158, sndgp 195 s): tick **47 064 calls, 0 mismatches, 0 declined** (the tick served
whole in every call), fxArea / fxDone 2 / 2 reached, cmd 0x0a 15 calls 0 mismatches; every earlier piece 0.
`PS2X_IOP_NATIVE_STATS` / the shadow line now end with `reached <path>:<n>` (grain5, soundStart, t4wait, t4stop,
voicesOff, t4halt, stopChildren, rampFree, fxArea, fxDone: native paths entered, predictions and replays counted).
Verification (PC shadow, sndgp 195 s, runs `port/iopnat/v1_shadow` .. `v5_shadow`): **0 mismatches** in every path;
tick declines per run 65 (u7) -> 38 (v2) -> 14 (v3) -> 8 (v4) -> **2** (v5: the effect change); reached in v4 / v5:
grain5 24 / 13, soundStart 24 / 13, t4wait and t4stop 18 / 18, rampFree 7 (v5). voicesOff, t4halt and stopChildren
were not reached in these runs (served when they occur, checked by the shadow then).

**The batch 0x4d as one native call (agent gow2-iopn6, ext gow2-iop, see the commit after da8f4a1)**: 989snd's batch 0x177c (`snd989Batch` in
iop_native_snd989.cpp, override stub `989nomid_irx 177c snd_cmd4d_batch` in tools/iop/native_overrides.txt: the iopn
files must be regenerated) walks the buffer ([count], then per command s16 cmd, s16 size rounded up to 4, payload) and
serves each command with the same native handler the IRX loop would reach through the table 0x1dea8 (0x41, 0x42,
0x4a, 0x4b, 0x4c, 0x68, 0x5a, 0x5b), applying each one's stores / LIBSD calls / SMPD function / reply word before the
next one is computed (the later status reads see the earlier ones' effects, as in the IRX loop), and advances the
reply pointer [0x1dea0] by 4 per command (- 4 at the end, as 0x1844 does). Cycles: 16 + 3 + per command 21 (+ 9 with a
size not a multiple of 4) + the handler's own, 13 at the end.
A command no native handler serves (a 0x4c loader, a 0x68 method not transcribed, a lock held by another thread)
no longer forces the whole batch to the IRX code: the batch hands over at that command. Its frame is built as 0x177c's
prologue would have left it (the caller's s0-s6 and ra at sp - 0x30 + 0x10 .. 0x2c), s1 = the command's header,
s2 = its index, s3 = the buffer, s4 = s5 = the relocated hi half of 0x1dea0, s6 = the table, pc = 0x17c8 (the loop
head; the compiled code is entered by pc at any instruction): the IRX loop runs the rest, nothing runs twice. The
commands served before the hand-over are charged through the new `IopNativeCall::declinedCycles` (the dispatcher adds
them for a declined call). `GOW_SND989_BATCH=0` runs the IRX loop (the A/B).
Verification (PC native, sndgp 195 s, bin26: `port/iopnat/w1_nat` batch on, `w1_nob` `GOW_SND989_BATCH=0`): 8000
batches: **77 % whole, 12 % handed over** at a later command, 11 % to the IRX at their first command (the 0x4c / 0x68
loaders at scene loads); `interpreted=0` and `missing_audible=0` in all 38 windows of both runs; compiled 989NOMID
instructions per 5 s window 0.448 M -> **0.382 M**; PCM RMS per 10 s vs the oracle run u5 -2.9 .. +5.3 % (the
run-to-run spread, as n5 vs u5: -1.0 .. +5.9 %); trace compare without the getter lines vs u5 (first 150 000
lines, `port/iopnat/u5w1_cmp_noget.txt`): RPC segments with equal LIBSD calls **99.59 %**, differing calls 3.74 % (n5
vs u5 99.61 % / 4.81 %, two oracle runs 98.58 % / 7.27 %).
cmd 0x0a (wrapper 0x518 -> #17 0x1bb8c(i) = the word [0x1f098 + 4 * i], the group level curve; 15 calls at boot, i =
0..14) is the first command served through `iopSnd989Command` (the Engine: shadow-checked like the others, stats
column `0a`; also served inside a batch). The same function holds cmd 0x33 (wrapper 0xd7c -> #60 0x139e8, a
stream's position; GoW II never sends it: no stub, unverified). The command table index is the command number
(0x1dea8 + 4 * cmd; `tools/iop/snd989_rpcmap.py` read GoW1's table 0x1de88 before gow2-iopn6, its GoW II
command column was the index + 8).
cmd 0x09 (wrapper 0x4ec -> #16 0x1ba6c(group, level), no reply word; 1398 calls per 195 s, all inside batches): the
group level [0x1f098 + 4 * group] = level clamped to 0..0x400; group 16 (master) sets MVOLL / MVOLR (0x981 / 0xa81)
= level * 0x3fff / 1024 under CpuSuspendIntr, other groups recompute the playing voices' volumes (0x1c740, already
native) and the stream voice's (0xbe2c: only the case without a playing stream of that group is transcribed);
group 15 (error 0x53) and a level callback ([0x1de78] + 4) decline. SMPD fn 0a (0x2ea0, reached through cmd 0x68;
1325 calls per 195 s): starts a sound of a loaded bank (descriptor 0x9ce4 + 0x24 * slot, id check +0x20) through
989snd #114 (0xcb58: `iopSnd989Play`, bank and index given directly, flags 0x7f) = `soundStart` (0x3f94), the flags
[0x8bb8] / [0x8bbc] / [0x8bc0] as the IRX code leaves them; a start that needs SMPD's own 989snd callback (0x2d6c,
[0x8bc0] >= 0) or another bank kind (0xcd08) declines.
SMPD fn 13 (0x27fc(slot | id << 4, index), reached through cmd 0x4c; 410 calls per 195 s): a sound's descriptor
word without side effects (bits 28-31 the kind by 0x276c, bit 27 989snd #26 0xce00, 16-26 index, 4-15 id, 0-3 slot);
`iopNativeSmpdResult` now gets the plugin call's second argument (0x4c's w3).
The sounds SMPD fn 0a starts run grains the tick had not met: grain 39 (0x5940, a sequential branch: run m = byte 2
of byte 0 runs of byte 1 grains, byte 2 + 1 wrapping) and grain 8 (0x5ba8, `grainReplace`: the sound becomes another
sound of a bank: its voices stop at once (0x1af5c(mask, 0)), the new template's instance limit (0xe614, a victim
other than this sound stops), the record takes the template, volume / pan, the bank, grain index -1; -1 ends it)
are native too; grain 7 (0x5b50: a plugin call 0x18c from a grain, i.e. SMPD's own code) still declines.
Verification (PC, sndgp 195 s; ext d04668a + 6095c38 = bin30): shadow v9 **0 mismatches in every path** (0x68
57 274 calls incl. SMPD fn 0a: soundStart reached 1419 times, grain8 222, voicesOff 222; 0x09 1398; 0x4c 22 787;
tick 47 208, 0 declined); native w5: batches **90.5 % whole** (7240 of 8000), 2.9 % handed over, 6.6 % IRX;
`interpreted=0` and `missing_audible=0` in all 38 windows; compiled 989NOMID instructions per 5 s window 0.371 M (w3)
-> **0.203 M**. Left declining in the shadow run: grain 7 (126), grain 4 (18), another thread holding the lock.
Console (update_iopn6 = gow2-def11 1ed6407: everything up to ext 8827158; handheld, max clocks, test card copy,
`port/iopnat/console_snd6.sh`, logs `port/iopnat/con_iopn6/`, summary `port/iopnat/con_sum.py`): intro movie 3758
pictures served and ended, with sound; New Game, debug save **Save Complete** (states 17 -> 19 -> 20 -> 11), fight
**38.9 fps** avg (30.4-56.4, 34 windows; update_iopn5 by the same measure 39.0), Load into gameplay (3 -> 5 -> 6 -> 9
-> 11); `interpreted=0` and `missing_audible=0` in every window of the three runs; batches in the fight run 80 % whole;
compiled 989NOMID 0.198 / 0.390 / 0.268 M per 5 s (update_iopn5: 0.240 / 0.520 / 0.350). The console was restored to
update_iopn5 (read back 6ada03ed...).
Console (update_iopn6c = gow2-switch 765992f: gow2-clip's 7ebed7f + gow2-iop 6095c38, main md5
7194066c3fcef2523680b99096e5c981; same check, logs `port/iopnat/con_iopn6c/`): movie 3758 pictures served and ended,
Save Complete (17 -> 19 -> 20 -> 11), fight **39.0 fps** avg (33.0-58.0; update_iopn5 39.0), Load into gameplay;
`interpreted=0` and `missing_audible=0` in every window; batches in the fight run **93 % whole** (9283 of 10 000);
compiled 989NOMID per 5 s 0.152 / 0.178 / 0.129 M (movie / fight / load runs; update_iopn5 0.240 / 0.520 / 0.350).
`989 ERROR 55` once in the save run, as with update_iopn5 (84020003 there, 84000003 here).

**Grain 4, SMPD fn 0c / 1c / 1d / 1f, cmds 0x0b / 0x64 / 0x4e (agent gow2-iopn7, ext gow2-iop 25108ac)**:
- grain 4 (0x4ef4, `grainLfo`): one of the sound's four LFO records (+0x5c + 0x30 * byte 0 of the grain's record =
  word 0 & 0xffffff in the bank's +0x34 table): kind (byte 1) 0 = off (0x23a4 `lfoUnlink`, +0 = 0); else +0 wave
  (byte 3), +2 kind, +3 target (byte 2), +4 flags (byte 8), +6 / +8 depth (+6), +0x10 / +0x14 rate (+0xc), +0x18 (wave
  2: +4), +0x1c / +0x24 0, phase +0xc = (flags & 2 ? rand & 0x7ff : +0xa) << 16, then 0x22cc (`lfoStart`: wave 5 = two
  random numbers for +0x18 / +0x1c, the scale 0x29c4, lock 0x100, 0x242c `lfoLink` into the running list [0x1e45c]
  (count [0x1e460], at most 10, appended at the end), its first step 0x24c8 with the result unused).
- grain 7 (0x5b50, `grainPlugin`): 0x18c(record +0 plugin id, +4 fn, the sound's handle, record + 8, sound, 0, 0);
  served when the SMPD function is one the Engine knows (`smpdFn`). In sndgp it calls **SMPD fn 00 (0x2b58: a stream
  / sound started by name, the record's +8.. a name such as "SOLDATK1")** and once fn 20 (0x2d6c, SMPD's 989snd
  callback): both not transcribed, so grain 7 still declines (L100007, 116 per 195 s; the calls are logged under
  `PS2X_IOP_NATIVE_STATS=1` as `[snd989] grain 7: plugin ... fn ...`).
- SMPD functions inside the Engine (`smpdFn`, `iopSnd989SmpdFn`: cmd 0x4c reaches them when iop_native_smpd.cpp's
  own list does not serve the function): fn 0c (0x32b0(handle, kill): -1 nothing; an SMPD object (0x4da8
  `smpdObject`) runs its stop method (vtable +0x18 / +0x1c): base class 0x4fcc (nothing), 0x7840 (the wrapped 989snd
  sound stopped through #29, +8 = 0, +0 = 0), the stream class 0x121c only while other users remain (+0x154 - 1 > 0;
  the last one ends the stream through 0x1f84 / 0x1764 / 0x16ec: declines); other handles: #32 (volume 0, when kill)
  and #29 (0xcd64 `stopHandle`: lock 0x500, 0xec28, 0xf1d0(sound, 1, 0, 0))), fn 1f (0x3f9c: [0x8ca4] / [0x8ca8]),
  fn 1c (0x72a8: swaps [0x8d14]), fn 1d (0x3520: swaps [0xa1d8]).
- cmd 0x0b (0x544 -> #18 0x1bba8: the pan mode [0x1f198]), cmd 0x64 (0x5bc -> 0xdb88: [0x1ee28] = on, core 1 param
  0x801 bits 0-1 set / cleared under CpuSuspendIntr), cmd 0x4e (0x5e0 -> 0x19a88(i, lo, hi): [0x1f038 + 4 i] =
  max(lo, 0), +2 = min(hi, 0x2f)): `iopSnd989Command`, no reply word, served in batches; new override stubs 989nomid
  0544 / 05bc / 05e0 (the iopn files must be regenerated).
- SMPD class vtables (GoW II .data): 0x8328 stream (0x117c params, 0x119c, 0x121c stop), 0x8350 table class (0x2694,
  0x26e4, 0x26ec stop), 0x8710 base (0x4fbc, 0x4fc4, 0x4fcc), 0x8ae8 wrapped sound (0x771c, 0x7804, 0x7840 stop);
  method slots at +0xc / +0x14 / +0x1c with their this-deltas at +8 / +0x10 / +0x18.
Verification (PC, sndgp 195 s, bin31 = ext 25108ac, runs `port/iopnat/x1_shadow` / `x1_nat`, script
`port/iopn7/pair.sh`): shadow **0 mismatches in every path** (tick 46 817 calls, 0 declined; 4c 22 250, 68 55 314,
0b 1, 64 1, 4e 6, 09 1398, 5a 888; reached grain4 36, smpdStop 50, grain5 32, grain8 231, soundStart 1300); native:
`interpreted=0` and `missing_audible=0` in all 38 windows, batches **92.5 % whole** (7397 of 8000; w5 90.5 %), 1.2 %
handed over (w5 2.9 %), compiled 989NOMID per 5 s window 0.203 M (w5) -> **0.191 M**. PCM RMS per 10 s vs the shadow run
-3.2 .. +3.2 %; trace compare without the getter lines (first 150 000 lines, `port/iopnat/x1_cmp_noget.txt`): RPC
segments with equal LIBSD calls **99.62 %**, differing calls 4.06 % (w5 vs u5 99.59 % / 3.74 %, two oracle runs 98.58 % /
7.27 %): within the noise.

**SMPD fn 06 / fn 07: native code with waits (agent gow2-iopn8, ext gow2-iop, iop_native_smpd.cpp)**:
- SMPD's stream core, as read for this step (GoW II SMPD.IRX offsets): six stream objects (0x4d3c(i) = [0x8cdc] +
  [0x8ce0] * i), each with +0x74 channel objects of 0x188 bytes from the stream object on (a ring buffer per stream:
  +8 base, +0xc size, +0x10 / +0x18 the reader's write position, +0x1c free bytes, +0x20 / +0x28 the EE side's read
  position, +0x2c bytes buffered, +0x80 / +0x100 / +0x108 / +0x10c the file's size / position / totals, +0x104 the
  state (8 = being read, 0xb = idle, 0xc = read done), +0x110 the name, +0x128 the ioman fd, +0x12c the 989snd sound,
  +0x180 / +0x184 the EE destination / bytes still to send). Threads (module start 0x6e04 ..): **0x5900** the reader
  (loop on object 0xa874: 0x5830 picks a stream, reads a chunk of at most 0x8000 into the ring with 0x19cc (CD,
  +0x78 >= 0) / 0x1a5c (ioman, +0x78 < 0) under the semaphore [0xa884], then +0x104 = 0xc and the totals; a data stream
  ((+0x78 & 0xf) == 0) signals [0xa87c] for the transfer thread, an audio stream calls its callback +0x150 once +0x2c
  reaches +0x14c; waits [0xa878] when nothing is to read), **0x5cb8** the transfer thread (waits [0xa87c]; 0x5c04 picks the stream with a request
  (+0x184 != 0, +0x2c > 0, [0x8d10] first), sends min(+0x184, +0x2c, to the ring's end) rounded up to 16 bytes with
  0x2948 (SIF DMA, DelayThread(20) while busy), updates the positions, 0x2a10(1) the status block, signals [0xa880]
  when the waited stream's request is done, then [0xa878]), the CD thread 0xda4, the RPC server 0x4718 (sifcmd);
  the recursive SMPD lock 0x5314 / 0x53d8 (owner [0x8da0] = GetThreadId, depth [0x8d18], holder names [0x8d1c..],
  semaphore [0xa1b4]); [0xa1b0] around ioman calls; 0x4fd4 the deferred queue (0xa674, count [0x8d00], semaphore
  [0xa1b8]; fn 02 runs it).
- **fn 06** (0x7148(stream, eeDst, size, wait), 459 calls per 195 s of sndgp: the EE reads data of a stream): 0x1d24
  stores +0x180 = eeDst, +0x184 = size (fewer bytes buffered than asked: a printf, declines), a size > 0 signals
  [0xa87c]; with `wait`, [0x8d10] = stream and WaitSema [0xa880]; then 0x2a10(1) and the size. **fn 07** (0x71dc(stream),
  16 calls: a stream ends): [0x8b30] = 0, 0x1764: 989snd #29 on +0x12c (`iopSnd989StopHandle`, the Engine's
  stopHandle computed first; a decline there declines the call before any side effect), the SMPD lock, the ioman
  close of +0x128 for a file stream (under [0xa1b0]), the handle queued for 0x5048 (0x4fd4), 0x1710 / 0x1908 / 0x1824
  per channel (a channel being read is marked cut short ([0x8db0], +0x104 = 0xb) and waited for on [0xa884]: the reader
  ends its read first), the lock freed.
- Both run with their side effects in place (not as a prediction): they are called from 989snd's RPC server, i.e.
  outside an IOP thread, where a WaitSema runs the other threads until the semaphore is free (the kernel's
  `waitOutsideThread`, as for the IRX's import). New services: `waitSemaphoreOutsideThread` (false inside a thread: the
  native function declines there) and `callImport` (an HLE import such as ioman close; goes when the IOP HLE goes).
  Neither is predictable inside 989snd's batch: a batch hands over to the IRX loop at them, the IRX loop's jalr then
  reaches the native override.
- Shadow (`GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1`): fn 06's calling context is interpreted while it runs
  (`iopSmpdShadowStep` / `iopSmpdShadowInterpret`): checked at the SignalSema / WaitSema stubs (stores, semaphore ids,
  instructions so far), at 0x2a10's entry (the status block predicted from the state after the wait) and at the return
  (size, IOP and EE status block, instructions from 0x2a10). fn 07: cycles predicted by a dry run of the same code
  (`SmpdRun` with `dry`: no stores / waits, the lock state simulated), checked at the return (every channel field
  0x1824 resets, +0 = 0, the lock depth / owner, the queue entry, [0x8b30], #29's stores; more cycles = another thread
  ran during a wait).
Verification (PC, sndgp 195 s, `port/iopn7/pair.sh`; bin32 = fn 06 only, runs `port/iopnat/y1_*`; bin33 = + fn 07, `y2_*`;
bin34 = ext ea606b1 with fn 07's cycle fix, shadow run `y3_shadow`): shadow **0 mismatches** (fn 06 450 calls, 3 of them
waited on [0xa880], 0 declined, 0 interrupted; fn 07 16 calls, cycles equal to the prediction (321 / 485 with one / two
channels), 0 declined; the 989snd shadow totals 0 mismatches as before); native `interpreted=0` and
`missing_audible=0` in all 38 windows, fn 06 / fn 07 0 declined, 0 waits lost; compiled SMPD instructions per 5 s
window 0.214 M (x1_nat) -> 0.189 M; trace compare shadow vs native (y2, first 150 000 lines without the getter lines,
`port/iopn8/y2_cmp_noget.txt`): RPC segments with equal LIBSD calls **99.55 %**, differing calls 4.67 % (x1 99.62 % /
4.06 %, two oracle runs 98.58 % / 7.27 %): within the noise.
Console (update_iopn8 = gow2-switch fef0126: ext ea606b1 + gow2-nat8's 72c3be0, main md5
b1f2997204c28a73486c4d022442e6d4; handheld, max clocks, test card copy, `port/iopn8/console_snd8.sh`, logs
`port/iopn8/con_iopn8/`): movie 3758 pictures served and ended, Save Complete (17 -> 19 -> 20 -> 11), Load into gameplay
(3 -> 5 -> 6 -> 9 -> 11), `interpreted=0` / `missing_audible=0` in every window of the three runs; fn 06 / fn 07 0
declined, 0 waits lost; batches in the fight run 93.5 % whole; fight 33.8 fps avg (27.8-57.8; update_iopn7 36.4 / 39.4
in its sessions: the session-to-session spread is ~3 fps, recorded, not chased); no `989 ERROR 55` in the three runs
(seen once per save run before; not claimed fixed).

**SMPD's transfer thread as a native IOP thread (agent gow2-iopn9, ext gow2-iop 807b57c, iop_native_smpd.cpp)**: the
first native code that blocks inside an IOP thread (design "a" of "Remaining").
- How a native thread works: an override at the thread's entry (0x6d00, which calls 0x5cb8(0xa874); the kernel sets
  the pc there, so no stub in the compiled code is needed). The thread's code is cut at its semaphore imports into
  pieces (`XRun`): a piece runs from the point after one import (`XState`: Start, LockWaited, Loop, IdleUnlocked,
  IdleSignalled, IdleWoken, BusyUnlocked, BusyDone880, BusyDone878) to the next import (`XOp`: SignalSema / WaitSema,
  the semaphore, its return address), with its stores in place and the IRX code's instruction count as its cycles (+1
  per import stub). A SignalSema goes through the kernel (the woken thread becomes ready, no switch, as the import) and
  the next piece follows; a WaitSema goes through the kernel inside the thread (`waitSemaphoreInThread`: 1 acquired,
  0 the thread now waits with `cpu.yielded` set). When it blocks, the handler sets $ra to the entry and returns; the
  woken thread re-enters the entry, and the record kept per IOP thread id says where it continues (the kernel has
  already handed it the count). A $ra other than the entry means the kernel started the thread (state reset). The
  handler also returns once per pass at the loop top (0x5d34), so the emulator's time slices, timers and DMA
  interrupts run between passes. Registers kept across a wait (s0 object, s1 rounded size, s2 stream) live in the
  record; every field is read again from IOP RAM where the IRX code reads it.
- The thread (0x5cb8): lock 0x5314("0x8800"); per pass 0x5c04 picks the stream with a request (+0x74 != 0,
  (+0x78 & 0xf) == 0, +0x184 != 0, +0x2c > 0; the first one, replaced by [0x8d10]'s); none: unlock 0x53d8 (SignalSema
  [0xa1b4] at depth 0), SignalSema [0xa878], WaitSema [0xa87c], lock("0x8820"); else n = min(+0x184, +0x2c, +0xc -
  +0x28): +0x24 = n, +0x2c -= n, +0x28 = (+0x28 + n) % +0xc, n rounded up to 16, unlock, 0x2948(+0x180, +8 + +0x20, n,
  1) = one SIF DMA to the EE (sceSifSetDma, then sceSifDmaStat until done: the HLE completes it at once, 45
  instructions), lock("0x882c") (its WaitSema [0xa1b4] when another thread holds the lock), +0x180 += +0x24,
  +0x24 = 0, +0x10c += n, +0x184 -= +0x24, +0x1c += +0x24, +0x20 = +0x28, +0x184 <= 0 -> 0, 0x2a10(1) (the status
  block to the EE, 380 instructions as in fn 06), [0x8d10] == the stream and +0x184 == 0: [0x8d10] = -1 and
  SignalSema [0xa880] (fn 06's wait), SignalSema [0xa878]. A refused SIF DMA (a destination outside EE RAM: the IRX
  would retry it for ever with DelayThread) is logged and skipped. `GOW_NATIVE_SMPD_XFER=0` declines at the entry:
  the IRX thread runs.
- Shadow (`GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1`): the IRX thread runs (compiled); the same `XRun` runs dry (stores
  into an overlay, DMAs recorded) at the thread's entry and each time one of its semaphore imports returns, from the
  memory of that moment, and is checked at the next import stub: the import kind, semaphore id and return address,
  the cycles, every predicted store, no unpredicted store in SMPD's data (0x8000 .. 0xb000) or the six stream objects,
  the EE bytes of every DMA; a DelayThread stub is a mismatch. More cycles than predicted = another thread or an
  interrupt ran inside the piece ("interrupted": the unpredicted-store and DMA checks are skipped, the stores still
  checked).
Verification (PC, sndgp 195 s, `port/iopn7/pair.sh bin35 z1`, runs `port/iopnat/z1_*`): shadow **0 mismatches** in
6000+ pieces (3291 SignalSema / 2709 WaitSema at the last report, 251 interrupted); fn 06 / fn 07 shadows 0 mismatches;
the 989snd shadow lines as in y2 / y3 (20 known tick replays, interrupted). Native: the thread served natively from
its start (2000+ handler calls, 5939 pieces, 734 waits that blocked, 0 DMAs refused), `interpreted=0`,
`missing_audible=0`, no `989 ERROR`, no wait timed out. Compiled SMPD per 5 s window 0.189 M (y2_nat) -> 0.191 M
(z1_nat, within the noise): the transfer thread was a small share. The hot compiled SMPD entries per 5 s (z1_nat):
0x24ac 69.5 k (the stream thread 0x2428 .. 0x24ac), 0xdd0 26.6 k (the CD thread 0xda4), 0x536c 9.7 k / 0x532c 4.3 k
(the lock, from the other threads), 0x1330 5.0 k (0x130c: the reader's pick).
Trace compare (first 150 000 lines without the getter lines): shadow vs native (z1, `port/iopn8/z1_cmp_noget.txt`) RPC
segments with equal LIBSD calls 99.25 %, differing calls 8.82 %; native with `GOW_NATIVE_SMPD_XFER=0` vs native (z2,
`port/iopn9/z2_cmp_noget.txt`, both `interpreted=0` / `missing_audible=0`) 97.76 % / 4.94 % (two oracle runs: 98.58 % /
7.27 %): each pair is in the noise on one measure and slightly outside on the other, in opposite directions; with 0
shadow mismatches recorded as run-to-run noise (EE timing), not a native difference.
Console (update_iopn9 = gow2-switch 91d3241, main md5 17fff3e6b928377281896a7f4a79fabe; handheld, max clocks, test
card copy, `port/iopn9/console_snd9.sh`, logs `port/iopn9/con_iopn9/`): movie 3758 pictures served and ended, Save
Complete, Load into gameplay, `interpreted=0` / `missing_audible=0` in every window, the native thread served the whole
session (0 DMAs refused), fight 36.5 fps avg (27.8-59.0), no `989 ERROR 55`. Installed as the console default.
**SMPD's reader thread as a native IOP thread (agent gow2-iopn10, ext gow2-iop, iop_native_smpd.cpp)**: the thread
that fills the stream rings from the disc (entry 0x6cdc -> 0x5900(0xa874)), on the transfer thread's mechanism.
- Pieces (`RRun`, states `RState`) end at every import whose result or blocking matters (`ROp`): SignalSema / WaitSema
  ([0xa1b4] the lock, [0xa878] idle, [0xa884] the read, [0xa1b0] ioman, [0xa87c] the transfer thread), DelayThread
  (0x1a5c's 40 us polls while the status block's +0x5ac >= 2, 1 s after 16 CD errors), GetSystemTimeLow, ioman lseek /
  read, cdvdman sceCdSync / sceCdDiskReady / sceCdRead / sceCdGetError. Semaphores go through the kernel as in the
  transfer thread; DelayThread and the other imports through `callImport` (HLE imports until CDVD / the IOP HLE become
  native; `callImport` takes a fourth argument now, sceCdRead's mode block). A DelayThread blocks like a WaitSema: $ra
  = the entry, the thread re-enters there. Imports whose effect only reaches the thread's stack are not made (strncpy
  of the name, GetSystemTime in 0x19cc, 0x28d4's clock reads, the CD error printf); their stubs count one cycle.
- Two places call IRX code: the audio stream callback +0x150 (always 0x2080 -> 0x1fac: 989snd #49 0x115a4 starts the
  stream's sound, #28 0xd668, SMPD 0x1534; #49 is ~400 instructions plus the voice / SPU set-up and not native yet) and
  0x1764 (a stream's end, from 0x1ea8 when the voice ran past the buffered data). The handler sets $a0, $ra = the entry
  and `IopNativeCall::jump` = the function: the emulator continues there instead of at $ra; the function returns to
  the entry, the thread's record continues after the call (0x5bc8 / 0x1f28: 0x5830's loop is resumable for that).
  tools/iop/native_overrides.txt has `smpd_irx 6cdc` (hash bf2859e637880967) so that the compiled SMPD code hands the
  return over to the dispatcher (regenerate the iopn files with iopn_gen.py).
- Transcribed: 0x5900's loop, the pick 0x5830 with 0x130c (the read states 0..0xd per stream), 0x1ea8 (the voice's
  position frees ring bytes), 0x1278 (a looping stream starts again), 0x1f84, 0x1c3c / 0x158 / 0xc0 (the copy of the
  next sector closest to the CD head, + 1e9 on the other layer), the chunk, 0x19cc (ioman) and 0x1a5c (CD, with its
  error path), the totals, the data stream signal and the callback condition. Cycles are the IRX code's instructions
  by address range (`span(a, b)`, delay slots included).
- The IOP kernel's GetSystemTimeLow (thbase:43) was not handled (the import returned the caller's v0); it returns the
  IOP clock's low word now (the reader is its only user; [0x8dd0] is a write-only total).
- `GOW_NATIVE_SMPD_READ=0` runs the IRX thread. Shadow (`GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1`): the reader thread is
  interpreted while its shadow runs (its jalr to the callback and the return would run through in compiled code); at
  its entry and after each import / IRX call returns, the next piece is predicted dry with the import's v0 as the IRX
  got it and checked at the stub or the called function's entry it ends at: kind, semaphore id or import arguments
  (sceCdRead's LSN / sectors / destination / mode block address), return address, cycles, stores, no unpredicted store
  in SMPD's data or the stream objects. While the called IRX function runs, the thread is not followed.
**SMPD's CD thread as a native IOP thread (agent gow2-iopn10, ext gow2-iop d705ba9, iop_native_smpd.cpp)**: the thread
0xda4 (a thread entry, no wrapper) is also SMPD's "stream thread": per tick it runs 0x2428 for the six streams (the hot
compiled entries 0x24ac / 0xdd0 were this thread). It runs on the reader's `RRun` (states `CStart` ..; the shared
`runNativeThread` makes one handler call for either thread).
- loop { WaitSema [0x97b0] (the alarm handler 0xf50 signals it), sceCdStatus (cdvdman:28 through `callImport`) by the
  table 0x80c8 (1: [0xa19c] = 2; 0 unless [0xa1bc] & 0x40000000, 2 / 6 / 0xa / 0x12: the status block's +0x5ac in
  {2, 3} -> 0x230 (CD recovery, IRX call) then +0x5ac = 3 / 0, else +0x5ac = 0), [0x8b30] -> [0x97b4 + 4 * status]++,
  [0x8ba8] counts [0x8b40] (every 60th tick [0xa19c] = 1 and 0x2a10(0), IRX call), 0x2428 per stream }.
- 0x2428(stream): an audio stream that plays (+0x74, +0x78 & 0xf, & 0x8000000, not & 0x4000000, +0x12c != -1, its
  group bit in [0x8e7c] clear) -> 989snd #25 natively (`iopSnd989SoundHandle`; its error path = an IRX call of the
  stub) into +0x12c; 0 -> 0x1764 (IRX call) unless +0x104 == 0xb; else the fade state +0x178 (table 0x8314: 1 fade-in
  +0x17c += 0x888 up to 0x10000 -> 2; 3 fade-out by max(+0x134, +0x136) * +0x144 / 127 and 0x888 / 0x16c << 10; both
  then +0x140 |= 0xc01 and 0x1534 (IRX call); the fade's end and state 4: 0x1764 for a live handle).
- `GOW_NATIVE_SMPD_CDT=0` runs the IRX thread; the shadow is the reader's (`g_shc`), `GOW_SMPD_SHADOW_LONGER=<n>` lists
  the first n pieces that took longer than predicted (an interrupt or a cycle miscount: a constant excess on one state
  is a miscount; this found 0xe68's instruction missing after the +0x5ac paths).
- tools/iop/native_overrides.txt: `smpd_irx da4` (the IRX calls return to the entry).
Verification (PC, sndgp 195 s; bin36 / bin37: the reader, bin38 / bin40: + the CD thread; runs `port/iopnat/r1_*`,
`r2_shadow`, `r3_*`, `r5_shadow`): shadow **0 mismatches** (reader 22000+ pieces, 6 IRX calls; CD thread 24000+ pieces,
3 IRX calls; transfer thread / fn 06 / fn 07 0; the 989snd shadow's 20 known tick replay lines as before); native
`interpreted=0`, `missing_audible=0` in all 38 windows, no `989 ERROR`, 0 imports missing, #25 always native; compiled
SMPD per 5 s window (average after the boot) 0.152 M (z1_nat, gow2-iopn9) -> 0.114 M (reader) -> **0.017 M** (+ CD
thread); trace compare (first 150 000 lines without the getters) r1 shadow vs native 99.65 % / 3.44 % (noise 98.58 % /
7.27 %).
Console (update_iopn10b = gow2-switch 40c1b90: the reader and CD threads + gow2-nat8's d12fbfa, main md5
6d3760208f51667e3af70932b1bc6c2a; handheld, max clocks, test card copy, `port/iopn10/console_snd10.sh`, logs
`port/iopn10/con_iopn10b/`): movie 3758 pictures served and ended, Save Complete, Load into gameplay, `interpreted=0` /
`missing_audible=0` in every window of the three runs, both native threads served the whole session (0 imports
missing, #25 always native), fight 39.5 fps avg (36.0-44.0; update_iopn9's own check by the same measure
(`port/vu1clip/fps.py`) 35.0). In the fight (t=155 s) and after the load (t=55 s) a stream ran dry: SMPD's "STREAMER
ERROR OUT OF DATA RH1001C.VPK" with `989 ERROR 55` / `989 ERROR 125 3e7`; the same stream ran dry the same way in
gow2-clip's console fights with the IRX threads (`port/vu1clip/con_1`, `con_5a`): CD / EE load timing on the console,
not a native-code difference (the PC shadows are exact); watch it.
**The IRX code SMPD's native threads called, native (agent gow2-iopn11, ext gow2-iop, iop_native_smpd.cpp /
iop_native_snd989_set.cpp)**: the reader and CD threads no longer jump into IRX code on their usual paths.
- 0x1534 (a stream's parameter block, after a fade step in the CD thread's 0x2428): the Engine's `streamApply` (already
  transcribed for fn 0b's stream class) through `iopSmpdStreamApply`; its stores and LIBSD calls are performed in place
  (`XMem::apply`), dry: into the shadow's prediction. Not served (a 989snd lock held by another thread ...): the IRX
  function as before.
- 0x2a10(0) (the status block every 60th tick of a CD error): `buildStatusR` + one SIF DMA, 373 instructions (0x2a10(1)'s
  380 without 0x2948's sceSifDmaStat poll).
- 0x1764 (a stream's end, from the reader's 0x1ea8 and the CD thread's 0x2428): resumable states `EStart` .. `EUnlocked`
  of the threads' `RRun` (SmpdRun::streamEnd's code cut at its imports): #29 through the Engine (applied), the SMPD lock
  ("0x81dc"; the CD thread waits for it in the thread), a file stream's ioman close under [0xa1b0] (new `ROp::Import`
  ioman:5, stub 0x7bac), the queue entry for 0x5048 under [0xa1b8], 0x1710 / 0x1908 per channel (a channel being read:
  WaitSema [0xa884] in the thread until the reader ends its read), the reset 0x1824, the unlock (SignalSema [0xa1b4] at
  depth 0). `endStart` hands over to these states in the same piece; `run()` goes on while a state of 0x1764 is
  running or has just returned (`eJust`). Not served (lock depth, more than 8 channels, #29 not served): the IRX function.
- The stream callback +0x150 = 0x2080 -> 0x1fac (the reader, once an audio stream has buffered +0x14c bytes), in two
  pieces. Piece A (`iopSmpdStreamCallbackA` = the Engine's `smpdStreamCallbackA`): +0x150 = 0, **989snd #49 0x115a4** for
  SMPD's arguments (one channel, no sound to extend, no second descriptor; `streamStart49`: lock 0x50, 0x113a0 = 0x18140
  the group's first free stream channel (list [0x1efb8], next +0xcc, ranges 0x1ef1c) + voice lock 0x5a + `voiceAlloc`
  (priority 0x7f) with the voice's state 4, 0x18a0c the type-4 sound record (table [0x1ef5c]), its fields (volume
  (v * 127) >> 10, 0x7f, pan, paused (+0x16 = 2 for flag 1), group, voice mask), 0x11ef8 the channel's stream state from
  the descriptor (flag 0x10000) and the reset fields, 0x18af4 the channel into the sound's list, 0x18308 its refill node
  into [0x1efbc] / [0x1efc0], SignalSema [0x1efe0], 0xe7d8 live); then the piece ends with `ROp::Yield` (the thread's
  time slice ends, `cpu.yielded`): #49 woke 989snd's stream loader thread (IRX code, higher priority), which takes the
  refill node and starts the channel's voices before SMPD goes on - the order the IRX code showed in the shadow (its
  piece ran ~7000 cycles longer, the loader's work in between). Piece B (`CbB`, t.v0 = the handle): +0x12c = it,
  +0x140 = -1, 0x1534 (`iopSmpdStreamApply`), then **#28 0xd668** (`iopSnd989Resume`, resume) unless the group is muted
  ([0x8e7c]) or +0x78 & 0x1000: for a stream 0x125e0 (lock 0x53, +0x16 &= ~2; per channel whose voices play (+0 & 4): the
  voice's pitch bent by +0x14 (0x19724) and the first channel's pair voice +0x38, then +0 &= ~0x10, the voice volumes
  (0x1c68c of +0x20 / +0x22) and the counter [0x1f008]). A decline in piece A: the IRX callback, nothing applied; in
  piece B: 0x1534 or #28's stub as an IRX call (`CbB1534Ret` / `CbB28Ret` continue after it).
- `GOW_NATIVE_SMPD_CALLS=0` runs all of these as IRX code again.
- Shadow (reader / CD thread, `GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1`): a native callee is part of the piece now (its IRX
  code runs inside it; pcs outside SMPD's code are ignored): its 989snd stores are checked like the others, the LIBSD
  calls it predicts against the recorded ones (`iopLibsdRecordedGeneration`: a record cleared by another shadow
  meanwhile is counted as unchecked), and 989snd's data (0x1d300 .. 0x26b00) for unpredicted stores (`iopSnd989SnapDiff`)
  when the piece was not interrupted. A `Yield` piece is checked when the IRX code reaches its point (0x201c), and the
  next one is predicted there at once.
Verification (PC, sndgp 195 s; bin41 = 0x1534 / 0x2a10(0) / 0x1764, runs `port/iopnat/a1_*`; bin44 = + the callback in two
pieces, `a4_*`; bin45 = bin44's native code with the shadow's "interleaved" class, `a5_shadow`): shadows **0 mismatches**
(CD thread 22000+ pieces, the native 0x1764s with #29 checked incl. LIBSD and 989snd data; reader 22000+ pieces, the
callback pieces: LIBSD checked 8, 989snd data 2; 6 interleaved = store differences in interrupted callback pieces where
the IRX's stream loader thread ran inside the piece (the sound's +0x16 bit 3, the refill list head [0x1efbc]); fn 06 /
fn 07 / transfer thread 0; the 989snd shadow's 20 known tick replay lines as before); native `interpreted=0`,
`missing_audible=0` in all 38 windows, no `989 ERROR`, 0x1764 in the threads 2-4 per run native (0 IRX), callbacks 6 / 6
native (0 IRX), compiled SMPD per 5 s window 0.0166 M (r3, gow2-iopn10) -> 0.0164 M (a1). Trace compare (first 150 000
lines without the getters): a1 shadow vs native 99.64 % / 3.83 %; a2 (the callback as one piece, the loader after it)
98.17 % / 8.15 % (just outside the noise: the reason for the two pieces); a4 (two pieces) 99.25 % / 6.86 % (noise 98.58 % / 7.27 %).

**SMPD fn 00: a sound started by name (agent gow2-iopn12, ext gow2-iop, iop_native_snd989_set.cpp /
iop_native_smpd.cpp)**: fn 00 (0x2b58(handle, record + 8, sound)) is reached only from 989snd's grain 7 (`grainPlugin`,
the grain's record: +8 name (8 bytes), +0x10 prio, +0x14 kind, +0x18 / +0x1c flags). It runs outside an IOP thread (989snd's RPC
server, GetThreadId 0): no waits of its own (its semaphores are checked free).
- What it does: the sound's root (+0x28 chain) handle; 989snd **#115 0xd3f4** (lock 0x507, a block sound's register
  byte +0x4c via 0x45dc; `blockRegister115`) * 12 = the pitch; the name strncpy'd (8) and upper-cased (sysclib
  toupper); record +0xc == 0 (123 of 129 calls per 195 s of sndgp): **0x7424** (`smpdSoundByName`), else the stream path
  0x6a18 (6 of 129: below, not native yet); the new handle into [0xa1dc + 4 * [0x8bc0]] ([0x8bc0] >= 0) or queued with
  the root through 0x4fd4.
- 0x7424: 0x7338 finds the name in the 20 WAD slots (status block +4 = 0x9bf4: 12 bytes each, kind 4 = loaded; header
  [0xb588] + slot +4: +4 count, +8 entries of 0x1c bytes: name, +0x18 data offset; sysclib strcmp); SMPD's two voice
  slots (0x4d60(i) = [0x8ce8] + [0x8cec] * i: +0 SMPD handle, +8 989snd sound, +0xc prio, +0x10 / +0x14 the two volume
  factors, +0x18 a 989snd stream descriptor); a slot whose sound is gone (#25; its old handle queued for 0x5048 when
  set) or else the one of lowest priority (then its sound stopped, #29); the descriptor (word 0 = the slot's +8, +4 / +8
  the VAG in IOP RAM, +0x18 = -1); **#49** (`streamStart49`: the VAG played as a 989snd stream from RAM, volume
  (factor1 * factor2) >> 7, pan, group, flags 0x10001 | 4 (+0x10 set) | 2 (+0x14 == 0)), **#38** (the pitch),
  **#28** unless [0x8bb8] (resume), 0x4cdc the handle (kind 2, counter [0x8ccc]).
- Where it runs: every call in sndgp comes from a sound SMPD **fn 0a** starts (0x2ea0 -> #114 -> the sound's first
  grains), between fn 0a's [0x8bc0] = 0 and its [0x8bc0] = -1: [0x8bc0] counts the SMPD handles fn 00 collects at
  0xa1dc. (1) Inside the Engine: `grainPlugin` calls `smpdFn00` when the Engine runs for fn 0a's #114 (`iopSnd989Play`
  with fn 0a's stores [0x8bc0] / [0x8bb8] / [0x8bbc] seeded into its overlay) or for the tick (`inTick`); fn 0a's tail
  is transcribed (`smpdFn0a`: no sound -> the first collected handle is the result; a sound -> each collected handle
  queued with it through 0x4fd4). `GOW_NATIVE_GRAIN7_FN00=0` declines there as before. (2) In place: `smpdFn00`
  (iop_native_smpd.cpp, override at 0x2b58, reached when fn 0a / the tick run as IRX code) computes it in the Engine
  (`iopSmpdFn00`) and applies the stores / LIBSD calls. Both decline (the IRX code runs) on the stream path, 989snd's
  lock held by another thread, the queue semaphore [0xa1b8] not free.
- Found on the way: #49's 16-iteration voice table loop (0x11aec) is 7 instructions per iteration, the Engine counted 6
  (16 cycles short per #49: SMPD's stream callback piece A too, where the shadow had counted it as "interrupted").
- Shadow (`GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1`): the Engine's prediction at fn 00's entry, checked at its return: v0,
  the stores, the LIBSD calls, SMPD's data 0x8b00 .. 0xb600 and the two slots and 989snd's data for unpredicted stores,
  the cycles. Verification (PC, sndgp 195 s; bin50 = fn 00 in place, runs `port/iopnat/b7_*`; bin53 = + inside the
  Engine for fn 0a, `b10_*`): shadows **0 mismatches** (fn 00 104 / 111 calls, cycles exact (bin47 without the #49 loop
  fix: +16 per call, counted as "interrupted"); cmd 0x68 (fn 0a) 53085 calls / 0 mismatches, declines 146 -> 31; tick 0;
  the threads, fn 06 / 07 / 02 0; the 989snd shadow's 20 known tick replay lines); native `interpreted=0`,
  `missing_audible=0` in all 38 windows, no `989 ERROR`, batches 93.5 % whole; trace compare b10 99.64 % / 4.20 % (noise
  98.58 % / 7.27 %).
- Next: the stream path 0x6a18 (0x5e9c a stream already open under the name: +0x154 users; 0x67e4: 0x65f8 a preloaded
  stream (+0x78 & 0x4000000), else 0x6684 channels by kind / extension, 0x5584 n free stream slots (0x1908 / 0x46ec;
  eviction through 0x1764 when none), 0x632c the CD TOC lookup 0x504 / 0x46c (913 entries, a case-insensitive compare),
  SignalSema [0xa878]; the SMPD lock 0x5314 "0x8998" around the name (+0x110 = NAME.VPK upper-cased); 0x20a0 the stream's
  sound fields (+0x150 = 0x2080 until +0x14c bytes are buffered), 0x4cdc (kind 1)); flags [0x8d08] = 0x40000000 (CD).
**SMPD fn 00's stream path, fn 20, fn 0f (agent gow2-iopn13, ext gow2-iop, iop_native_snd989_set.cpp /
iop_native_smpd.cpp)**: all three run inside 989snd's Engine (stores into its overlay, no side effects until applied),
cycles per basic block (tools/iop/irxblocks.py), one per import stub.
- **fn 00's stream path 0x6a18** (`smpdStreamByName`; record +0xc = the stream kind, 6 of 129 fn 00 calls per 195 s
  of sndgp): the missing-file list (0xa888, 9 bytes per name, counts at 0xb188); flags = kind | [0x8d08] (0x40000000:
  CD) unless bit 31 / 30, 0x800 (+0x14 == 0), 0x1000 ([0x8bb8]), 0x100 (+0x10); with +0x10 or [0x8bbc] 0x5e9c looks for
  an open stream "NAME.VPK" / "NAME.VAG" (sprintf "%s.%s", upper-cased, strncmp 0x18 against +0x110): one more user
  (+0x154, fade state 3 -> 1), its handle. Else **0x67e4** opens one (`smpdOpenByName`): 0x65f8 (preloaded streams:
  declines), 0x6684 the channel count (the three names at 0x8e1c, else the table 0x8988 by kind), **0x5584** n free
  consecutive slots (first fit; each 0x1908 = lock "0x81f8", the channel reset 0x1824, unlock; +0x104 = 0xd; the first
  one +0x104 0xb / +0x74 n / +0x7c prio / +0x78 flags / 0x46ec its ring), **0x632c** the CD file (name.vag / .vpk /
  .wad; the language digit for the last character when [0x8b44 + 4 * [0xa1d8]] > 0 and that file exists), **0x504 /
  0x46c** the TOC lookup ([0x8b28], [0x8b24] = 913 entries of 0x24 bytes, the case-insensitive compare 0x3d8): size /
  sector count / sectors (+0x80 / +0x84 / +0x88..; above 9999999 on layer 2 [0x8b1c]) into the stream, +0x78 flags,
  +0x128 = 0, **SignalSema [0xa878]** (the reader thread; `IopNativeWrites::signal`), then under the lock "0x8998"
  (`OpenResourceFile`) +0x78 |= 0x8000000 and +0x110 = NAME.EXT. **0x20a0** the stream's sound fields (+0x12c -1,
  +0x40 = 0x1db8, volume / pan / pitch / group, fade state, +0x14c the bytes before the callback, +0x150 = 0x2080),
  0x4cdc the handle (kind 1). The SMPD lock (0x5314 / 0x53d8) is taken and freed inside the prediction (its WaitSema on
  the free semaphore and the last unlock's SignalSema cancel); held by another thread: decline. Not served (the IRX code
  runs): STREAMER KILL (no free slots: 0x5584 ends a lower-priority stream with 0x1764), a file not in the TOC (0x1710,
  STREAMER ERROR MISSING FILE), a preloaded stream, an ioman stream (bit 31:
  0x61d0), 0x20a0's callback at once (+0x2c >= +0x14c), a channel being read. `GOW_NATIVE_FN00_STREAM=0` declines
  there as before.
- **fn 20 (0x2d6c)** (`smpdFn20`, grain 7's other SMPD function: a named marker): the first free of the four entries
  0xa104 + 0x20 * i gets the handle (0x4d84(i) object, 0x4cdc kind 3), the name (strncpy 0x18), the sound's +0x3a; the
  handle collected at 0xa1dc or queued (0x4fd4) as fn 00's; then **0x2a10(1)**: the status block (0x9bf0, 0x5c0 bytes)
  rebuilt and sent to the EE. The SIF DMA is an `IopNativeWrites::dma` entry (source, EE destination, size, sent after
  the first `at` stores: the block as it was then, also when later Engine stores change it); `iopNativeApplyWrites`
  sends it with `sifSendToEe`. Served inside the Engine (fn 0a's #114, the tick) and in place at 0x2d6c (override
  `smpdFn20`, reached from 989snd's grain 7 through the dispatcher).
- **fn 0f (0x70d8)** (`smpdFn0f`, cmd 0x68 from the EE: a stream opened by name, prio -1): 0x67e4 as above; opened:
  0x10b8 ([0x8b30] = 1, 0x97b4 .. 0x9bb0 cleared); 0x2a10(1). Movies (flags 0x20; ~1 per 195 s of sndgp) too: 0x6684
  gives 2 channels, the extension from the pointers at 0x8e0c (".pss" / ".m2v" / ".psw" / ".m2w" by flags 0x40 / 0x80),
  0x632c tries "%s.PSS" then "%s.M2V" (with 0x80 first "%s.PSW" / "%s.M2W"; pointers at 0x8dfc) in the TOC, the one
  found sets 0x40 (M2V / M2W) and clears 0x80 (PSS / M2V). Served through `iopNativeSmpdArgsResult` (cmd 0x68 single
  and in batches). `GOW_NATIVE_SMPD_FN0F=0` declines.
- Shadow: fn 00 and fn 20 share fn 00's shadow (prediction at the entry, checked at the return), which now also
  snapshots the six stream objects for unpredicted stores; fn 0f is checked by 989snd's cmd 0x68 shadow.
- Verification (PC, sndgp 195 s; bin54 = the stream path, runs `port/iopnat/c1_*`; bin55 = + fn 20 / fn 0f, `c2_*`;
  bin56 = + movies, `c3_*`): fn 00 / fn 20 shadow **0 mismatches**, cycles exact (the stream calls 4763 .. 27006
  cycles, mostly the TOC search), 0 declined (before: 6 per run); cmd 0x68 shadow 0 mismatches, its declines 31 -> 26
  (c1) -> 8 (c2, c3: fn 0f 15-16 calls served, the movie one in c3); the 989snd shadow's 20 known tick replay lines as
  before; native `interpreted=0` and `missing_audible=0` in all 38 windows, no `989 ERROR` / OUT OF DATA; trace
  compare c1 **99.59 % / 3.64 %**, c2 99.38 % / 5.50 %, c3 98.32 % / 8.95 %, c4 98.39 % / 6.87 % (noise 98.58 % /
  7.27 %; in c3 / c4 the shadow run (the IRX code) made ~40 more stream uploads (cmd 0x5a, LIBSD 17) in the first
  150 000 lines than in every other run; the native runs' counts equal b10's: run-to-run spread of the oracle run).
- **fn 0c's stop of the stream class's last user and of the marker class** (ext gow2-iop d66c109): 0x121c's last user
  -> 0x1f84 (group muted in [0x8e7c] or flags 0x1000) -> **0x1764** inside the Engine (`smpdStreamEnd`, as
  `SmpdRun::streamEnd`: #29 on +0x12c, the lock "0x81dc", the handle queued for 0x5048, 0x1710's channel stops; an
  ioman stream or a channel being read declines), else 0x16ec (fade state 0 -> 4, else 3); **0x26ec** (fn 20's
  marker): its entry 0xa104 + 0x20 * (handle & 0xff) and +0 freed, 0x2a10(1). c4 (bin57): shadows 0 mismatches,
  989snd's Engine declines only on its lock held by another thread (L140), native `interpreted=0`,
  `missing_audible=0`.
**SMPD fn 0d, the SPU RAM allocators, fn 21 / 22, 0x71dc (agent gow2-iopn14, ext gow2-iop d1fd902,
iop_native_snd989_set.cpp)**: inside 989snd's Engine like fn 0f.
- **0x68 fn 0d (0x48e4)** (`smpdFn0d`, ~11 per boot, all before t = 5 s): the first free of the 20 bank slots 0x9ce4 +
  0x24 * i (+0 = 0); args +0x18 != 0: SPU RAM from 0x430c into +0xc; +8 the size (0 when none was taken and [0x8ca4] >=
  0); +0x20 &= ~0x3000. args +0x14 != 0 (the bank's EE address) and [0x8cc4] == 0: the request for SMPD's loader thread
  0x4718 ([0x8cb8] = the handle, [0x8cbc] = the EE address, **SignalSema [0xa670]**; the thread itself, IRX code, pulls
  the bank with sceSifGetOtherData in 0x2010-byte pieces into 989snd #129). Then the serial [0x8cc8] (1 .. 0xfff) into
  +0x20, the name (strncpy 0x10) at +0x10, +0x1f = 0, 0x2a10(1); returns slot + (serial << 4); no free slot: 0. The
  load at once from the file (0x4860: sprintf, the ioman semaphore [0xa1b0], **989snd #9**) declines (not reached in
  sndgp). `GOW_NATIVE_SMPD_FN0D=0` declines.
- **SMPD's SPU pool** (`smpdSpuAlloc` = 0x430c -> 0x3fb4(size, 1, 0x40); `smpdSpuFree` = 0x4330 -> 0x4190): lists at
  0xa210 + 0x20 * pool + 0x10 * kind (+8 free total, +0xc the first block {+0 next, +4 size, +8 address, +0xc used});
  the pool [0x8ca4] (< 0: none), [0x8ca8] != 0: the last fitting block, cut from its top. A block is split with a node
  from the list [0x8cac] (0x3d7c; 0x3d9c gives one back). The SPU part of a taken block goes back into **989snd's SPU
  block table** with #77, so that 989snd's bank loader can take it; a freed block is taken out of it again with #76.
- **989snd's SPU block table** (0x24e38, 129 records of 0x18: address, size, used, parent, left, right; a size tree at
  [0x1ee74], [0x1ee78] nodes) under its own recursive lock 0xfba4 / 0xfc00 (semaphore [0x1ee7c], owner, depth: as the
  main lock, taken and freed inside the prediction; held by another thread: decline): `spuInsert` 0x10300,
  `spuRemove` 0x10248, `spuFree` = #77 0xfec4 (merged with the neighbours), `spuTake` = #76 0x10044 (the block holding
  the range cut at its start / end / middle). #75 0xfc84 (best fit) and 0xfd7c (cmd 0x0e's effect area) are not
  transcribed yet; the helpers they need are.
- **fn 21 / 22 (0x3560 / 0x35b8)** (cmd 0x4c; the 4c path now hands the Engine the argument block for the 3rd .. 5th
  arguments): a3 == 3: the pool [0x8ca4] = a4, [0x8bc8] = a1 * 2 (else a0 * 8), [0x8bc4] = SPU RAM of that size (the
  movie's audio buffer; once per run each); fn 22 frees it. `GOW_NATIVE_SMPD_ALLOC=0` declines both.
- **0x71dc** (cmd 0x4c, 16 per run): a stream ended by its slot: [0x8b30] = 0, 0x1764 (`smpdStreamEnd`).
- **fn 10 (0x6f3c)** (cmd 0x4c, 6 per run; ext gow2-iop c9da31a): on != 0: **989snd #67** 0xee94 (lock 0x4b), else
  **#68** 0xf000 (lock 0x4d) over the live sounds ([0x1ee54], next +0x24) whose group (+0x17) is in the mask: a stream
  (type 4) `pause1238c` (lock 0x52: +0x16 |= 2, each channel +0 |= 0x10, its voice and the first channel's pair voice
  VOLL / VOLR / PITCH 0, [0x1f008] - 1) / the existing `resume125e0`; other sounds 0xedbc / 0xee28 (children +0x2c /
  siblings +0x30 first) with 0x1b1e4 (voice lock 0x7a: the sound's voices to 0) / 0x1b47c (voice lock 0x7b: volumes by
  0x1c68c, pitch by 0x1b6d4 / 0x1b634 back), +0x16 bit 1 set / cleared; then [0x8e7c] |= / &= ~mask, returned.
  `GOW_NATIVE_SMPD_FN10=0` declines. PC d3: 4c shadow 0 mismatches (4 pause / 2 resume served).
- **fn 02 with queued calls** (0x3534 when [0x8d00] > 0; ext gow2-iop 2762a61; the in-place fn 02 still serves the empty
  queue): **0x5200** under the free semaphore [0xa1b8] runs the pairs at 0xa674: (a, b) a != 0: **0x506c** (a's object
  from 0x4da8, else the first pool-0 object with +0 == 0 takes a; b into the first free of its 8 child words +8; two
  17-cycle delay loops), else **0x5168** (b out of every pool-0 object, an object left without children freed);
  [0x8d00] = 0, 0x2a10(1). PC d4: 7 served, 4c shadow 0 mismatches.
- Console (update_iopn14 = gow2-switch 127a596, with all of the above and d66c109; handheld, paired with update_iopn13):
  movie, save, load, `interpreted=0` / `missing_audible=0`, fight 39.2 vs 38.5 fps; one `989 ERROR 55` per fight in
  both builds (the watch item). New default (status.md). No new override stubs: the iopn inputs are unchanged.
- Shadow: cmd 0x68's shadow now also snapshots SMPD's data (0x8b10 .. 0xb5b0) and reports an unpredicted SMPD store;
  the 989snd shadow line ends with "fn declines": the SMPD functions behind the declined 0x4c / 0x68 calls.
- PC (sndgp 195 s, runs `port/iopn14/runs/d1_*`, `d2_*`): shadows 0 mismatches (fn 0d 11 / fn 21 1 / fn 22 1 / 0x71dc
  16 served), cmd 0x68 declines 7 -> 1 (0x3050), native `interpreted=0`, `missing_audible=0`. Still declined in 0x4c
  per 195 s: 0x7148 (fn 06: native in place, not inside the Engine) ~460, 0x3534 (fn 02 with a queued 0x506c / 0x5168)
  4-7, fn 1e 0x3db4 3, fn 03 0x7878 3 (fn 10 since c9da31a and fn 02's queue since 2762a61: served).
- d1's native run showed, once at t = 145 s, `989 ERROR 55 84000003`, `STREAMER ERROR OUT OF DATA RH1001C.VPK`,
  `989 ERROR 125 3e7`, `989 ERROR 55 84010003`: the console's watch item, here on the PC for the first time (no fn 0d /
  21 / 22 call after t = 40 s; d2's native run and the shadow runs: none). Intermittent stream underrun, not yet
  explained.

**SMPD fn 06 / fn 1e / fn 03 inside 989snd's Engine, waits in place, lock waits (agent gow2-iopn15, ext gow2-iop)**:
- **fn 06 without a wait** (0x7148, ~460 calls per 195 s, `case 0x7148u` of `Engine::smpdFn`): the buffered-bytes test
  of 0x1d24 (fewer than asked: declines, the printf path), +0x180 / +0x184, SignalSema [0xa87c] as
  `IopNativeWrites::signal` (outside a thread the transfer thread runs only after the call, so the order against the
  stores does not matter), 0x2a10(1) as `smpdStatusToEe`. `GOW_NATIVE_SMPD_FN06=0` declines (the in-place override
  serves, as before).
- **In-place SMPD functions from cmd 0x4c** (`Result::inPlace`, `iopNativeSmpdInPlaceServable`): an SMPD function with
  a wait that cannot be predicted (fn 06 with `wait`: 3 per run) is run by `applyServed` through its native override
  (`iopNativeSmpdRun`, cpu.pc / a0-a3 as 989snd's jalr sets them), its result becoming the reply and its cycles added;
  only when the override cannot decline afterwards (checked first) and only in native mode (the shadow checks it as
  SMPD's fn 06 shadow). The batch then goes on: no IRX code for these calls. `GOW_NATIVE_SMPD_INPLACE=0` off.
- **Lock waits** (`waitLocksFree`, iop_native_snd989.cpp): a command (single or inside a batch) declined because another
  IOP thread holds 989snd's lock (semaphore [0x1ee7c], the same one as the SPU table's) or SMPD's (0x5314, [0xa1b4]):
  outside a thread the IRX code's WaitSema there runs the other threads until it is free, so the native code waits until
  the semaphore is free, gives it back at once and predicts the command again. `GOW_NATIVE_LOCKWAIT=0` off. PC runs
  e2..e4: 0 such waits needed (the 0x68 / 0x33ec declines of earlier runs are shadow-only: there the IRX threads
  interleave).
- **fn 1e** (0x3db4(ioSize, spuSize), `smpdFn1e`): the node list 0xa270 set up on first use, sizes rounded (negative:
  all of the arena [0x8ca0] / 989snd #79's largest free record, `spuLargest`), the pool entry 0xa210 + 0x20 * [0x8cb0]
  (kind 0 IOP RAM from the arena 0x3c5c `smpdArena`, CpuSuspendIntr / CpuResumeIntr without effect; kind 1 SPU RAM
  from 989snd #75 `spuAllocBlock` = 0xfc84: best fit through 0x10394 `spuFind`, cut from the record's start, tree
  remove / insert), each with a block node from 0x3d7c. Declines: the arena too small (AllocSysMemory, an import),
  no SPU RAM (989snd error 0x20). `GOW_NATIVE_SMPD_FN1E=0` declines.
- **fn 03** (0x7878(a0, eeSrc, size), `smpdFn03`): the first free of the 20 slots 0x9bf4 (12 bytes), IOP RAM by 0x4354
  (SMPD's pool: `smpdPoolAlloc` = 0x3fb4 generalised to kind 0 / align 0x10, else the arena), slot +4 / +8 / +0 = 1, the
  copy by sceSifGetOtherData as `IopNativeWrites::fromEe` (EE -> IOP, done at once as the HLE import: applied by
  `iopNativeApplyWrites` through `IopHost::readGuest`), +0 = 4, 0x2a10(1); returns the slot (-1: none / no memory).
  `GOW_NATIVE_SMPD_FN03=0` declines. Shadow: the copied bytes compared with the EE source after the IRX call ("EE copy
  at"), and cmd 0x4c's shadow now also snapshots SMPD's data (unpredicted SMPD stores, as 0x68's).
- PC (sndgp 195 s, `port/iopn15/runs/e1_*` .. `e5_*`, all with `GOW_AUDIO_OUT=0` from e2 on): 989snd shadow 0
  mismatches (4c / 68 / all), smpd shadows 0 mismatches; fn 06 463 served in the Engine (e1), fn 1e 2 + fn 03 3 served
  (e4); batches whole 9993 / 10000 (e1, was 7533 / 8000 in iopn14's d4), 7996 / 8000 (e4: the rest stop at commands
  the batch does not serve at all, not at a declined one); native `interpreted=0`, `missing_audible=0`; trace compare
  e1 99.17 % / 6.85 % (noise 98.58 % / 7.27 %). Watch item: `989 ERROR 55` in e1 / e3 shadow (IRX) runs and in e3's
  native run (three streams at t = 240 s), none in e2 / e4: intermittent in both modes, as before.
- **Double effects the shadow cannot see**: until ext 3ef7261 `applyServed` also ran the in-place fn 06 override for
  every 0x4c fn 06 the Engine had served (a second status-block SIF DMA and SignalSema per call; native mode only,
  where no shadow runs). Since then in-place functions run only for results marked `inPlace`
  (`iopNativeSmpdRunInPlace`), and every PC pair is checked by **`tools/iop/effcheck.py <shadow run> <native run>`**:
  SIF DMAs by size counted up to the same RPC line of both LIBSD traces (equal within 2 %) and SignalSema per
  semaphore id (`[iop-sema]` lines of `PS2X_IOP_NATIVE_STATS=1`; the native run must not signal more). e5 (with the
  bug): status DMAs 3269 / 3807 FAILED; e6 (fixed): 3349 / 3347 ok.
- Console (handheld, max clocks, test card copy, paired in one session, `port/iopn15/console_snd15.sh`): update_iopn15
  (gow2-switch cbed4c4, with the double fn 06) movie 3758 pictures served and ended, Save 17 -> 19 -> 20 -> 11, Load
  3 -> 5 -> 6 -> 9 -> 11, `interpreted=0` / `missing_audible=0`, fight 37.7 fps vs update_hw3 36.1, no `989 ERROR 55`;
  batches whole 11996 / 12000 in the movie run, the fight stops at 0x68 fn 0b 0x33ec 18 times. Not installed (the bug).

**0x68 fn 0b's stream end, cmds 0x0e / 0x0f, LIBSD 23's attribute block (agent gow2-iopn16, ext gow2-iop)**:
- **fn 0b's stream path when the stream's sound is gone** (`Engine::streamParamsEnd`): 0x21b4 with +0x12c 0 or 989snd
  #25 finding no sound for it calls 0x1764 (the stream's end) and returns +0 (now 0). Served with the Engine's
  `smpdStreamEnd` (#29, the handle queued for 0x5048 under SMPD's lock, the channels reset; an ioman stream or a channel
  being read still declines). This was the last 0x68 / 0x33ec decline of the batches (PC 2 per run, console fight
  18-27). `GOW_NATIVE_SMPD_FN0B_END=0` declines as before.
- **cmd 0x0e** (0x610 -> 0xde00(cores, mode) -> 0xde60(core, mode, 0, 0), `Engine::cmd0e` / `effectMode`): the effect
  mode per core: same mode -> delay / feedback + sceSdSetEffectAttr; a new one -> effect off (sceSdSetCoreAttr(2 +
  core, 0), EVOL 0) and the old work area back to 989snd's SPU table (0xfec4, `spuFree` without #77's wrapper), the new
  area from **0xfd7c** (`spuTakeAligned`: best fit below a 128 KB boundary of a free block's end, taken through 0x10044),
  0x38f4 (the depth ramps off), EEA (sceSdSetAddr 0x1d00 + core), sceSdSetEffectAttr, the mode, [0x1ee20] = -1 (the
  tick's `effectsTick` then sets the work area). Errors 0x56 / 0x57 / 0x58 decline. **cmd 0x0f** (0x63c -> 0xe1a0 ->
  0xe21c, `Engine::cmd0f` / `depths`): the depths per core, EVOL L / R at once unless a work area is pending. Batches
  only (no stub), like 0x0b / 0x4e. `GOW_NATIVE_SND989_FX=0` declines both.
- **sceSdSetEffectAttr's attribute block in `IopNativeWrites::Sd`** (`attr` / `hasAttr`): the IRX code passes a pointer
  into its own frame; a native call carries the five words {core, mode, depth L | R << 16, delay, feedback}, and
  `iopNativeApplyWrites` puts them below the stack pointer (as the IRX frame would be) and passes that pointer. Recorded
  calls read the block at a1, and `Sd::operator==` compares blocks for ordinal 23. The native LIBSD's sceSdSetEffectAttr
  now reads depth R at +0xa (it read the delay word at +0xc as EVOL R; GoW II sends 0 for both).
- Batch statistics: the `[snd989-batch] stops:` line also lists the Engine's decline line per SMPD function
  (`iopSnd989LastFailLine`).
- PC (sndgp 195 s, `port/iopn16/runs/f1_*`, `f2_*`): f1 (stream end only): batches whole 9996 / 10000 (the other 4 =
  0x0e / 0x0f, not served then), no 0x33ec stop; smpd shadow `smpdFn0b stream end` 4, 0 mismatches. f2 (all):
  **8000 / 8000 batches whole**; the LIBSD calls of 0x0e / 0x0f equal the IRX run's (sd 23 core 0 mode 0, EEA 0x1fffdf
  + sd 23 core 1 mode 4, then the tick's sd 31). The 989snd shadow does not see these two (sent at boot before its
  first check), so the trace is their check. f2: shadows 0 mismatches, effect check ok (status DMAs 3350 / 3349),
  `interpreted=0`, `missing_audible=0`. Trace compare f1 99.03 % / 7.10 %, f2 98.86 % / 7.86 %. `989 ERROR 55`: f1
  shadow 2x, f2 native 1x (intermittent in both modes, as in iopn15's e1 / e3). f1's effect check flagged semaphores 9 /
  11-18 because its shadow (IRX) run had `989 ERROR 55` twice (streams stopped: fewer reader signals there); the native
  run's counts equal e6's.

**Survey for the next step: 0x68 0x3050, SMPD's boot (gow2-iopn16, not transcribed)**. Once per boot, outside a
thread (989snd's RPC server), so it suits an in-place native function (`Result::inPlace`) that makes the kernel calls
itself through `callImport` (structs on the stack as the IRX code builds them), checked by comparing SMPD's data
(0x8b10-0xb5b0 + its arena) and the kernel's thread / semaphore tables after the call with an IRX run. In order:
printf; the 0x20-byte argument block -> 0xa1bc (a0 must be 0x20, +8 0x40, +0x10 0x5c0, else -1); status EE address
+0xc -> 0x8bb0, +4 -> 0x8bb4; memset 0x9bb0 (0x40) and 0x9bf0 (0x5c0) (sysclib 14); 989snd #97(0x381c, 0x3a40) (two SMPD
functions handed to 989snd); CreateSema x3 {0, 0xbead0003 / 4 / 0xa, init 1, max 1} -> 0xa1b0 / 0xa1b4 / 0xa1b8;
**0x794** (388 instructions: the TOC through ioman open / lseek / read / close (ioman 4 / 8 / 6 / 5), 0x3c5c, 0x3d8
compares, sysclib 12 / 19 / 21, printf; non-zero and [0xa1bc] & 0x40000000 -> return); **0x4e70** (the object pools
0x8cd0: 4 x 0x3c5c(stride * count, 4), then the constructors 0x4408 x8 (stride 0x28), 0x1990 x6 (0x188: the streams),
0x76c8 x2 (0x58), 0x2660 x4 (8)); **0x6d24(0xa874, [0xa1bc])** (the reader: 989snd #48(0xa, 0x2000, 0, 0), [0x8d08] =
flags & 0xc0000000, CreateSema 0xbead0005 / 6 / 8 -> 0xa878 / 0xa87c / 0xa884, CreateThread {0x2000000, 0xb0de0003,
0x6cdc, 0x2000, 0x42} + StartThread -> 0x8e74 and {.., 0xb0de0004, 0x6d00, ..} -> 0x8e78 (the reader / transfer
thread entries), CreateSema 0xbead0007 -> 0xa880, 0x3c5c(0x60000, 4) -> 0x8d04 (none: -3), 0x46ec(0x4d3c(i), 0x8d04 +
i << 16) for the 6 streams, +0 = 0, cdvdman 37(0x5540)); **0xf80** (the CD thread: CreateThread 0xb0de0002 + start ->
0x8b3c, CreateSema 0xbead0002 -> 0x97b0, thbase 39(0x411a) (USec2SysClock), timrman 4 / 20 / 22 / 23 (a hardware
timer, handler 0xf50 = the alarm that signals 0x97b0) -> 0x8b34 / 0x8b38); **0x4c1c([0xa1bc])** (0x3c5c, the loader
thread 0x4718: CreateThread 0xb0de0005 + start, CreateSema 0xbead0009); **0x79b0** (0x72b8: SMPD's RPC server, then
its static constructors through the list at [0x8e80]); 0x2b24(1) (0x2948: the status SIF DMA); 0x2a10(1); printf.
The thread loops behind 0x6cdc / 0x6d00 / 0xda4 are native already (gow2-iopn9 / 10); 0x4718 (#129) is not. The
hardware timer and cdvdman 37 stay HLE imports until task 6.

**SMPD's boot 0x3050 natively (gow2-iopn17, ext gow2-iop `iop_native_smpd_boot.cpp`)**. An override at 0x3050 (reached
by 989snd's jalr) runs the routine as a resumable sequence of steps. A native step makes its kernel calls through `callImport` with the parameter blocks
written where the IRX frame holds them; a step still IRX code is entered with `$ra` = SMPD + 0x7f00 (the first
address after SMPD's text, where the same handler is registered: the compiled code's return leaves the module there,
so no stub and no regenerated iopn_smpd are needed) and `sp` = the routine's frame; the handler then goes on with the
step's result. Native: the argument
block and its check, the two EE addresses, the memsets, 989snd #97 (two stores into 989snd's 0x1e5ec / 0x1e5f0), the
three semaphores; **0x4e70** (the four pools through the native 0x3c5c, the constructors 0x4408 / 0x1990 + 0x1824 /
0x76c8 / 0x2660); **0x6d24** after its first call, 989snd #48 (0x10cbc, 989snd's stream system, still IRX code entered
the same way); **0xf80** (CD thread, its semaphore, USec2SysClock, hardware timer 1 with the handler 0xf50);
**0x4c1c** (0x3c5c(0x2020), the loader thread 0x4718, semaphore 9); **0x79b0** (in fact only the 20 vag bank slots
`0x72b8(i)` = 0x9bf4 + 12 i cleared; the survey's "RPC server / static constructors" was the next function); the
end: 0x2b24(1) and 0x2a10(1) as `sifSendToEe` (+ the native status block). Since gow2-iopn18 also native:
**0x794** (the TOC): [0xa1bc + 0x14] -> two layers ([0x8b14] = 2, [0x8b1c] = [0xa1bc + 0x18] + 0x10b); the sector
buffer 0x8f70 (0x808 x 0xed); 0x1bc = sceCdRead(lsn, 1, 0x8f70, mode {0x14, 0, 0}) + sceCdSync(0) + sceCdGetError
(again while 0x30) through `callImport` (the runtime's cdvdman file service on the disc image, no CD model); the
primary volume descriptor (sector [0x8b18] + 0x10; error -2, root extent still 0xedededed -0xb); a depth-first walk
of the whole ISO 9660 tree (the IRX code's 16-byte {extent, size} stack as a host vector; every record printed as the
IRX code does, printf stack arguments written at the 0x794 frame with the cpu's sp set to it); the newest recording
date; "part1.pak" (0x3d8: compare ignoring case, sysclib 6 on differing pairs) -> [0x8b18] = its extent + the layer
start; sprintf of the date into 0x9bb0 (the status string sent to the EE); then `cdrom0:\GODOFWAR.TOC` through ioman
open / lseek end / lseek 0 / read into 0x3c5c(size, 4) / close -> [0x8b20] buffer, [0x8b24] count, [0x8b28] = buffer
+ 4, [0x8b2c] = buffer + 4 + 36 count. **989snd #48** (0x10cbc(0xa, 0x2000, 0, 0), 989snd's stream system, inside the
reader step): the counters 0x1efbc .. 0x1efd8 cleared, sceCdSync(0x10), [0x1ef60] count, [0x1ef68], [0x1ef74] half
the buffer size (size / 0x1000, at least 2, << 12), four threads {0x2000000, 0, entry, 0x800, [0x1de84] + 0 / 2 / 1 /
3} for 0x16c9c (the stream loader), 0x13ae8, 0x170e8, 0x1573c -> 0x1eff8 .. 0x1f004, five semaphores {1, -, 0, 1} ->
0x1efe0 / 0x1efe4 / 0x1e5b4 / 0x1e590 / 0x1eff0; the allocations through 989snd's hook [0x1e5ec] = SMPD 0x381c (kinds
4 / 5: the bump cursor [0x8c8c] under CpuSuspendIntr, done natively): count x 0x78 records ([0x1ef5c]; +0 = i << 16 |
0x4000001, +0x38 -1, +0x74 1, +0x3c .. +0x4b 0x7f), count x size IOP buffers, the SPU RAM 0xfc84(count x size) (the
Engine's `spuAllocBlock`, exported as `iopSnd989SpuAlloc`: computed first as a probe, its stores applied in place),
count x 0xd4 streams linked through +0xcc from [0x1efb8] (two halves each of IOP buffer and SPU RAM); a3 == 0:
[0x1ef78] = [0x1ef84] = 0; 64 slots at 0x25b28 (stride 0x14) cleared; the four threads started; 16 {0, count - 1}
halves at 0x1ef1c; [0x1ef64] = 1. Not served (the IRX function runs, nothing done yet): a second init ([0x1efb8] != 0),
the hooks not SMPD's 0x381c / 0x3a40, the SPU lock held. A failure after side effects (a thread or an allocation)
enters #48's IRX error block with its frame set up (saved registers, `$ra` = SMPD + 0x7f00, fp): the 989 error, the
clean-up 0x186e4, 0 back to the reader step; never seen.
Verification (gow2-iopn18, PC): boot dumps all native = 0x794 as IRX (mask 1) = #48 as IRX = the whole IRX routine
(`GOW_NATIVE_SMPD_BOOT=0`), including the 0x8c8c allocations and 989snd's data / bss; the 99 directory printfs equal;
`PS2X_IOP_TRACE` the same calls with the same arguments (leftover registers aside; the IRX #48 also shows its export
call and 0xfc84's lock: GetThreadId / WaitSema / SignalSema on 989snd's SPU semaphore, a net no-op the Engine skips).
sndgp 195 s pair (`port/iopn18/h1_*`): shadows 0 mismatches, native `interpreted=0`, `missing_audible=0`, no 989
ERROR, trace compare 99.41 % / 7.13 % (baseline 98.58 % / 7.27 %), effect check ok. The whole boot routine 0x3050 now
runs without IRX code.
- Switches: `GOW_NATIVE_SMPD_BOOT=0` (the IRX routine), `GOW_NATIVE_SMPD_BOOT_IRX=<hex>` (steps as IRX code: bit 0
  0x794, 1 0x4e70, 2 0x6d24, 3 0xf80, 4 0x4c1c, 5 0x79b0). `GOW_NATIVE_SND48=0`: 989snd #48 as IRX code (inside the native reader step).
- Check: `GOW_SMPD_BOOT_DUMP=<file>` appends SMPD's whole data / bss (0x8b10-0xb5b0), the arena the routine allocated, the memory SMPD's
  0x381c cursor [0x8c8c] handed out (989snd #48's records, buffers, streams), 989snd's data / bss (0x1de6c-0x26100), after the routine, in both modes (the IRX routine is observed by entering it with `$ra` =
  SMPD + 0x7f00). Native vs IRX: identical (arena 0xae275..0x11a630). `PS2X_IOP_TRACE` (imports between the two "=====" printfs):
  the same kernel calls with the same arguments (thread ids 0xa / 0xb, hardware timer id); differences only in
  registers the callee ignores (a1 / a2 / a3 left over in the IRX code), 989snd #97 (an export call there, two stores
  here) and the end's SIF DMAs (sifman 7 / 8 + strcpy in the IRX code, `sifSendToEe` here, as fn 02).

**SMPD's loader thread 0x4718 and 989snd #129 natively (gow2-iopn19, ext gow2-iop `iop_native_smpd_loader.cpp`)**.
The thread that loads a sound bank the EE holds in its memory (SMPD fn 0x0d: [0x8cb8] the slot handle, [0x8cbc] the
EE address, SignalSema [0xa670]) runs as a native IOP thread on the reader's mechanism (pieces between the blocking
kernel calls; re-entered at its entry 0x4718 when a wait / delay ends or an IRX call returns). Per request: the slot
0x9ce4 + 0x24 ([0x8cb8] & 0xf), then per 0x2000-byte chunk sceSifGetOtherData (HLE, at once), DelayThread(1000),
**989snd #129** (0x83bc(src, 0x2000, 0, 0, 0)), [0x8cbc] += 0x2000, DelayThread(1000) while #129 returns 1; then #15
(0xa3a0: every 'SBv2' bank's entries of kind 4 / 5 get the named object [0x1e600] list entry they refer to, every
bank +8 |= 2), slot[0] = the bank, +0x20 |= 0x2000, 0x2a10(1). #129 is transcribed as a resumable machine (its state
between the waits in `Parse`, the rest in IOP RAM as the IRX keeps it): the parser context 0x1f398 (+0 bank, +4
state, +8 file offset, +0x10 / +0x14 header size / left, +0x18 data offset, +0x1c / +0x20 data size / left, +0x34
flags); state 0 = the file header {version 1 / 3, +4 < 3, +8 header offset, +0xc size, +0x10 data offset, +0x14 data
size}, the bank's IOP memory through 989snd's allocator hook = SMPD 0x381c kind 1 (one of 19 blocks of 0x1d00 at
[0x8c90], used bytes 0xa1fc, else AllocSysMemory(0, size, 0)); state 1 = the header copied; state 2 = up to the data,
the 16-byte stash 0x1f3d8 ([0x1e608] bytes) completed and uploaded as its own entry, the chunk's 16-byte multiple
uploaded by 0x99fc (first piece: SPU RAM by 0xfc84 (flag 4) or 0x10044 (unless flag 0x10), the header relocated
(+0x1c / +0x20 (/ +0x24 for 'SBv2') += bank, +8 |= 1); a sound-DMA channel 0xae34 (DelayThread(0x80e8) while both
are busy), PollSema drain of [0x1e58c], sceSdSetTransIntrHandler(ch, 0x789c, 0), sceSdVoiceTrans(ch, 0, src, spu +
offset, size)) and 0x9dd8(1) = WaitSema [0x1e58c] in the thread; all data in: 0x8208 for a bank without data, 0x9e28
(the tables relocated by the bank / its SPU address, the bank appended to [0x1e5f8] ('SBv2') or [0x1e5fc]), the bank
returned. **0x789c** (the transfer-done handler the native LIBSD calls after the transfer) is native too: [0x1e584]
= ch + 1 -> 0xaefc (channel free, SignalSema of the stream loader when a refill is queued), iSignalSema [0x1e58c].
IRX code only on paths the game has not shown: an entry in another state / version (the whole entry as an IRX tail
call), the error report 0x2018 and the free hook 0x3a40 (error paths), 0xfc84 / 0x10044 while another thread holds
989snd's SPU lock, the abort #129(0) and 0x4330 (after an error), #15 when a reference is missing.
- Switches: `GOW_NATIVE_SMPD_LOADER=0` (the IRX thread), `GOW_NATIVE_SND129=0` (the native thread calls #129 as IRX
  code: the parser's oracle), `GOW_NATIVE_SND_XFERDONE=0` (the IRX handler 0x789c). Check: `GOW_SMPD_LOADER_LOG=1`
  prints one line per bank (slot, bank address, chunks, header size and FNV hash of the whole bank header, its SPU RAM and hash,
  the context flags); `PS2X_IOP_NATIVE_STATS=1` the counters (`[smpd-loader]`).
- Verification (PC, ext gow2-iop 2a5a21c): sndgp 130 s, native vs `GOW_NATIVE_SND129=0`: the same 6 banks (141 / 1 /
  13 / 38 / 6 / 46 chunks; 243 uploads, 0 channel waits, no IRX call) with equal hashes of the whole bank header and
  of its SPU RAM; the compiled entries 0x83bc / 0x88ac / 0x8974 / 0x9df4 / 0x9f58 / 0x789c are gone. sndgp 195 s pair
  (`port/iopn19/runs/p1_*`, shadow = all IRX): shadows 0 mismatches, native `interpreted=0`, `missing_audible=0`, no 989
  ERROR, trace compare 99.56 % / 4.22 % (baseline 98.58 % / 7.27 %), effect check ok.

**The tick thread and the two timer handlers (gow2-iopn19, ext gow2-iop `iop_native_snd989_tick.cpp`)**: 989snd's
tick thread **0x7810** (loop { SleepThread; the tick 0x108c4; SignalSema [0x1e554] }) as a native IOP thread that
sleeps through the kernel and calls the tick through the dispatcher (jump to 0x108c4 with `$ra` = the entry: the
tick's override serves it, the compiled tick only when the override declines); its alarm **0x7844(arg)** ([0x1e580] >
0 -> [0x1e580] = 2, 0; else iWakeupThread([[arg]]) and arg[1], the next interval); SMPD's hardware timer handler
**0xf50** (iSignalSema [0x97b0] for the CD thread, [0x8b38] the next compare). Switches `GOW_NATIVE_SND_TICKTHREAD=0`,
`GOW_NATIVE_SND_ALARM=0`, `GOW_NATIVE_SMPD_ALARM=0`. Per 5 s of gameplay the compiled IRX code entered falls from
~97 k to ~54 k instructions (989NOMID) and ~10 k to ~6.3 k (SMPD); the banks load the same. In the same file
989snd's **RPC function 0x1878(cmd, buf)** (server 0x123456: [0x1dea0] = [0x1de9c] + 4, the command's wrapper
[0x1dea8 + 4 cmd](buf), the reply word [[0x1dea0] + 4] = -1, returns [0x1de9c]): the handler enters the wrapper (its
native override for the served commands) with `$ra` = 989snd + 0x1d35c (the first address after 989snd's text,
registered to the same handler, as SMPD's 0x7f00 for the boot steps), which then finishes the function and returns to
the caller's `$ra` (a per-thread stack of {ra, sp}). `GOW_NATIVE_SND_RPC=0`: the IRX function. Its compiled entries
0x1878 / 0x18bc (1.9 M per 195 s, the most frequent ones) are gone.
Verification (PC, ext gow2-iop 8d0a5de): sndgp 195 s pairs (shadow = all IRX) `p2_*` (tick thread + alarms) and
`p3_*` (+ the RPC function): shadows 0 mismatches, native `interpreted=0`, `missing_audible=0` everywhere, effect
check ok, trace compare p2 99.93 % / 3.26 % (its sound-heavy segments aligned less: 5776 LIBSD calls compared), p3
99.32 % / 5.76 % (baseline 98.58 % / 7.27 %); `989 ERROR 55` once in p2's shadow (IRX) run only; the banks equal.

**989snd's stream system threads (gow2-iopn20, ext gow2-iop `iop_native_snd989_stream.cpp`)**: the four threads 989snd
#48 creates run its stream system (the EE / plugin / CD streams: 0x13ae8 the request thread, 0x1573c the CD / EE
fill thread, 0x16c9c the loader, 0x170e8 the voice-transfer thread). Coverage (`PS2X_IOP_COVER=<file>`, an
oracle-only diagnostic: compiled IRX code off, the interpreter's per-PC counts appended per stats window; 17 gameplay
windows of sndgp) showed them as nearly all of the IRX code still running: 989NOMID ~52 k instructions per 5 s
(0x13ae8 + 0x1486c ~9 k, 0x15020 / 0x15158 (the EE stream fill through the plugin callbacks, SMPD 0x1db8 / 0x536c)
~12 k, 0x1573c ~6.5 k, 0x16c9c + 0x16fe4 ~7 k, 0x170e8 + 0x174ec ~9 k, 989snd's lock 0x105c0 / 0x10744 ~3.4 k,
0x178e8's voice set-up ~4 k), SMPD ~6.2 k (0x1db8, 0x4d3c, 0x5314 .. 0x5580: the plugin side).
Native now:
- **0x170e8**, the voice-transfer thread: loop { [0x1e5ac] == 0 && [0x1e5b0] == 0 -> WaitSema [0x1e5b4]; a channel's
  done flag -> cleared, **0x174ec(ch)**; [0x1efc4] (a queued request) -> SignalSema [0x1efe4] }. 0x174ec: the
  channel's request [0x1efd4 + 4 ch] keeps its flags & 0xf00; a stream not stopped: flags 4 / 0x1000 -> +0x16 |= 8 and
  0x178e8(.., 1) (the stream end: IRX code); else (not flag 1) the next buffer's start address to each voice of the
  stream (sceSdSetAddr SSA twice per voice, list +0xc8; flag 0x100 picks the buffer half); a stream still playing goes
  back into the read queue (**0x18308**: [0x1efbc] / [0x1efc0], link +0xc); +0x14 -> stream |= 0x40; then the slot = 0,
  SignalSema [0x1efe4] and [0x1efe0]. IRX code only on rare paths (0x2018 error report, 0x171c0 IOP-RAM stream copy,
  0x178e8, 0x18308 when the request is already queued), entered with `$ra` = 989snd + 0x1d360 (past the text; its
  override resumes the thread). `GOW_NATIVE_SND_XFERTHREAD=0`; `GOW_SND_XFER_LOG=1` logs each transfer.
- **0x16c9c**, the stream loader thread: waits on [0x1efe4] unless the queue [0x1efc4] has a request and a channel
  (status [0x1e5a4 + 4 ch] <= 0, no request) is free; per free channel: status 2, the first queued request whose stream
  is not stopped becomes the channel's ([0x1efc8] = 0 when the queue empties; none -> status -3), then
  sceSdSetTransIntrHandler(ch, 0x7974, 0) and **0x16fe4(ch)** = sceSdVoiceTrans(ch, 0, +4, +8, [strm + 0xc] / 2, times
  [[strm + 0xd0] + 0x34] for flag 0x100). `GOW_NATIVE_SND_LOADTHREAD=0`; resume address 989snd + 0x1d364.
- **0x7974(ch)**, the transfer's interrupt handler: status -1, the done flag [0x1e5ac + 4 ch] = 1, iSignalSema
  [0x1e5b4]. `GOW_NATIVE_SND_XFERINTR=0`.
CpuSuspendIntr / CpuResumeIntr of the IRX code are not called (the native code runs without interruption); cycles =
the IRX code's instructions as with interrupts enabled (+1 per import stub).
Per 5 s of gameplay the compiled 989NOMID code entered falls from ~55 k to ~36 k instructions (SMPD unchanged ~6.2 k).
Verification (PC, ext gow2-iop 9487861): sndgp 195 s pair `x3_*` (shadow = all IRX): shadows 0 mismatches, native
`interpreted=0`, `missing_audible=0`, effect check ok, trace compare 99.47 % / 4.35 % (baseline 98.58 % / 7.27 %), no
989 ERROR; the voice-transfer thread served ~1500 transfers per 195 s (~100 IRX calls, all 0x178e8). One earlier pair
(x1, only 0x170e8 native, both runs in parallel at 36 / 51 fps) had `989 ERROR 55` twice and an EE-stream error 125
(0x15304: the plugin source returned -999) in the native run, after which the stream system stopped; not reproduced
in x2 / x3: watch it (the known intermittent ERROR 55).

**989snd's stream request thread (gow2-iopn21, ext gow2-iop `iop_native_snd989_request.cpp`)**: the thread that fills
the stream requests' IOP buffers, with SMPD's plugin read callback, native.
- **0x13ae8**: loop { a current request [0x1efcc], or nothing to do ([0x1efd0] == 0, no queued request [0x1efbc], no
  CD job [0x1ef8c] / [0x1efe8]) -> WaitSema [0x1efe0] (its result != 0 -> 0x2018(0x38)); [0x1ef98] && ![0x1efd0] ->
  0x16c24; no current request: the first queued one whose stream is not stopped becomes current (head [0x1efbc], link
  +0xc, tail [0x1efc0]; stream +0 & 0x21 -> dropped), then **0x1486c(0)**; else [0x1ef8c] -> [0x1efd0] = 1, 0x144d4;
  [0x1efe8] -> cdvdman:10, SignalSema [0x1eff0]; a current request left -> wait again; [0x1efdc] -> thbase:25 }.
- **0x1486c**: the request's size (+0 & 0x10: 0x800 / 0x1000 by +0x8c; else half the stream buffer rounded down to
  2 KB, limited by the stream's remaining +0xac (then +0x14 = 1, stream |= 0x20)) and blocks; by the stream flags 0x800
  -> 0x14a58, 0x2000 -> 0x14eec, 0x1c000 -> **0x15158**, else 0x1554c. 0x15158: **0x15020(stream, size, 1)** (under
  989snd's lock 0x5c (0x105c0 / 0x10744) the plugin's read callback +0x10 = SMPD **0x1db8**), the copy from the
  stream's ring (+0x9c base, +0x98 size, +0xa0 read position) to the request buffer +4 (sysclib:12), stream +0xa0 /
  +0xa4, 0x15020(stream, copied, 0) (plugin +8 / +0xc, SignalSema plugin +0x18 = SMPD's reader), +0x84 += blocks,
  SignalSema [0x1e590]. A callback error (999 = SMPD's OUT OF DATA, -1 no stream) -> 0x2018(0x7d) and the stream
  stopped (+0x16 |= 4): that is `989 ERROR 125 3e7`.
- SMPD **0x1db8**(plugin, -, len): the SMPD stream with +0x30 == plugin (0x54d8 over 0x4d3c(0..5), +0x74 != 0), under
  SMPD's lock (0x5314 / 0x53d8, name 0x82a8): consumed = (+0x38 - +8 + len) - +0x28 (+ +0xc when negative); more than
  the buffered +0x2c -> "STREAMER ERROR OUT OF DATA %s" (stdio:4), 999; else +0x2c -= it, +0x24 += it, +0x28 =
  (+0x38 - +8 + len) % (+0x74 << 16), 0.
- Native only on the usual path, decided before any store: stream flags 0x10000 without 0x800 / 0x2000 / 0xc000,
  +0x88 != -1, the plugin's read callback = SMPD 0x1db8 (or none), no plugin +0x14 callback, 989snd's and SMPD's
  locks free or held by the thread (so their WaitSema never blocks); else the whole 0x1486c runs as IRX code. The
  cold calls (0x2018, 0x16c24, 0x144d4, the cdvdman:10 / thbase:25 stubs, the IRX 0x1486c) are IRX calls with `$ra`
  = 989snd + 0x1d368 (past the text; its override resumes the thread). `GOW_NATIVE_SND_REQTHREAD=0`: the IRX thread.
  Stats line `[snd989-req]` (fills native, 0x1486c as IRX code, IRX calls, out of data, imports missing).
- Verification (PC, ext gow2-iop 9d4dc60): pair p1 (shadow = all IRX): shadows 0 mismatches, native `interpreted=0`,
  `missing_audible=0`, effect check ok, trace 99.35 % / 6.04 % (baseline 98.58 % / 7.27 %); 967 fills native per
  2000 calls, 0 as IRX code. Per 5 s of gameplay the compiled 989NOMID code falls from ~36 k to ~8-15 k instructions,
  SMPD's from ~6.3 k to ~0.1-1.1 k.

**989snd's fill-done thread 0x1573c (gow2-iopn22, ext gow2-iop `iop_native_snd989_fillthread.cpp`)**: the thread that
finishes a stream request once the request thread's fill 0x15158 has put its data in the request's buffer (iopn20 /
iopn21 called it "the CD / EE fill thread").
- Loop (top 0x15778): WaitSema [0x1e590] (signalled by 0x15158); no CD job [0x1efd0] and no current request [0x1efcc]
  -> straight to the end; else [0x1ef6c] = [0x1ee88] (0x10ca0), the CD job / drive error paths (cdvdman:11 / 8,
  [0x1e594], reports 0x40 / 0x41 / 0x42 through [0x1ef9c] / [0x1efa0]), then the current request (+0x10 = its stream):
  stream +0 & 1 or stopped -> dropped (stopped bit 4 of [stream +0xd0] + 0x16). Request +0 & 0x10 = a header read:
  the VAG header at [+4] + stream +0x8c ("VAGp", big-endian fields) -> stream +0xb8 the rate, +8 its pitch
  (rate << 12 * 0x057619f1 >> 42), +0xb0 / +0xac / +0xa8 the data size (28 samples per 16 bytes) and end (-1 with
  stream +0 & 0x40000), the two requests' states +0x10 (9 / 0xd / 0x80d / 0x29) and +0x3c (1 / 5), +4..+7 the
  channel volume; the second request +0x3c queued for its first block (0x18308, the read queue [0x1efbc] / [0x1efc0])
  when the data is longer than half the buffer; then the next read dispatched (0x1486c(0), IRX). Otherwise a data
  block: its ADPCM loop flags (0x1805c(buf, len, last, end): bytes +1 / +0x11 / len - 0xf / len - 0x1f; len 0x10 /
  0x20 special cases with sysclib 13 / 14) - for request +0 & 0x100 on every voice buffer of the stream chain +0xc8
  (+0x14 -> +0x28 of the request, or of its +0x2c twin), else in the request's own buffer (+4, size +0x18, last
  +0x14); then request +0 |= 0x80: & 1 -> the transfer queue append 0x1826c ([0x1efc4] head / [0x1efc8] tail, link
  +0xc) and SignalSema [0x1efe4] (the loader thread 0x16c9c); & 0x40 -> 0x178e8(stream, 1). The current request is
  cleared, SignalSema [0x1efe0] (the request thread), thbase:25 for [0x1efdc] when nothing else is pending.
- Native: an override at the loop top 0x15778 (new stub `989nomid_irx 15778` in tools/iop/native_overrides.txt: the iopn
  files must be regenerated in every tree that builds it, `python -I tools/iop/iopn_gen.py port/iop_mods
  <ext>/ps2xIOP/src/native`); the IRX prologue falls into it. Each iteration is decided right after its WaitSema,
  before any store: a CD job, a drive error ([0x1e594] == 1, [0x1ef9c] != 0), a stream without the flags 0x3f800, a
  header that is not "VAGp", a stream with a second channel +0xc8, the twin request already queued, a data block with
  request +0 & 0x400 / 0x800 or +0x14 with stream +0 & 0x400 -> that iteration runs as IRX code from 0x157a0 (`s7` from
  the code's own lui at 0x15744, `v0` = 0) and comes back at 0x15778. 0x1486c, 0x178e8 and the thbase:25 stub are
  IRX calls with `$ra` = 989snd + 0x1d36c. A block waits at 0x15778 ($ra = 0x15778: the woken thread re-enters with
  the count). No CpuSuspendIntr: the native code runs without interruption (the interrupts-off invariant holds).
  `GOW_NATIVE_SND_FILLTHREAD=0`: the IRX thread. Stats line `[snd989-fill]` every 500 calls.
- Note for the listings: `tools/iop/irxlist.py` resolves `lui` / `ori` pairs in address order, so a `lui` in a
  branch delay slot can be shown with a later `lui`'s value (0x15880 shows `=2f800`, the mask is 0x3f800).
- Verification (PC, ext gow2-iop 938215f's code, pair q2: shadow = all IRX + 3 native runs, 195 s sndgp): shadows 0
  mismatches, native `interpreted=0` in all windows, `missing_audible=0`, effect check ok, trace 99.44 % / 6.07 %
  (iopn21: 99.35 % / 6.04 % and 99.30 % / 4.75 %), no 989 ERROR / OUT OF DATA, `preempted_off=0`. Metric (compiled
  989NOMID instructions per 5 s of gameplay): ~8-15 k -> **~0.8-4.8 k** (mostly ~2.4-4 k).

**989snd's stream voice set-up 0x178e8 and SMPD's CD callback 0x5540 (gow2-iopn23, ext gow2-iop 623db93 / 7f0af12)**:
- 0x178e8(stream, all) starts the voice of a stream, and with all != 0 the voices of the rest of its chain (+0xc8),
  all under CpuSuspendIntr. A stream without a voice (+0x7c == -1) gets +0 |= 0x80 and the function ends. Otherwise:
  the voice record 0x26028 + 56 * voice gets volumes 0, +0x1b = channel +0x17 and +0xc = the channel; [0x1f008]++. On
  the first stream, a channel with +0x16 & 0x10 takes +0xc4 / +0xc6 as its volume / pan. Then 0x1bfa0 (the voice
  volumes), and +0 |= 0x200 for a short stream (+0xc / 2 < +0xa8 without +0x10 & 0x800). The LIBSD calls follow:
  VOLL / VOLR (0x1c68c, 0 for +0 & 0x10), VMIXL / VMIXR on, PITCH (0x19724 of the channel's +0x14 and +8, 0 for
  +0 & 0x10), LSAX 0x5000, SSA = +0x18 + +0x8c (+ 0x30 without +0x10 & 0x100, stored at +0xbc), ADSR 0x88ff / 0x9fc6.
  Last come +0 |= 4, the pending key-on bit 0x1f1d0 and the VMIXEL bit 0x1f1c8 (= +0 & 0x100). Callers: the
  voice-transfer thread's 0x174ec (0x1761c), the fill-done thread's & 0x40 path (0x16954), and 0x13078.
- Native: `Engine::streamVoiceStart` (iop_native_snd989_set.cpp) builds on the Engine's voiceVolumes / curve /
  bendPitch. It computes without side effects (stores and LIBSD calls go to `out`). The override sits at the entry
  (`kVoiceStart` in iop_native_snd989.cpp), with the new stub `989nomid_irx 178e8 ... since=623db93`. The native
  threads' IRX calls reach it through the dispatcher. Not served: the stereo path 0x17b54 .. 0x17d70 / 0x17f84 (the
  first stream's channel +0x38 != -1, a second voice; never on the PC), which runs the IRX function. v0 is 0 (the
  callers ignore it). Cycles: its instructions, 1 per kernel import, 2 per LIBSD call. These match the IRX code
  exactly: the shadow check `vstart` reported 107 calls / 0 mismatches, cycles compared. `GOW_NATIVE_SND_VOICESTART=0`
  runs the IRX code.
- 0x5540, SMPD's sceCdCallback: sceCdGetError (cdvdman 8), and error 0x31 sets [0xa19c] = 2. It runs as a native
  override (`smpdCdCallback`, iop_native_snd989_tick.cpp, in the SMPD override table; entered by dispatch, so it
  needs no stub). `GOW_NATIVE_SMPD_CDCB=0` runs the IRX function.
- Verification (PC, pair v1: shadow = all IRX + 3 native runs, 195 s sndgp): shadows 0 mismatches (vstart 107/0),
  native `interpreted=0` in all windows, `missing_audible=0`, no 989 ERROR / OUT OF DATA, `preempted_off=0`, trace
  99.65 % / 4.22 % (iopn22 q2: 99.44 % / 6.07 %). Metric (compiled IRX instructions per 5 s of gameplay): 989NOMID
  ~0.8-4.8 k -> **~0.3-2.4 k** (mostly ~0.8-1.3 k), SMPD ~0.1-1.1 k -> **0**. What remains compiled is entered at
  0x1486c / 0x149c0 / 0x151fc / 0x152b8 / 0x15518, the request dispatcher 0x1486c and the fill 0x15158 / 0x15020
  reached as IRX calls: the fill-done thread's header path (0x15b70) calls 0x1486c(0) as IRX code (the request
  thread's native 0x1486c / 0x15158 / 0x15020, iop_native_snd989_request.cpp, is not used there yet).

**0x1486c(0) from the fill-done thread (gow2-iopn24, ext gow2-iop ceab843)**: the header path's call at 0x15eb0 now
runs the request thread's native dispatcher (`snd989Dispatch1486c`, iop_native_snd989_request.cpp) instead of an IRX
call. The dispatcher's error paths (0x2018(0x7d) from 0x15020 / 0x15158 when the plugin read returns != 0) resume
into the request thread's loop (`Rs::ReportedA / B`), so for any other caller it declines before any store: the usual
path (`dispatchNative`) and `readMayFail()` false. `readMayFail()` is a read-only copy of the size computation
(0x14888 .. 0x149f0, 0x15158's `blocks << 11` for +0 & 0x100) and SMPD 0x1db8's checks (no stream with that plugin:
-1; more consumed than buffered: 999, OUT OF DATA). A declined call is the IRX call as before; a native dispatch that
still wanted an IRX call would be a bug and stops the program (`[snd989-req] BUG`). The fill-done thread is the
lock owner (`me`) for 989snd's / SMPD's locks while it dispatches. `GOW_NATIVE_SND_FILL1486C=0` = the IRX call.
`[snd989-fill] ... 0x1486c native <n>` counts it (PS2X_IOP_NATIVE_STATS); PC pair w1 (195 s): every header (108 / 108)
native, shadows 0 mismatches, `interpreted=0`, `missing_audible=0`, no 989 ERROR, effect check ok, trace 4.83 %
differing (range of earlier pairs 2.5-6.1 %).

**989snd's and SMPD's module starts, the RPC server threads (gow2-iopn25, ext gow2-iop 54c0737,
`iop_native_snd989_boot.cpp`, `smpdModuleStart` in `iop_native_smpd_boot.cpp`)**: the code the loader runs once per
boot, outside a thread (`callFunction` of the module entry), in place with `callImport` and the IRX frames:
- **989snd 0x1ad4** (the entry): the options 0x1d14 (strncmp against five prefixes, 0x1e28 = strtol: [0x1de7c] tick /
  [0x1de80] RPC / [0x1de84] stream priority, [0x1de94], [0x1e5b8]; else error 7), 0x705c (RegisterLibraryEntries once),
  the banner 0x1eb8 (18 printfs, the fifth argument on the stack), sceSifCheckInit / sceSifInit / sceSifInitRpc, then
  for [0x1de94] != 0 the receive buffer AllocSysMemory(0, 0x1000) -> [0x1de98] filled with 0xab (this loop was 20 k of
  the ~50 k boot-only IRX instructions), the reply buffer 0x420 -> [0x1de9c] / [0x1dea0], two semaphores {0, -, 0, 1}
  -> [0x1de8c] / [0x1de90] (the second signalled), the threads 0x18e0 (stack 0x1000, priority [0x1de80]) and 0x1a60
  (0x800, + 1) created and started. The error report 0x2018 is native as its printf (the client callback [0x1e054] is
  not set yet at the start).
- **989snd 0x18e0 / 0x1a60** (the two RPC server threads: 0x123456 -> 0x1878 with the buffer [0x1de98], 0x123457 ->
  0x1964 with 0x1f1f8): [[0x1de9c]] = -1 (main only), sceSifInitRpc, sceSifSetRpcQueue(q, GetThreadId()),
  sceSifRegisterRpc (stack arguments at the frame), sceSifRpcLoop (the HLE puts the thread to sleep; the RPC service
  calls the server function itself); a woken thread returns 0. The loader server function 0x1964 (commands 2 = bank
  load 0x80f0, 3 0x9624, 0x57 0x96b4, 0x59 0x977c, 0x6a 0x83bc) is **never called by GoW II** (not in any coverage;
  SMPD loads the banks) and is still IRX code.
- **SMPD 0x3648** (its entry): 0x3b3c (SMPD's memory: AllocSysMemory(1, 0x10d914) and the pools 0x4000 / 0x14d00 /
  0x22700 through the native 0x3c5c), the static constructors 0x7a64 (none; declined if [0x8f30] != 0), the argument
  printfs, the path list argv[1] copied and split by strtok into [0x8c68 .. 0x8c74], then 989snd's exports #100 (the
  error callback [0x1e054] = 0x3604), #93 (the plugin descriptor 0x8bcc appended to [0x1dea4]; declined if its id is
  already there: error 1) and #97 (the hooks [0x1e5ec] / [0x1e5f0]) as stores.
- Switches: `GOW_NATIVE_SND_START=0`, `GOW_NATIVE_SND_RPCTHREADS=0`, `GOW_NATIVE_SMPD_START=0` (the IRX code).
- Verification (PC, `PS2X_IOP_START_DUMP=<prefix>`: the whole IOP RAM after each module start): native vs IRX equal
  except the call stack's saved registers / dead frame words (0x1ffe68-0x1ffedf); `PS2X_IOP_TRACE` the same import
  calls with the same arguments (thread / semaphore ids, buffers, stack blocks), apart from registers the callee
  ignores and the IRX's three export calls (stores here). ERROR-55 soak: see status.md gow2-iopn25.
- **Diagnostic `PS2X_IOP_ENTRYLOG=<file>`** (with `PS2X_IOP_NATIVE_STATS=1`): per stats window, every entry into
  compiled IRX code as `module+offset ra=module+offset t<thread> count`: the call graph of what is still IRX code
  (an entry after an import stub returns is the continuation of the function that called it).
- Still IRX code at boot (entry log of 54c0737, sndgp; cmd 0x00 is native since gow2-iopn27: "989snd's cmd 0x00 init" below): cmd 0x00 (0x310 -> 0x72a8, the init: 0xfae4 989snd's lock
  semaphore + the 129 SPU RAM allocation slots + 0xfec4(0x5040, 0x1fafbf), 0x79d8 (the transfer semaphore
  [0x1e58c], the hooks [0x1e5ec] / [0x1e5f0] = 0xac18 / 0xade4, memset 0x1f398), 0x1982c (48 voices: 0x1b82c each,
  the group voice ranges 0x1f038, semaphore [0x1f020]), 0xe4dc (effects), 0x1ba1c, LIBSD 4 / 5 x10 / 11 x3 (flags bit
  2 skips them), 0x7808 (returns 240 = the tick rate), 0x74e4 (the tick semaphores / thread 0x7810 / alarm), 0x1bba8(0),
  0x1ba6c(i, 0x400) for the 16 groups (0x1c740 per group: ~12.8 k instructions; the Engine's `groupLevel` already
  serves 0x1ba6c for cmd 0x09)); cmd 0x68's wrapper 0x1410 -> 0x250 (SMPD's boot 0x3050 is native, the 989snd glue
  around it is not); cmds 0x3b (0xffc -> 0xafb8: 0xae34 / 0xb3dc .. 0xb404, SMPD 0x381c), 0x3e (0x1084 -> 0xb878:
  0xba2c .. 0xbdf0), 0x3c (0x1044 -> 0xb64c / 0x1b9b8 / 0x1ba08, SMPD 0x3a40); and **the fill-done thread's
  declined iterations** at boot (thread 7: `[snd989-fill] ... 4 as IRX code; IRX calls 6`: 0x157a0 -> 0x15094 /
  0x150c4 / 0x152b8 / 0x15518 / 0x16050 / 0x163d4 / 0x18320 / 0x193e4 / 0x19ea4 .., SMPD 0x5314 .. 0x536c / 0x1db8 /
  0x1df8), which the coverage's 0x1486c / 0x15020 / 0x15158 / 0x1554c boot ranges are.

**Stream supply event log (`GOW_SND_EVLOG=1`, diagnostic, `iop_native_sndlog.h`)**: a ring of the last 8192 stream
events with the IOP clock: `T` the tick's channel step (channel, voice NAX, half, tick), `H` / `h` a half change
(refill queued / suppressed within 10 ticks), `Q` the refill record appended to the loader queue [0x1efc4], `l` the
loader thread entered (state, channel status 0 / 1, queue head), `L` a voice transfer started (channel, record, SPU
address, size), `I` its interrupt, `X` 0x174ec (record, flags, +0x14), `F` a request fill, `R` SMPD 0x1db8 (stream,
consumed, buffered, result), `C` / `c` an SMPD reader chunk read / failed, `W` the reader idle, `S` the sound-DMA
channels' status / slots / queue head on change (per tick), `K` / `k` a KON / KOFF write to the sound engine (core,
voice mask), `V` a channel's first step (channel, voice id, NAX, +0), `D` a fill-done iteration handed to the IRX code
(CD job, request, its +0, its stream's +0), `A` a transfer-queue append. Dumped to stderr (`[snd-ev]`, last 4000
events, up to 4 times) at 989 errors 0x36 / 0x37 (the native channel step's error paths) and at SMPD's OUT OF DATA;
`GOW_SND_EVDUMP_AT=<IOP cycles>` dumps the last 6000 once the IOP clock passes it (a reference log of a clean run).
With `PS2X_IOP_NATIVE_STATS=1` also: `[snd989-fill] IRX iteration n: ...` (why an iteration ran as IRX code: header
word, +0xc8, the queued second request), `[snd989-chan]` refill suppressions / positions in neither half,
`[snd989-tick]` the IOP time between ticks (late ticks, every 5000 ticks the count at the IOP clock), `[IOP:native]
long call` (one native call > 100 k cycles).

**`989 ERROR 54` / `55` at the New Game load (found and fixed by gow2-iopn26)**: a native-code ordering bug in
989snd's Engine (`iop_native_snd989_set.cpp`), not the IRX, not the emulator's timing. The Engine computes a call's
effects as a transaction: its LIBSD writes (`out.sd`) reach the sound engine only after the call, while its reads
(`sdGet`: NAX, ENVX) go to the sound engine at once. The tick (0x108c4) runs one sub-tick per pending tick ([0x1f024]:
a tick that found 989snd's lock busy only counts up), each one = the sound list (the stream channel steps 0x1324c read
NAX) then the key-off / key-on flush (KON). When a tick runs two sub-ticks just as a new stream's voices are keyed on
(the New Game load's two VPK streams, 84000003 / 84010003: 0x178e8 sets the pending KON bits, the stream becomes
"playing"), sub-tick 1 queues the KON and sub-tick 2's first channel step reads the voices' NAX: in the IRX code (KON
acts at once) that is SSA | 1, here the old voice's position (e.g. 0x1158e in half 1 / 0x5c24 deep in half 0). The step
stored that stale half and position (+0x68 / +0x6c); one tick later the real position looked like a half change right
after a refill request (refill suppressed up to the 10-tick window: 9 suppressions = error 0x36 = `989 ERROR 54`) or
like a position going back within the same half (error 0x37 = `989 ERROR 55`). The stream stops (0x135b4), the game
restarts it (the 5th "IRX iteration" of the fill-done thread iopn25 saw is that restart's header, a consequence).
Rare on the PC (whether the tick before the key-on found the lock busy: 0-10 % of runs depending on the build and host
load; iopn25's 3 / 45 have its signature: the same error codes at the load, the restart's extra IRX iteration),
deterministic once the double sub-tick happens.
Fix: `Engine::keyedOnHere`: a NAX / ENVX read of a voice that a KON queued in the same call keys on returns what the
sound engine gives right after `keyOn` (NAX = ((SSA & ~7) | 1) in halfwords, SSA from a write queued before that KON
or the engine's register; ENVX 0), i.e. what the IRX code reads. `GOW_SND_KON_OVERLAY=0` = the old reads (diagnostic).
Proof: `GOW_SND_TEST_SUBTICK2=1` (test only: a tick with key-ons pending runs one sub-tick more) reproduces it in every
run: overlay off -> `989 ERROR 54 84010003` + `55 84000003` (and the restarted streams' 55s), overlay on -> 0 errors;
the detector (`[snd989] NAX of voice .. read after this call's key-on`) never fires in a normal run without the double
sub-tick. Soak (ext gow2-iop 0f390a8, port/iopn26/final.sh, 10 rounds x 3 parallel x 150 s sndgp): **30 runs, 0 989
ERROR / OUT OF DATA**, `interpreted=0`, `missing_audible=0`, `preempted_off=0`; one of them (q8_3) hit the double
sub-tick naturally at the load (the detector fired for voices 2245 / 2247 = 8b478's pair) and played on without an
error or a restart. Control (same binary, forced double sub-tick, 75 s): overlay off 3 / 3 runs with 5-6 errors
(`54 84010003`, `55 84000003` ...), overlay on 0 / 3.
Found on the way, not changed (opt-in experiment `GOW_IOP_TIMER_CATCHUP=1`, iop_timrman.cpp): the EE's synchronous
989snd RPC calls (0x1878, run on the EE thread outside the IOP scheduler, 0.6-1 M cycles each at the load) delay the
timrman alarms, and the timer restarts at the late service, so 4-6 of the 240 Hz ticks are lost 7 times at the New
Game load. Catching the periods up keeps the tick count on the IOP clock (5000 ticks = 768 000 000 cycles exactly) but
is not needed for the errors above. The native IOP kernel that replaces the HLE must serve the EE's RPC calls in the
server thread (preemptible by the tick) or keep hardware timer periods, not drop them.

**Stream underruns: `989 ERROR 55` / the stream system stopping (found by gow2-iopn21)**: an emulator bug, not the
game and not the native supply code. The event log of a PC hit (p6_n3, `989 ERROR 55 84000003` and `84010003` at
t = 140 s) showed the loader queue with head [0x1efc4] = 0 but tail [0x1efc8] = 0x8b65c (a short one-shot stream's
record, already transferred): the tick's next refills were appended behind the stale tail into a dead list, the loader
never saw them, the voices looped their half (error 0x37 on both channels) and every stream stopped for the rest of
the session (music / voice lost; SMPD's OUT OF DATA / `989 ERROR 125` follow when an EE-fed stream is the one that
waits). How the tail went stale: 989snd's append 0x1826c (via 0x1573c) runs under CpuSuspendIntr: tail == 0 -> head
= rec ... tail = rec, rec +0xc = 0. Our IOP ran the transfer-done callback (0x7974, a `callGuestLater` guest
callback) and the alarms regardless of the interrupt enable, and the scheduler switched threads at the slice end: the
woken transfer thread / loader (higher priority) took the half-appended record (head -> 0, tail -> 0), then 0x1826c
finished with tail = rec. The real IOP cannot preempt a thread whose interrupts are off. The same race hits the IRX
threads (iopn14's d1, r3_irx, the console's IRX-thread fights); it is rare (~1 in 15 PC runs, more often with host
contention, which moves the slice ends).
Fix (ext gow2-iop, `iop_emulator.cpp`, `IopKernel::beginThread`): the interrupt enable (`IopMemory::interruptControl`,
set by CpuSuspendIntr / CpuResumeIntr / CpuDisableIntr / CpuEnableIntr) is part of the thread context (saved per thread
at each slice end, restored when it runs again; between threads the services run with it on). While the running
thread has it off, `runCpu` serves no DMA interrupt / guest callback and the scheduler gives the CPU back to the same
thread at the slice end without serving callbacks / alarms (cap: 256 slices, then the others run and `released`
counts it). `GOW_IOP_INTR_HOLD=0` = the old behaviour. `[IOP:native]` prints `intr_off held=<slice ends kept>
released=<cap hits> served_off=<callbacks served with interrupts off> preempted_off=<a thread left a slice with
interrupts off and another one ran next>` (cumulative; with the fix the last two stay 0).
Verification (PC, ext gow2-iop c58dca3): old mode `preempted_off` 1-2 per 195 s run, fixed 0; pair p9: shadows 0
mismatches, `interpreted=0`, `missing_audible=0`, effect check ok, trace 99.30 % / 4.75 %; 40 runs (8 rounds of 5 in
parallel, 4 native + 1 IRX shadow) + p9's 3: no `989 ERROR`, `released` 0 (before: ~3 hits in ~45 runs).
**Invariant for any IOP scheduler (the run loop today, the native IOP kernel once the HLE goes): a thread with
interrupts off is never preempted, and no interrupt handler, guest callback (transfer done, SIF DMA done) or alarm runs
until it turns them on again or blocks (a blocking call switches threads; the next thread runs with its own enable).**
989snd and SMPD rely on it for their request queues (0x1826c, 0x18308, the loader's take, SMPD's 0x2948).
The native threads (design "a": pieces cut at semaphore / delay imports, `waitSemaphoreInThread`) are not exposed to
this race: a piece runs in one handler call without interruption, the IRX code's CpuSuspendIntr sections are inside
one piece (989snd 0x16d94 .. 0x16e90 / 0x16ed0 .. 0x16fcc / 0x17084 .. 0x170c8 / 0x17638 .. 0x177b0, the request
thread's 0x13bf0 .. 0x13cdc; SMPD's sections are only in 0x2948 / 0x29a0 / 0x3850 .. / 0x5340, none in its reader or
CD thread), and their IRX calls (0x2018, 0x171c0, 0x178e8, 0x18308, 0x16c24, 0x144d4, 0x1486c; SMPD 0x1764, the +0x150
callback, 0x230, 0x2a10, 0x1534) are all made outside such a section, so an IRX callee keeps its own sections.


**Audio gaps (~0.45 s at boot, the load after New Game, the movie -> game cut; reported by gow2-nat2 on the
console)**: not caused by the native pad / card / LIBSD or 989snd code. On the PC the same gap appears at the New Game
load with **all IRX loaded** (run gp_o, previous session: `[audio-stats] missing=10789` in the 40-45 s window, fps
10.7) as with native modules (gp_n 10787, s6_nat 6279). Cause: the IOP, and with it the sound engine's sample clock,
advances only with EE guest cycles (EeScheduler -> `advanceIopEeCycles`); when the EE thread stalls in host work
(here: VU1 programs the native VU1 path does not know at that scene load - `[vu1nat-run] recompiled 349 runs 158 ms,
interp steps 1.79 M` in that window), no samples are produced for that time and the device underruns, although the
window's cycle total catches up later. Fixed by the audio clock (next section).

## Audio clock (agent gow2-iopn3, 2026-11-11)
The real IOP runs on its own clock, independent of the EE. Here IOP time came only from EE grants (1/8 of the EE's
guest cycles), so whenever the EE's guest clock fell behind the wall clock (a host stall at a scene load, or simply
inside a frame before the frame clock catches up) the sound tick, the stream refills and the mixer fell behind the
audio device: underruns = the gaps. Now the **audio output sets a floor under IOP time** (ext ps2_iop_thread.cpp /
.h, SoundEngine::requestedFrames):
- From the first audible sample on (the first non-zero mixed frame; before it the device only gets silence, and boot -
  module loads, RPC servers registering - keeps the EE-granted clock alone), the IOP cycles handed out are kept >=
  768 x (frames the device has asked for since then + `GOW_IOP_AUDIO_LEAD`, default 1536 = 32 ms).
- An EE grant below the floor is enlarged to it; while no batch is queued (the EE thread stalls in host work) the IOP
  thread itself runs up to the floor (it looks every 2 ms instead of sleeping until the next grant).
- Cycles beyond the EE's own grants are a credit: the EE's later grants (its frame clock replays a stall afterwards,
  up to GOW_FCLK_MAXLAG) are taken from it first, so IOP time = max(EE time / 8, audio time), no IOP time runs twice
  and the sound buffer does not overfill after a stall. The credit is capped at `GOW_IOP_AUDIO_CREDIT` ms (default
  250, the EE's replay bound): lag the EE never replays is forgiven, so the IOP is never held back longer than that.
- Inline IOP (`GOW_IOP_THREAD=0`, **the Switch default**): an "audio watchdog". The EE thread runs the IOP batches
  itself as before, but under the IOP lock the Exclusive scopes take (`PS2IopThread::runInline`, enlarged to the
  floor), and the IopRun thread only wakes every 2 ms to run the floor while the EE thread is blocked in host work
  (on the console the New Game load gap is the EE blocked in a GS flush, not VU1 work). No idle-batch deferral in this
  mode: a deferred batch can be flushed from any IOP entry, outside the accounting, and a first version that kept it
  pushed the IOP ~7 % ahead of the device (buffer overfull, playback at +5 %, 0.3 s blocks dropped).
- `GOW_IOP_AUDIO_LEAD=0` = the EE-only clock (the oracle), in both modes.
- `[IOP:thread]` (PS2X_IOP_NATIVE_STATS) prints `audio clock: thread <runs> <cycles>, grants <n> +<cycles>, absorbed,
  forgiven, credit`; `[audio-stats]` prints `missing_audible` (underrun frames after the first audible sample).
- Why the floor counts from the first audible sample: a first version counted from the device's first request (the
  device opens before the game loads 989snd); boot then ran on the audio clock with a large credit, the EE's later
  grants were absorbed, the EE called 989snd's RPC before 989snd's server had registered (the call went to the silent
  stub service) and the game stopped at `989 ERROR 86`. A level-based version (top up when the buffer is low) had the
  same problem and overshot (the level reacts late: queued batches and the async mixer).
- This is the IOP clock of step 2 below in its first form: with IRX code still running it is a floor under the EE
  grants; once no IRX code is left the floor becomes the only clock (the tick and stream refills called from the mixer
  thread, no grants).

**Verification (PC, sndgp 150 s, the same binary, `GOW_IOP_AUDIO_LEAD=0` as the A/B)**: New Game load window
`missing_audible` **0** (oracle clock 6257); every other window 0 in both; fps the same within run-to-run noise (load
11.9 / 12.1, gameplay 32-47 / 35-46); `interpreted=0`. In gameplay the floor supplies ~25-35 % of IOP time per window
(the EE falls behind inside a frame, the frame clock's catch-up is absorbed), credit 0 at the window ends.
Inline / watchdog (`GOW_IOP_THREAD=0`, A/B with `GOW_IOP_AUDIO_LEAD=0`): New Game load `missing_audible` **0** (plain
inline 5368), buffer level and playback rate as before (4500-6000 frames, rate <= 1.006), IOP ms per 5 s ~+10 %
(gameplay 162-212 vs 146-191: no idle deferral), fps unchanged (gameplay 37-47 vs 35-46).
**Console (update_def5, handheld, max clocks, test card copy, `console_snd2.sh` M / 1 / 2)**: `missing_audible` **0
in every window** of all three runs (movie -> game cut: update_nat2-era builds 17 919-17 983 frames, New Game load
14 078-16 377). The "boot gap" (22 000-23 000 frames in the first window) is the device running before the game's
first sound: `missing_audible` 0 there, nothing audible is lost. update_def4 (the audio clock on the IOP thread only)
still had both gaps: the Switch runs the IOP inline, hence the watchdog. Buffer level 5000-6000 frames, rate <= 1.004,
dropped 0. Cost: iop_ms per 5 s in the fight 733 (update_def4 596, update_snd1 651; no idle deferral + the lock);
fight 32.5 fps avg (29.6-40.4; update_def4 33.0, update_nat2 33.1).

## 989snd's cmd 0x00 init (agent gow2-iopn27, ext gow2-iop 86ea6d7 .. 3d4ecfe)
The first boot command the EE sends 989snd (once): the wrapper 0x310 (`[0x1e5f4]` = buf[0], #4 0x72a8(buf[1] = the
flags, 0 in GoW II)) is a native override (`snd989Init`, iop_native_snd989_boot.cpp; stub line `989nomid_irx 310
snd_cmd00_init since=86ea6d7` in tools/iop/native_overrides.txt). It does what 0x72a8 does, in order: the done flag
[0x1e564] (!= -1: return -1), the option words [0x1e574] / [0x1e578] / [0x1e57c]; 0xfae4 (989snd's lock semaphore
[0x1ee7c], owner / depth, the 129 SPU slots, the SPU table through 0xfec4(0x5040, 0x1fafbf)); 0x79d8 (the transfer
semaphore [0x1e58c], the hooks [0x1e5ec] / [0x1e5f0] = 0xac18 / 0xade4, memset of 0x1f398); 0x1982c (48 x 0x1b82c, the
voice lists, the group voice ranges 0x1f038, semaphore [0x1f020] created and signalled); 0xe4dc (the 64 effect records
at 0x1fc38 and 0x24538); 0x1ba1c; with flags bit 2 clear LIBSD sceSdInit(0), ten SetParams, three SetCoreAttrs; the
tick rate 240 ([0x1e56c], [0x1e568] = 4170); 0x74e4 (the tick semaphores [0x1e554] / [0x1f1a8], the tick thread
0x7810, the hard timer with handler 0x7844(0x1f1b0), the thread started); 0x1bba8(0); 0x1ba6c(g, 0x400) for g = 0 ..
14 and 16; [0x1ee8c] = 0.
- Imports go through `callImport` (CreateSema / SignalSema / CreateThread / StartThread / USec2SysClock / the four
  timrman calls / memset), with their parameter blocks on the guest stack where the IRX frames have them; LIBSD through
  `iopNativeLibsdImport` (its own cycles counted, as the import path does for the IRX code).
- Two pieces run in 989snd's Engine and are applied at once: 0xfec4 (`iopSnd989InitSpuFree`, the Engine's spuFree with
  the free lock) and the 16 group levels (`iopSnd989InitGroupLevels`, the Engine's groupLevel: ~14.8 k of the ~20.6 k
  cycles are these loops over the 48 voices).
- Switch: `GOW_NATIVE_SND_INIT=0` = the IRX code. `GOW_SND_INIT_LOG=1` prints the Engine pieces and the total.
- Check: `PS2X_IOP_CMD0_DUMP=<file>` (snd989RpcFn's resume) writes the whole IOP RAM when cmd 0x00 returns and prints
  the IOP cycles and the RPC thread's instructions (`iopThreadInstructions`, a per-thread counter of compiled IRX code
  and native calls). Native vs IRX (PC, 3d4ecfe): RAM equal except 35 bytes of dead stack (0x1ffe00 .. 0x1ffebb: the
  saved registers the native code does not store); IOP cycles 20625 vs 20627 (2 cycles not found yet: the import stubs
  or the Engine's lock imports; one-time, at the boot).

## cmd 0x68's glue around SMPD's boot, cmd 0x3c (agent gow2-iopn28, ext gow2-iop)
- **cmd 0x68's glue** (`cmd68Glue` / `snd989Cmd68Resume`, iop_native_snd989.cpp): at the boot, cmd 0x68 calls SMPD's
  boot 0x3050 through the wrapper 0x1410 -> 0x250 (plugin lookup 0x148, jalr fn[fn](size, &w3, 0, 0), reply word
  [[0x1dea0]] = v0). The Engine-served 0x68 path declines it (the boot has waits / imports), so the glue was IRX code
  (47 instructions + 15 after). Now: when 0x1410's native handler does not serve a call whose target is SMPD 0x3050
  (outside a thread, not in shadow mode), it builds the two frames (0x18 + 0x30, the fifth argument word 0), enters
  SMPD 0x3050 (native `smpdBoot`, which may itself still enter IRX steps) with $ra = 989snd + 0x1d370 (after
  989snd's text, registered to `snd989Cmd68Resume`), which stores the reply, restores sp / ra and returns to the RPC
  function's resume. Cycles: 47 + 8 per other plugin before, 15 after. `GOW_NATIVE_SND_CMD68_GLUE=0`: the IRX glue.
- **cmd 0x3c** (`snd989Cmd3c`, iop_native_snd989_boot.cpp; stub line `989nomid_irx 1044 snd_cmd3c_stop`): the stop of
  the external stream cmd 0x3b set up (0x1044 -> 0xb64c): 0xb730 (mode [0x1e63c] 3: 0x1b998 key-off marks for the
  voices [0x1e630] / [0x1e634]; other modes: core input off by LIBSD 5 / 6 / 18 under CpuSuspendIntr), 0xaefc for a
  channel 0 / 1, the IOP buffer through SMPD's free hook 0x3a40 (native in the same handler), the SPU block through
  the Engine's spuFree (computed first: a decline leaves no store), the two voices reset (0x1b82c), [0x1e614] = 0.
  `GOW_NATIVE_SND_CMD3C=0`: the IRX code.
- Check tool: `PS2X_IOP_CMD_DUMP=<cmd hex>:<prefix>` (the RPC function's resume): the whole IOP RAM after each of the
  first 8 calls of that command into `<prefix>_<n>.bin`, with the IOP cycles from the RPC entry
  (`[snd989-rpc] cmd 0x.. returned ... cycles=`); `port/iopn28/ramcmp.py a b` lists the differing ranges.
- Verification (PC, ext 196dd91): IOP cycles native = IRX (cmd 0x68 boot call 10028 = 10028, cmd 0x3c 1721 = 1721);
  IOP RAM after the boot 0x68: equal except 7 dead stack bytes (0x1ffea0 .. 0x1ffebb, the glue frames' saved
  registers); after 0x3c: every byte that differs from the IRX run outside the dead stack also differs between two
  IRX runs (tick-driven voice counters +0x1c, stream buffers: 0x3c runs at a different tick), except 2 high bytes of
  a stream-buffer word (0x8b340 / 0x8b414: ff vs fe, neighbours vary between IRX runs); effcheck.py ok.
- Still IRX code at the boot after this (entry log, thread 0): cmd 0x3b (0xffc -> 0xafb8: 0xae34 .. 0xae8c, 0xb050,
  0xb3dc .. 0xb404, the voice allocation 0x19abc .. 0x19ea4, 0xfae4's SPU allocation 0xfbb4 .. 0xfc74, SMPD 0x381c
  kind 6 (0x3858 / 0x3a18)) and cmd 0x3e (0x1084 -> 0xb878: mode 3 = voices, 0xba2c .. 0xbdf0 with the pan / volume
  helpers 0x1c3d8 / 0x1c68c, LIBSD 5 / 7 / 8 / 9, 0x1b930); thread 7 (the fill-done thread's boot iterations).

## cmds 0x3b / 0x3e, the external (movie) stream set-up and start (agent gow2-iopn29, ext gow2-iop b5fa691 .. 178ac3c)
GoW II sends each once at the boot (the movie audio: 0x3b, 0x3e, later 0x3c stops it), always in mode 3 (two SPU
voices fed from an SPU block; the other modes use the core input / sound DMA and stay IRX code: declined).
- **cmd 0x3b** (`snd989Cmd3b`, iop_native_snd989_boot.cpp; stub line `989nomid_irx ffc snd_cmd3b_ext_start`): the
  wrapper 0xffc -> 0xafb8(size, spuHalf, vol, a3, group, mode) (the six payload words). [0x1e614] (a buffer already
  set: error 0x70) and size & 3 (error 0x1e) checked; the IOP buffer through the allocator hook [0x1e5ec] = SMPD
  0x381c(size, 6, 0) (kind 6: the pool's first block [0x8c80], [0x8c84] = 1, under CpuSuspendIntr; native in the same
  handler) -> [0x1e614], [0x1e620] = size, [0x1e63c] = mode; the two voices (voice lock 0x19abc(1, 0x3a), 0x1a0b0(group,
  0x7f, 1) twice, 0x19c14: the Engine's voiceAlloc, new entry `iopSnd989ExtVoices`) -> [0x1e630] / [0x1e634];
  [0x1e61c] = spuHalf (0: size * 4), the SPU block 0xfc84([0x1e61c] * 2) (`iopSnd989SpuAlloc`) -> [0x1e618]; a sound-DMA
  channel 0xae34 ([0x1e5a4 + 4 ch] = 1, sceSdSetTransIntrHandler(ch, 0, 0)) -> [0x1e610], SetTransIntrHandler again
  under CpuSuspendIntr; [0x1e624] = vol * 127 >> 10, [0x1e62c] = group, [0x1e628] = a3, [0x1e648] = 0, 0xb5a4 (nothing
  in mode 3), 0x1f1b8 / 0x1f1ba = 0, [0x1e638] = 0; v0 = the buffer, also the reply word [[0x1dea0]]. Everything is
  checked / computed before the first store; declined: another mode, the error paths, the hook not SMPD's, both DMA
  channels busy (the IRX code's DelayThread(0xce4) loop), the voice / SPU lock held. `GOW_NATIVE_SND_CMD3B=0`: the IRX code.
- **cmd 0x3e** (`snd989Cmd3e`; stub line `989nomid_irx 1084 snd_cmd3e_ext_play`): the wrapper 0x1084 -> 0xb878(a0,
  a1, a2, rate, channels), mode 3: 0x1f1b8 / 0x1f1ba = 0, 0x1c3d8([0x1e624], [0x1e628], 0x1f1b8) (volume * 258 / pan
  into L / R: the Engine's new `panSimple`; its end is the same code as 0x1bfa0's, now shared as `panTail`, with the
  table 0x1eb1c instead of [0x1e848] and one more instruction on the angle >= 180 path); [0x1e640] = channels,
  [0x1e644] = rate; under CpuSuspendIntr per voice ([0x1e634] only when channels >= 2): ADSR1 0xf, ADSR2 0x1fc0, the
  pitch (rate << 12) / 48000, SSA = [0x1e618] (+ [0x1e61c] for the second voice) + [0x1e648], the voice bit set in the
  core switches 0x1800 / 0x1a00 (GetSwitch / SetSwitch), VOLL / VOLR from the group curve 0x1c68c (`iopSnd989Curve`)
  of L / R with the group [0x1e62c] (stereo: first voice L >> 1 / 0, second 0 / R >> 1; pan mode 1: both >> 2;
  mono: L / R >> 1); the key-on marks 0x1b930(core, voice, 0) ([0x1f1d0 + 4 core] |= bit, [0x1f1c8 + 4 core] &= ~bit;
  second voice first); [0x1e638] = 1, v0 = 1. Declined: another mode. `GOW_NATIVE_SND_CMD3E=0`: the IRX code.
- `GOW_SND_INIT_LOG=1` prints both handlers' cycles (0x3b: the Engine pieces and the hook; 0x3e: checkpoints).
- Verification (PC, ext 178ac3c = b4; `PS2X_IOP_CMD_DUMP=3b:` / `3e:` + port/iopn29/ramcmp.py): IOP RAM after each
  command equal to the IRX run's except dead stack (0x1ffe00 .. 0x1ffebb) and the words that also differ between two
  runs of the same binary (timer / tick counters 0x55810 / 0x568f0 / 0x56eac / 0x70130 / 0x701xx / 0x711xx, the
  stream buffers 0x8b3xx .. 0x8b6xx, 0x451b4); IOP cycles 0x3e 485 = 485, 0x3b 892 vs 891 (one cycle over, once at the
  boot, not found: the hand count of 0xafb8 / 0xae34 / SMPD 0x381c is exact, so it is in the Engine pieces (voices
  473, spu 143); note `iopSnd989SpuAlloc` subtracts 13 for "the wrapper" while #75's wrapper 0x716c is 8 instructions
  (4 + 4, the other 5 of the 13 are 0xfc84's own prologue): a direct 0xfc84 may be 5 under, compensated elsewhere;
  left as it is, the SMPD boot / loader callers use the same value); effcheck.py (e4i / e4n, 90 s) ok.
- 989snd's loader RPC server function 0x1964: never called by GoW II ("the RPC threads" above; 0 entries in this
  session's entry log too): left as IRX code that never runs, nothing to convert.

## The fill-done thread's "VPK " header (agent gow2-iopn30, ext gow2-iop 7c9b75d)
The fill-done thread's last IRX iterations (4 per boot, the New Game load's two streams, each twice): a header read
whose header word is "VPK " (0x56504b20, little-endian fields), a stream of n channels, instead of "VAGp". Native
since 7c9b75d (`vpk()` in iop_native_snd989_fillthread.cpp; `GOW_NATIVE_SND_VPK=0`: the IRX iteration).
- Header: +4 the data size, +0xc the buffer size (must equal stream +0xc, else error 0x43), +0x10 the rate, +0x14 n,
  +0x18 + 4 k channel k's +4 / +5 bytes and +6 halfword.
- Path 0x15ed0 .. 0x16548: [sp+0x38] = (sound +0x6c == stream); 989snd's lock 0x105c0(0x58), the voice lock 0x19abc(1,
  0x5c); 0x192e0(stream, n): n consecutive objects of the stream list [0x1efb8] (+0xcc links, [0x1ef60] entries) that are
  free (+0 & 1) with their list index in the sound group's range [0x1ef1c + 4 g] (lh min / max), or the stream itself
  (0x1940c / 0x194a4), +0 / +0xc8 cleared; every chain object +0 = stream +0 | 2, [sp+0x3c] = 0 when the stream is in
  the chain; per channel k: +0xd0 the sound (+0 |= 0x10 when sound +0x16 & 2), +0xc8 the chain link, +0x88, +0x7c the
  voice (k = 0: the stream's, which then gets -1 unless it is the object itself; k > 0: 0x1a0b0(group, 0x7f, 1)), the
  voice record marks (+8 = 4, +0xc = the sound), +0xb4 / +0xac / +0xa8 / +0x3c 0x101 (k = 0: 0x301) / +0xb0 / +0x10
  0x109 (k = 0: 0x309) / +0xb8 the rate / +8 the pitch (signed (rate << 12) * 0x057619f1 >> 42), the state bits 4 / 0x20
  (or +0x3c | 4), +4 / +5 / +6 from the header, nine fields cleared; k = 0 also +0x84 / +0x88 and, for a plugin stream
  (+0 & 0x1c000), +0x94 .. +0xa4 copied, +0xa0 advanced to the next half-buffer boundary + 0x800 (wrapped) and 0x15020(obj,
  len, 0) (the plugin position). Then the stream retired ([sp+0x3c]: +0 = 1, +0x7c = -1), sound +4 / +0x34 (or +0x6c),
  the voice bits of the chain in sound +0x18.. (voice / 24, voice % 24), the current request = chain head + 0x10, its
  +0x3c queued (0x18308) when the data is longer than half the buffer, 0x1486c(0) (the request thread's native
  dispatcher, else an IRX call with the resume state AfterVpk1486c), 0x19c14, 0x10744.
- Declined (the IRX iteration from 0x157a0, decided before the first store): [sp+0x30] set, sound +0x38 != -1 (error
  0x6a), the size word, n = 0 or > 24, the stream's voice not 0..47, either lock held by another thread, no chain (error
  0x44), the chain head's +0x3c already queued, a plugin with a callback (+0x14) or a zero half buffer, an Engine
  decline or a voice not found (error 0x7a). The voices come from one Engine piece `iopSnd989ChainVoices` (the marks in
  the IRX order between the 0x1a0b0 calls); its LIBSD calls (the voices it steals: 3 per header here) are made after its
  stores with their own cycles, as cmd 0x3b's apply. The locks are taken with their semaphores (WaitSema / SignalSema
  through the kernel, never blocking: free was checked). [sp+0x28] = 1 (CpuSuspendIntr's old-state word, as the HLE).
- Verification (PC, `GOW_SND_VPK_DUMP=<prefix>`: IOP RAM and the iteration's thread instructions when the thread is
  back at its loop top; runs v1i (IRX) / v1n (native)): RAM after the first header equal except dead stack (the
  callees' frames below the thread's sp) and the timer words 0x7027c / 0x70294; later dumps differ only by run-to-run
  timing words (voice record +0x1c clock stamps etc.). The IRX path per `PS2X_IOP_COVER` (summed with the delay-slot
  entries) is the one modelled: 0x192e0 177 = 177, voice lock / unlock 69 = 69, 0x18308 29 = 29. **Cycles: native
  1634 / 1801 vs IRX 1599 / 1766 (+35 per header, both kinds; with the IRX 0x1486c: +36)**: open. Not in 0x192e0, the
  locks, 0x18308 or the 0x15b70 .. 0x16578 body; the suspect is the Engine's voiceAlloc on the voice-stealing path
  (Engine piece 160 vs the IRX 0x1a0b0 / 0x19db8 code's 146 instructions + 3 LIBSD calls). Next agent: an exact IRX
  trace of one header (e.g. a thread-instruction checkpoint at 0x15fa0 / 0x16118 in the IRX run) to place the 35.
- After this the fill-done thread has no IRX iterations left on the PC boot + gameplay runs (soak port/iopn30/soak.log:
  30 x 150 s, 4 native VPK headers and 0 IRX iterations per run; merged into gow2-switch 14f190c).
- **The thread's entry 0x1573c native too** (ext 51c9710, override line `989nomid_irx 1573c snd_fill_thread_entry`): the
  prologue (frame 0x70, s0 .. s7 / fp / ra saved, [sp+0x2c] = [sp+0x30] = 0, s7 / v0 = their lui values, 15 cycles),
  then the loop top. It was the last compiled IRX code the game ran: **coverage run** (PC, b2 = 51c9710, 195 s sndgp
  boot + New Game + gameplay, `PS2X_IOP_ENTRYLOG` + `PS2X_IOP_NATIVE_STATS`): 39 windows, compiled IRX instructions
  ("instructions native=") 0, interpreted 0, no entry-log line (b1 before it: 15 = this prologue, once). Not run and so
  not converted: 989snd's loader RPC server 0x1964 (never called by GoW II, see "cmds 0x3b / 0x3e"), the error / decline
  paths listed in each section (IRX code kept as the fallback; none taken in these runs), the CD recovery 0x230.
- **Not yet zero over many boots**: in 15 of 30 soak runs (port/iopn30/soak2.log, `instructions native=` per 5 s window)
  the first window ran 542 compiled instructions (twice in 3 runs): the request thread (t5) hands 0x15518 -> 0x15158 ->
  0x15020 -> 0x1486c to the IRX code when 989snd's lock 0x105c0 is held by another thread (the WaitSema path 0x105f4 /
  0x106b4; SMPD's read callback 0x1db8 then takes SMPD's lock 0x5314, 0x532c .. 0x5458). Fixed by gow2-iopn31 (next
  section).

## Zero IRX code on every boot (agent gow2-iopn31, ext gow2-iop)
- **The request thread waits for the two locks in the thread** (iop_native_snd989_request.cpp): 0x15020's lock
  0x105c0(0x5c) and SMPD 0x1db8's lock 0x5314 held by another thread no longer hand 0x1486c to the IRX code. The lock
  takes the semaphore through the kernel like the IRX code (`waitSemaphoreInThread`); when it blocks, the thread
  state `Lock989` / `LockSmpd` keeps 0x15158 / 0x15020 / 0x1db8's locals (stream, plugin, length, ring position,
  destination, the SMPD stream object), the thread returns to the kernel with `$ra` = its entry, and the woken thread
  (now the owner: the kernel gave it the count) continues at the instruction after the WaitSema. Cycles: up to and
  including the WaitSema stub before the block, the rest after it. Callers on other threads (snd989Dispatch1486c,
  the fill-done thread's header path) still need both locks free. Stats: `[snd989-req] ... lock waits blocked: 989 n
  SMPD n`.
- **Override stubs for thread entries that IRX calls return to** (tools/iop/native_overrides.txt): a native IOP thread
  that calls IRX code with `$ra` = its entry needs a stub at the entry, otherwise the compiled code's `jr $ra` stays in
  the compiled module and the thread goes on as IRX code for the rest of the boot. Missing were **989snd's tick thread
  0x7810** (the tick 0x108c4 is called with `$ra` = the entry; after one tick decline the compiled tick returned into
  the compiled thread loop 0x7820 .. 0x783c: console run1b from ~255 s on, 11-13 k compiled instructions per 5 s, plus
  the declines' own code) and **SMPD's loader thread 0x4718** (its IRX calls return to the entry). Entries reached only
  by the kernel (thread starts, interrupt / alarm handlers, module starts) or with a resume address past the module
  text (0x1d35c .. 0x1d36c, SMPD 0x7f00) need none.
- **The per-thread cycle counter is complete** (iop_emulator.cpp `g_iopThreadInstructions`, diagnostic: the VPK header
  and RPC command cycle lines): it now also counts import stubs (1 each, the cost the run loop charges), LIBSD's
  import cycles and interpreted instructions, i.e. what the thread adds to the IOP clock. Before, the IRX side of the
  "VPK " header comparison (1599 / 1766) left those out while the native side (1634 / 1801) has them.
- **The "VPK " +35 and the SPU-allocation helper's 13-vs-8, resolved** (PS2X_IOP_COVER runs with the header / cmd 0x3b
  as IRX code: exact per-PC counts; `GOW_NATIVE_SND_FILL1486C=0` to split the header from its 0x1486c). With the
  complete counter the IRX header is 1644 / 1811 cycles and the native one was 1634 / 1801 (-10), made of: (a) the
  header's and cmd 0x3b's apply added LIBSD's cycle to the Engine's recorded LIBSD calls although the Engine already
  counts 2 per call (the stub and LIBSD's own cycle, what the run loop charges an IRX call: `++totalCycles` for the
  stub, `iopNativeLibsdImport` 1): +1 per call, +3 per voice reset (0x19db8's SetParam x2 / SetSwitch); (b) the
  request thread's fill path (shared with the header's 0x1486c) 12 under per fill: 0x15158's delay slots 0x15218 /
  0x15248 / 0x152e0 / 0x152fc / 0x1536c and 0x15020's read path end 0x1513c .. 0x15154 (v0 and the epilogue) were not
  counted, 0x15020's two early returns 1 over, the error report path counted 0x15238 twice; (c) the fill-done
  thread's own 0x15020(obj, len, 0) missed the delay slot 0x1505c; (d) `iopSnd989SpuAlloc` subtracted 13 for #75's
  wrapper 0x716c, which is 8 instructions (0x716c .. 0x7188; the Engine's `4 + 9` at the start is the wrapper's 4 and
  0xfc84's own prologue 0xfc84 .. 0xfca4, its `6 + 4` at the end 0xfc84's epilogue and the wrapper's 4): 5 under for
  every direct 0xfc84 caller (cmd 0x3b's 0xafb8, SMPD's boot, the loader 0x99fc / 0x8208). cmd 0x3b's old 892 vs 891 =
  +6 (two voice resets) - 5. Now **VPK 1644 / 1811 and cmd 0x3b 891, equal to the IRX code** (b7, ext 1c9e7e5).
  The voice allocation itself (0x1a0b0, 0x19db8, the steal path 0x6c94 / 0x1b82c checked by hand against the listing)
  was exact; the request thread's fills now take 12 more IOP cycles each, as the IRX code does.
- Verification (PC, sequential, `GOW_AUDIO_OUT=0`): soak port/iopn31/soak.log (b1 = 20a88f9, 30 x 150 s): **0
  compiled and 0 interpreted IRX instructions in every 5 s window of all 30 runs**, 4 native VPK headers each, 0 989
  ERROR / OUT OF DATA, missing_audible 0, preempted_off 0; the new wait blocked in 10 runs (SMPD's lock, 1-2 times;
  989snd's lock 0). Oracle pair pa (`GOW_NATIVE_SND_REQTHREAD=0`) / pb (native, blocked twice in SMPD's lock owned by
  threads 8 / 9 between the first two VPK headers): effcheck.py ok; IOP RAM at the four VPK headers equal except the
  words that also differ between two IRX runs (pa / pa2: voice record clock stamps 0x4c144.., 0x44f88 / 0x4506c /
  0x45dxx, timers 0x701xx / 0x711xx, stream buffers 0x8b3xx .. 0x8b6xx) and the request thread's dead stack 0x1829d8 ..
  0x182b0f. A 340 s run with a debug save (lg1) also ran 0 IRX instructions, with no Engine decline.
- **The console still runs IRX code** (update_iopn30c, port/iopn30/r3, `instructions native=` per window; the PC pad
  scripts do not reach these paths): (1) the tick thread loop above (fixed); (2) 100-114 k compiled instructions in one
  window of the save / Load runs (run1, run1b, run3): 0x182c (989snd's batch loop 0x177c after a partial batch),
  0x19ba0 / 0xf548 / 0xf584 / 0x105e0 / 0x6830 / 0x6b8c / 0x1c060, SMPD 0x33ec / 0x77cc: `[snd989-batch] stops:
  w1410/33ec:30` = 0x68's SMPD fn 0b (0x33ec) declining 30 times per save run, inside its method 0x771c; (3) fights:
  the batch loop 0x182c with key-on paths 0x1af08 / 0x41f8 / 0xe5c8 / 0x1a6e8 / 0x1adec / 0x1c1b0 (36-86 k per
  window), and tick declines (0x108c4 with 0x10aa8 / 0x12f20 / 0x12f38 / 0x16a70 / 0x16c10: the stream replacement path
  0x12e84 / 0x16a0c); (4) a Load boot: 2.9 k in 0xff3c / 0xfbdc / 0xffb4 (989snd's SPU table: 0xfec4 / 0x10044) with
  SMPD 0x2abc; (5) the request thread's contended lock (542, fixed). `[snd989-declines]` (PS2X_IOP_NATIVE_STATS, every
  2000 batches) lists the Engine decline lines a run had, for this inventory.
- **Fixes for the console paths** (update_iopn31a's check r1 gave the decline lines): (a) **SMPD fn 0b with handle 0**
  (ext db28249): when a wrapped sound ends, method 0x771c clears the object's handle (+0 = 0) and the game keeps sending
  fn 0b with it; the IRX lookup 0x4da8(0) returns 0 at once (0x4db8 -> 0x4e58) and 0x33ec takes the #25 / no-sound path
  (26 cycles to it), native now too (was `kDeclineHandle`: 14-15 partial batches per save / fight run). Pools 4..7 are
  looked up like the IRX code reads them (table words past the four pools; an unaligned or out-of-RAM object address
  declines). `[smpd] fn 0b declines` (PS2X_IOP_NATIVE_STATS) counts the native-mode decline paths. (b) **Grain type
  44** (0x5aec, ext 10c0b49): a byte register copy, [g + 1] = [g + 0] (s8 indices: >= 0 the sound's +0x4c + i, < 0 the
  global 0x1e47c + ~i), 17 / 18 cycles (fight sound starts through 0x68 fn 0a declined at `L100044`). (c) **The
  looping stream's restart 0x16a0c** in the tick's stream end (`Engine::loopRestart`, was the decline `L11014`): every
  channel object re-armed (+0 = (+0 & 0x3fd00) | 2, | 0x12 with sound +0x16 & 2; +0x10 / +0x3c 0x109 / 0x101, channel
  0 0x309 / 0x301; +0xac = +0xa8 and the half flags from it; eight fields 0; +0x84 = +0x88 + 1), a plugin stream's
  read position to the next half-buffer boundary + 0x800 (wrapped) and 0x15020(first, len, 0) (`pluginDone0`: the
  plugin's +8 / +0xc, its semaphore +0x18 signalled), the refill nodes +0x10 / +0x3c queued (`refillQueue`), SignalSema
  [0x1efe0]; then 0x12e84's tail from 0x13200. `GOW_NATIVE_SND_LOOPSTREAM=0` declines as before. Signals go out after
  the stores (the Engine's `signal` list), as for the stream start #49.
- Still IRX code after these (console r1): SMPD 0x4ac8 (a bank unload through cmd 0x4c: 989snd #11 / #15, SMPD 0x4330's
  SPU free, 0x2a10; once per Load boot, 2.9 k instructions).
- update_iopn31c (console r2): save run **0 IRX windows**, movie runs 0, fight 1 window (121 k, was 11 windows / 556
  k), Load boots the 2.9 k of 0x4ac8. The fight's burst is **SMPD fn 0b on a group object, method 0x4454** (16 stops
  in one window; handle 0x8501000c = pool 0): self +0 a 989snd handle -> #25, a live sound gets the setters 0x333c
  (args); then for the 8 child handles at self +8 .. +0x24: 0x4da8 lookup, the child's own method (vtable +4: this
  delta +8, function +0xc; recursively, any class) with the same args, its v0 stored back into the slot (0 when the
  lookup fails), live children counted; none live -> self +0 = 0; returns the sound. Cycles from the listing:
  0x4454 .. 0x4484 13, stub 1, #25, 0x4488 .. 0x4490 3, (live: 2 + 0x333c's), 0x449c / 0x44a0 2, per child 0x44a4 ..
  0x44ac 3 + 0x4da8 (12 for handle 0) + 0x44b0 .. 0x44b8 3 + (object: 0x44bc .. 0x44d4 7 + the method's + 0x44d8 / 0x44dc
  2 + (v0 != 0: 2); else 0x44e8 1) + 0x44ec .. 0x44f4 3, 0x44f8 / 0x44fc 2, (no live child: 1), epilogue 9. Native
  needs the children's Engine pieces to see each other's pending stores (one Engine overlay for the whole group, or a
  decline when two of them touch the same 989snd sound); not done (gow2-iopn31): the PC pad scripts do not reach it,
  verify with the SMPD shadow (`GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1`) in a console 1b phase.

## SMPD fn 0b's group method 0x4454 and the bank unload 0x4ac8 (agent gow2-iopn32, ext gow2-iop b08d7b4)
The last two IRX paths the console still ran after update_iopn31c (fights: 0x4454, ~100-120 k instructions in one
window; Load boots: 0x4ac8, 2.9 k), both in 989snd's Engine (iop_native_snd989_set.cpp), so their stores and LIBSD
calls are predicted without side effects and applied by the caller (the batch's 0x68 / 0x4c sub-command):
- **0x4454(self, args)** (`Engine::method4454`, from computeFn0b's method dispatch): self +0 through #25 (`handle25`, the
  overlay), a live sound gets 0x333c's setters (`smpdSetters333c`: #117 / #36 / #38 / #41 + #32, as iopSnd989Setters
  with no volume scale); then the 8 child handles at +8 .. +0x24: 0x4da8 (`smpdLookup`, the same counts as
  computeFn0b's lookup; 12 for handle 0), the child's own method (`smpdMethod`: vtable +4, this delta +8, function
  +0xc: 0x4fbc / 0x2694 / 0x771c / 0x117c / 0x4454 recursively, depth 4; another class declines with its offset in the
  `[smpd] fn 0b declines` line), its v0 stored back into the slot (0 when the lookup fails), no live child -> self +0 =
  0; returns #25's result. **One Engine for the whole group**: each child sees the stores of the ones before it (the
  overlay); 0x771c and the stream class 0x117c now take #25 through the overlay too (`handle25`, same cycles as
  iopSnd989SoundHandle), so a child that stopped a sound is seen by the next. Cycles: 0x4454 .. 0x4484 13, stub 1, #25,
  3, (live: 2 + 0x333c's 24 + setters), 2, per child 3 + 0x4da8 + 3 + (object: 7 + method + 2 + (v0 != 0: 2); else 1)
  + 3, 2, (no live child: 1), 9. `GOW_NATIVE_SMPD_GROUP=0`: declines as before.
- **0x4ac8(slot)** (`smpdFn` case 0x4ac8, reached through cmd 0x4c): slot = 0x2730(a0 & 0xf) = SMPD 0x9ce4 + 0x24 i;
  989snd **#11 0x97dc(slot +0)** (`unloadBank11`): 0 / -1 (error 0x14) and a bank not in its list (0x98bc on [0x1e5f8]
  for SBv2 / 0x990c -> 0x99ac on [0x1e5fc] for SBlk, 12 + 6 per node before it; errors 0x15 / 0x16) decline; the
  unload callback [0x1de78] +0 set declines; a free hook [0x1e5f0] other than SMPD 0x3a40 declines; then lock 0x1000
  (SBv2) / 0x1001 (SBlk), **0xa114 / 0xa22c** (`bankUnlink`: out of the list (+0x30 links), **0xd708(bank, 1)**
  (`bankStopAll`: under lock 0x50d every template, SBlk +0x16 x 12 bytes / SBv2 +0x14 x 0x1c bytes at +0x1c, through
  0xf3f0 = the Engine's `stopTemplate`), CpuSuspendIntr / CpuResumeIntr (stubs), the SPU RAM +0x28 (SBv2) / +0x24 (SBlk)
  of size +0x2c back by 0xfec4 (`spuFree` - 8, no #77 wrapper) unless +8 & 0x10), unlock and the free hook 0x3a40
  (`smpdFreeHook`: the first block [0x8c80], the 19 x 0x1d00 pool, the bump area; FreeSysMemory declines; SBlk calls it
  before the unlock, SBv2 after); **#15 0xa3a0** (`xref15`, the loader thread's transcription: a missing reference,
  error 0x5a, declines); slot +0xc != 0: **0x4330(+0xc, +8)** (`smpdSpuFree`); +0 / +0xc / +8 = 0, byte +0x10 = 0,
  +0x20 &= ~0x3fff; **0x2a10(1)** (`smpdStatusToEe`: the status block and its SIF DMA as IopNativeWrites::dma); returns
  0. `GOW_NATIVE_SMPD_UNLOAD=0`: the IRX code.
- Shadow lines (diagnostic): the SMPD shadow (`GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1`) prints `[smpd-shadow] group 0x4454
  #n thread cycles .. (clock ..) predicted .. exact ..` for every group call it checks; the 989snd shadow
  (`GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1`, which also checks every 0x68 / 0x4c sub-command against the native
  prediction) prints the same for `w1410 group 0x4454` and `w13c0 unload 0x4ac8`. "thread cycles" is the calling
  thread's instruction counter (iopn31's complete per-thread counter), "clock" the IOP clock (includes other threads).
- PC (b2, 150 s, silent): native 0 IRX in all 30 windows; 989snd shadow s1: 0 mismatches in every command class (68:
  63 456 calls, 4c: 24 468). The PC pad scripts reach neither path (no group call, no unload): verified on the console.
- **Console shadow** (update_iopn32a = gow2-iop b08d7b4, handheld, session shA `1b 3` with `GOW_NATIVE_SMPD=0
  GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1`: the IRX code runs, every 0x68 / 0x4c sub-command predicted natively and
  compared): fight run1b 5 group calls and Load run3 8 group calls + 1 unload (an SBlk bank), **every one cycle-exact
  on the calling thread** (group 9452 / 9444 / 7104 / 1938, unload 2850 = predicted), **0 mismatches** in every
  command class (run1b: 68 66 482 calls, 4c 27 319, tick 79 808). Declines left (both runs): one fn 0b on a stream
  object 0x117c (989snd's lock held by another thread, L205 = `lock`'s contended path, timing) and 4c fn 06 0x7148
  (its wait), which the native mode serves in place.

## Disc read-ahead (agent gow2-nat29, ext gow2-nat29)
**Cause of the movie audio dips** (update_nat28b: buffer minimum 957-2013 frames, small gaps; update_iopn28: ~4030): the
audio clock's watchdog ("Audio clock" above) cannot run while the EE thread holds the IOP lock. A 989snd batch RPC (cmd
0x4d) wakes SMPD's stream reader in the RPC's thread settle (`IopRpcBridge::handleRpc` -> `runReadyThreads`), and the
reader's 16-sector refill read the SD card synchronously in `ExtractedDisc::readSectors`: 45-60 ms per read on the
console, sometimes ~120 ms (two reads, or a slow one). For that time neither the EE grants nor the watchdog advance IOP
time, no samples are mixed and the buffer drains by the read time (1024 frames per ~21 ms device callback). Every build
had it; with gow2-nat28's faster EE the reads coincided more often and longer (diagnostic runs, `GOW_IOP_SLOW_MS=15`:
`[iop-slow] rpc sid=123456 fn=4d server call 0.2 ms settle 50.7 ms` right after `[disc-slow] total=50.5 ms lsn=.. count=16`,
and `[audio-low]` at the same time stamps).
**Fix**: `ExtractedDisc` (ps2xIOP/src/disc_source.cpp) reads ahead. A read of <= 64 sectors that continues an earlier
read (its LSN = the end of one of the last 16 reads) or was served from the read-ahead queues the next 64 sectors of the
same file (and the following window once the reads pass a window's middle) for a host thread with its own file handles;
6 slots of 128 KiB, LRU. A request inside a slot is copied from it (it waits if the slot is still being read); dubs are
applied to the copy as before. Every disc file is opened at construction for both the caller and the read-ahead thread
(no first open during play). Same bytes: `GOW_DISC_PREFETCH_CHECK=1` compares every hit with a direct read (console
movie run: 2500+ hits, 0 mismatches). `GOW_DISC_PREFETCH=0` turns it off. `GOW_IOP_SLOW_MS=<ms>` (diagnostic) logs EE-thread
IOP scopes, inline batches, RPC call / settle, outside-thread waits, 989snd batch commands and disc reads above that
time, `[ee-lag]` catch-ups above 3 fields and `[audio-low]` levels below 3000 frames, with time stamps.
Left: a stream's first read (not predictable) still reads under the lock; one cold 198 ms read at the title music start
was seen once in 9 runs (before the files were opened at construction).

## 989snd's recursive lock in the RPC lock wait, no IRX code in the shipped build (agent gow2-iopn33, ext gow2-iop)
- **The RPC lock wait now covers every lock the handlers take** (iop_native_snd989.cpp `waitLocksFree`): the batch /
  single-command lock wait (gow2-iopn15) waited only for 989snd's sound-RAM lock 0xfba4 (sema 0x1ee7c, owner 0x1ee80,
  depth 0x1ee84) and SMPD's 0x5314, but the Engine's `lock` (L205, the decline the console shadow saw once: SMPD fn 0b
  on the stream class 0x117c) is 989snd's **recursive lock 0x105c0** (sema 0x1f1a8, owner 0x1ef14, depth 0x1ee8c), and
  `vlock` the **voice lock 0x19abc** (0x1f020 / 0x1f01c / 0x1f02c): contended, either one handed the rest of the batch
  to the IRX loop (in a build without IRX code: the guard below). Both are waited for now, the same way (outside a
  thread the kernel runs the other threads until the semaphore is free, the count goes straight back, the command is
  predicted again). Busy = owned by a thread and either held (depth != 0) or its count already taken by a thread woken
  as the new owner by an in-thread wait (gow2-iopn31's request thread, the fill-done thread) that has not run yet
  (depth 0, owner -1, count 0: the Engine declines there too). `GOW_NATIVE_LOCKWAIT=1`: only the two old locks;
  `=0`: no wait. Stats: `[snd989-batch] ... lock waits n served n (fba4 n 105c0 n voice n smpd n)`.
  PC: the contention does not occur on the PC (A/B 150 s with the request / fill / loader / transfer threads as IRX,
  also interpreted under PS2X_IOP_COVER: 0 partial batches, 0 waits either way); the console's check logs count it.
- **No IRX code in the shipped build** (CMake `PS2X_IOP_IRX`, default **OFF on the Switch**, ON on the PC): the
  compiled IRX modules (`iopn_*.cpp`, 18 MB of generated source: 989NOMID 10 MB, SMPD 2.8 MB, LIBSD, the five pad /
  card modules) are not built and the run loop has no interpreter fallback (`PS2X_IOP_NO_IRX`); the registry is
  `iop_native_none.cpp`. Every IOP entry the game reaches is a native override or an import stub; reaching IRX code
  anyway is an error: `[IOP] IRX code reached at <pc> (ra, thread, IOP clock): not in this build` (first 32),
  `irx_reached=` in the `[IOP:native]` stats line, and the thread goes dormant (a call returns) like a stopped CPU,
  never guessed. The IRX images stay loaded as **data**: the native code reads 989snd's / SMPD's tables and state at
  base + offset, the import stubs (`jr ra` in the module text) still route the native code's kernel calls. The oracles
  (`GOW_NATIVE_*=0`, the shadows, PS2X_IOP_COVER, `GOW_NATIVE_PADMC=0` / `GOW_NATIVE_LIBSD=0`) need a
  `-DPS2X_IOP_IRX=ON` build (the PC default).
- **The audio clock as the only IOP clock** (ext ps2_iop_thread.cpp `audioGrant`, gow2-iopn33): from the audio
  reference on (the first audible sample, "Audio clock" above) the EE's guest time no longer becomes IOP time: IOP
  time = 768 x (the device's frames since then + the lead) + what boot ran, as the real IOP's own clock; the EE's
  checkpoints only run whatever the floor is ahead of what was handed out (inline: `runInline`, the watchdog while the
  EE thread is blocked; IOP thread: the queued grants). Before the reference (boot: module loads, RPC servers
  registering) the EE grants as before (the `989 ERROR 86` lesson). No credit / absorption bookkeeping after it (the
  stats count the dropped EE time as `absorbed`). `GOW_IOP_CLOCK=ee`: the EE grants with the audio floor under them
  (gow2-iopn3's clock, the oracle); `GOW_IOP_AUDIO_LEAD=0`: the EE clock alone. PC (b3, silent, 150 s): IOP thread x3
  and inline (`GOW_IOP_THREAD=0`, the Switch mode) x3 + a movie run: 0 989 ERROR, missing_audible 0, 0 IRX; playback
  rate <= 1.0004-1.0009 (EE+floor clock: <= 1.0045), buffer level 5824-5868 frames (5677-6042), IOP ms per 5 s the
  same (127-132 vs 131).

## The IOP's cost on the EE thread (agent gow2-iopn34, ext gow2-iop)
Where the ~410 ms per 5 s of IOP time on the console's GameThread went (update_nat29i sampler, fight, % of the whole
thread): 7.5 % IOP in all; the native handlers' **byte overlay** (`Engine::r8` 1.31 %, plus a share of the thread's
1.8 % malloc / free and the mutex waits behind them, gow2-nat29's note), `SoundEngine::step` 1.36 % (mixing that
`sync()` does inline: the worker mixes only ~60 % of the samples on the console), the inline scaffolding
(`runInline` 0.56, `audioGrant` 0.36, `audioDeficit` 0.20, `runCycles` 0.49, `IopTimrman::serviceDue` 0.27,
`advanceIopEeCycles` / accrual 0.27), the override hash lookup 0.06, `step` 0.09. Changes:
- **`IopByteOverlay`** (iop_native.h): the bytes a native prediction has stored over IOP RAM (989snd's Engine, SMPD's
  `XMem`, the shadow states, the `seed` arguments) were a `std::unordered_map<uint32_t, uint8_t>`: one heap node per
  stored byte, a modulo per lookup, four lookups per 32-bit read. Now open addressing (linear probing, multiplicative
  hash) over a flat entry list; tables and entry lists are recycled per host thread (no allocation in steady state;
  `clear()` empties newest first so every probe chain is intact). Same contents and lookups; iteration in store
  order (nothing depends on the order). `Engine::r32` reads IOP RAM directly while the overlay is empty.
- **Word-indexed tables** in the run loop: native overrides (`OverrideTable`, physical address >> 2 -> handler) and
  the import-stub cache (`ImportCache`, index -> deque entry) instead of hash maps; 989snd's `reached()` statistics
  keyed by the literal's address (was a `std::string` per call); the RPC send buffer reused; `IopTimrman::serviceDue`
  returns at once before the earliest running timer's next event (`m_nextDue`, dropped by every schedule / stop).
- **Audio-only EE batch** (ps2_iop_thread.cpp, inline mode = the Switch): with the audio clock as the only clock
  ("The audio clock as the only IOP clock" above) EE time is no IOP time, so after the reference the EE checks the IOP
  every `GOW_IOP_AUDIO_BATCH` IOP cycles (default 8192, ~0.22 ms of IOP time; `IopSubsystem::setIopCycleBatch`, also
  the EE scheduler's quiet window) instead of every 512, and a batch while the device has requested no frames since
  the deficit was last run to 0 returns before the lock, the grant and the run (handed time only grows, so the
  deficit is still 0: the same IOP time as before). `GOW_IOP_AUDIO_BATCH=0`: 512 and no skip. Stats: `skipped n` in
  the `[IOP:thread]` line (PC: ~4900 skipped of ~5000 batches per 5 s).
- **RPC calls** were already direct: `IopRpcBridge::handleRpc` -> `executeGuestFunction(server.function)` reaches the
  native server (0x1878 / SMPD's) in the first run-loop step (no IOP thread wakes, no scheduler pass); what follows is
  the thread settle (`runReadyThreads`: the threads the call woke, SMPD's reader, run before the reply as on the real
  IOP: the ordering the game relies on), which stays.
PC (IRX=ON build, silent, 150 s, port/iopn34/battq.log): inline x2, inline `GOW_IOP_AUDIO_BATCH=0`, IOP thread, movie:
0 989 ERROR, missing_audible 0, irx_reached 0, 4 VPK headers, playback rate as before; shadow (`GOW_NATIVE_SND989=0
GOW_SND989_SHADOW=1 GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1`, 180 s): 0 mismatches (the 20 interrupted-tick lines and 6
interleaved reader pieces as in gow2-iopn23..32's shadow runs).
Console (update_iopn34a, handheld, check r1 `M M 1 2 3 1b Pb Pb 1b`, Pb = update_iopn33b): all checks clean (0 IRX, 0
989 ERROR, missing_audible 0, movie ended, save / Load / migrated card); fight fps 41.6 / 40.4 vs Pb 41.0 / 38.9; IOP per
5 s on the EE thread in fights: `[IOP:native]` time total 323 vs 431-433 ms (-25 %), `[gow-perf]` iop_ms 351-356 vs
585-595 (-40 %); movie iop_ms 110 vs 162-174. The default since then.

## Mixer lanes, boot on the audio clock (agent gow2-iopn35, ext gow2-iop 4440098 .. fb40159)
**Why the EE thread mixed**: the SoundMix worker (core 0) was handed the mix in batches, but every register access
of the driver had to see the state after exactly the samples before it, so `sync()` mixed the rest on the caller.
`GOW_SND_SYNC_DIAG` (PC, update_iopn34a code): ~67 000 engine calls per 5 s, of which 22 000-25 000 `ENVX` reads
(sceSdGetParam id 5, 989snd's voice checks) and 17 000 `NAX` reads; the reads alone made the caller mix 165 000-170 000
of the 240 000 samples per 5 s, **also on the PC** (the worker had all the CPU it wanted): structural, not core 0 being
full. The IOP runs in bursts on the EE thread (the audio clock hands it its time at once), so a batch handed to the
worker is needed microseconds later by the next read. Console (update_iopn34a, fight): worker 60 000-90 000 samples
per 5 s, the EE mixed the rest and waited 50-107 ms per 5 s in 250-430 waits for running batches.
**The mixer lanes** (sound_engine.h / .cpp): the engine keeps its state twice. The **back lane** mixes (the worker);
the **front lane** runs on the caller with the control state only (per voice: pitch counter, block flags from the
block headers in its own copy of the sample RAM, NAX / LSA / ENDX, the ADSR envelope; no ADPCM decode, no
interpolation, no mix) and answers every read at once, advanced voice by voice to the caller's clock (the voices'
control state is independent of each other and of the mix). Writes (params, switches, addresses, core attributes,
sample RAM writes / clears with a copy of their bytes, sceSdInit) go to the front lane at once and into a command
queue stamped with the caller's sound clock; every `GOW_SOUND_BATCH` samples (default 256; the Switch runtime sets
256, was 32) the queue and the clock are handed to the worker under a `try_lock` (the caller never blocks: a failed
try hands them with the next batch); the worker mixes up to each command's cycle, applies it, mixes up to the clock.
Same command order at the same sample positions = the same output as inline mixing. A **core input stream** (the
ring is in IOP RAM, filled while it plays) still mixes on the caller from its start until it has played out
(`drain()` first; GoW II never starts one in the runs here: its movies play on voices). `GOW_SOUND_THREAD=0`: no
worker, the back lane mixes on the caller (no front lane). **`GOW_SND_LANE_CHECK=1`**: no worker, both lanes kept and
every read answered by both and compared (`[snd-lane] check reads= mismatches=`).
**Voice-by-voice mixing** (`SoundEngine::mixBlock`): up to 64 samples per voice in one run (volumes, VMIX bits and the
master volumes cannot change inside one mixTo: the commands come between them), then the streams, master volumes and
limiter per sample; the same integer sums in another order. `GOW_SND_MIX_CHECK=1` mixes every batch both ways from the
same state and compares the samples and the voice states (`[snd-mixcheck]`); the per-sample `step()` stays for the
per-sample diagnostics (GOW_SND_CLIPSTATS / VOICEDUMP / GOW_AUDIO_RAW).
**Boot on the audio clock** (ps2_iop_thread.cpp, default; `GOW_IOP_BOOT_CLOCK=ee`: the EE grants until the first
audible sample, as gow2-iopn33 / 34): the audio clock's reference is the device's first request
(`SoundEngine::deviceFrames`, every frame asked for, not only once audible), so no EE time becomes IOP time at any
point. The `989 ERROR 86` case: the HLE routes 989snd's sids 0x123456 / 0x123457 to the silent placeholder service as
soon as the module is loaded, so on the audio clock the EE's bind came before 989snd's start had registered its RPC
server and the calls reached the placeholder (reproduced: `GOW_IOP_BIND_WAIT_MS=0` -> `989 ERROR 86 0 0 0 0`). Now
`PS2Runtime::canBindIopRpc` (boot clock on, the sid routed to the placeholder, no emulated server yet:
`IopSubsystem::rpcServerPending`) runs IOP time under the bind's Exclusive scope in 1 ms steps until the server
registers (`PS2IopThread::runUntil`, counted as handed time so the audio floor then waits for the device; bound
`GOW_IOP_BIND_WAIT_MS`, default 2000; a sid that times out is left to the clock): `[IOP:thread] bind wait: registered
after 1.0 ms of IOP time` on every PC run. Output buffer during gameplay 3800-4100 frames (the EE-granted boot had
built ~5800), playback rate <= 1.0011-1.0015 (was up to 1.0056).
**PC (IRX=ON, silent, port/iopn35/batt_*.log)**: lane check 1.2 M reads 0 mismatches; mix check 7 M samples 0
mismatches; inline (the Switch mode) / inline `GOW_IOP_AUDIO_BATCH=0` / IOP thread / `GOW_SOUND_THREAD=0` / movie /
shadow (snd989 + SMPD, 180 s): 0 989 ERROR, missing_audible 0, irx_reached 0, VPK headers as before (4, movie 2), shadow
0 call mismatches (the same 20 interrupted-tick lines as gow2-iopn34's). `[snd-sync]`: inline samples 0 (was ~175 000
per 5 s), worker 240 000, waits 0. IOP time on the EE thread per 5 s: `[IOP:native]` time total 110 -> 66 ms, movie
108 -> 56; mixer thread 81 -> 50 ms (mixBlock).
**Console (handheld, FTP, check `M M 1 2 3 1b Pb Pb 1b`, Pb = update_iopn34a)**: update_iopn35a (lanes only, r1) and
update_iopn35b (+ boot clock + mixBlock, r2): every run ACCEPT ok, 0 IRX, 0 989 ERROR / OUT OF DATA, missing_audible 0,
movie ended, save / Load / migrated card -> gameplay; `bind wait: registered after 1.0 ms` in every 35b run. Fight
(fightsum): r1 1b 44.1 / 41.0 vs Pb 39.7 / 38.8, r2 1b 43.2 (run1 41.9) vs Pb 40.4 fps. **IOP per 5 s on the EE thread
in fights: `[IOP:native]` time total 155-164 vs 312-327 ms (-50 %), `[gow-perf]` iop_ms 218-234 vs 334-354 (-35 %),
sync waits 0 vs 608-772 ms**; movie iop_ms 99-103. SoundMix worker on core 0 (wall time, incl. waits behind GSThread):
fight 381-516 ms per 5 s with all 240 000 samples (35a), 281-381 (35b, mixBlock); movie 58. update_iopn35b is the
default since then.

## The IOP threads without the R3000 model: plan (agent gow2-iopn36, ext gow2-iop from fb40159)
Goal (zero-emulation rule): nothing of an IOP CPU in the shipped build (`PS2X_IOP_IRX=OFF`): the native IOP side is
ordinary C++ threads driven by the host scheduler and the audio clock. What guest-visible IOP RAM the EE or SIF reads
stays byte-identical; the IRX=ON PC build keeps the CPU model as the oracle (compiled IRX code, interpreter, shadows).

**Inventory (fb40159, outside the compiled IRX `iopn_*.cpp`)**: what a NO_IRX build still takes from the guest CPU:
- *The instruction model*: `IopCpuCore` (the interpreter, iop_cpu.cpp + iop_cpu_exec.h) is still linked; `IopCpuState`
  carries cop0 (Status / Cause / EPC), the load / branch delay state, hi / lo, an exception flag and `overrideBypass`.
  In a NO_IRX build these are reached only by `checkInterrupt` (cop0 Status is never set by the HLE, so it never
  fires: interrupts reach their handlers through the HLE intrman), `branchPending = false` stores and the bypass flag.
- *The register file as the call ABI*: ~640 `gpr[]` uses in the kernel HLE, the import modules, the RPC service, the
  run loop and the native handlers: a0-a3 (arguments of an override / import), v0 / v1 (results), gp (RPC server
  registration, callbacks), sp (frames, fifth+ arguments at sp + 0x10, printf varargs), ra (the return / resume key),
  s0-s7 / fp (only prologue frames a hand-over to IRX code needs: the fill-done thread's entry).
- *The pc as the dispatch key*: every thread / call continues at an address the run loop looks up in the word-indexed
  override / import tables (gow2-iopn34); the native threads chain to other overrides through `call.jump` with ra =
  their own entry or a synthetic resume address in 989snd's image (0x1d35c .. 0x1d36c).
- *Guest stacks in IOP RAM*: thread stacks (CreateThread's sysmem allocations: their addresses are guest-visible
  through the heap layout, so the allocations stay) and callFunction's call stacks (fixed region below 0x1fff00);
  written by the native code's IRX-shaped frames (saved registers, fifth-argument stores) and read by the import ABI
  (stack arguments) and by native callees that take an argument from the frame.

**Steps** (each verified on its own: IRX=ON PC battery (inline / IOP thread / movie / snd989 + SMPD shadows), a NO_IRX
PC build's soak, a deterministic RAM compare at a boot point (`PS2X_IOP_CMD_DUMP`, excluding the stacks a step makes
dead), then the console check; an env switch where the step changes behaviour):
1. **No instruction model in the shipped build** (iopn36 a): NO_IRX builds compile neither the interpreter nor the
   R3000 state: no `IopCpuCore`, no cop0 / hi / lo / delay slots / exceptions / bypass, no `checkInterrupt` (the HLE
   intrman is the only interrupt path). No behaviour change (the removed paths were dead in NO_IRX).
2. **The register file -> a C++ call context** (iopn36 b): `IopContext` in NO_IRX = the call's arguments a0-a3, the
   results v0 / v1, gp, the stack pointer and the return / resume key and pc (no 32-register array); all shared code
   (kernel, imports, RPC, run loop, native handlers) reaches them only through named accessors (`a0()`, `v0()`,
   `sp()`, `ra()`, `arg(i)`, ...), which in IRX=ON builds are the gpr array (bit-identical oracle). The s-register
   frame saves exist only in IRX=ON builds (hand-over to IRX code). NO_IRX has no `IopCpuState` type at all.
3. **Threads as C++ bodies** (done, gow2-iopn37): the kernel keeps per thread a native body (handler + resume tag + a C++ frame
   stack in place of the ra chain and the synthetic resume addresses), the run loop calls it directly (no pc lookup);
   thread kind by thread kind behind a `GOW_IOP_CTHREAD` mask: 989snd tick 0x7810, request 0x13ae8, fill-done
   0x1573c, voice transfer 0x170e8, stream loader 0x16c9c, SMPD reader 0x5900 / CD 0xda4 / transfer 0x5cb8 / loader
   0x4718, the RPC threads 0x18e0 / 0x1a60; interrupt handlers / RPC server functions / module starts as direct calls.
4. **Imports with C++ signatures** (done for the kernel / HLE imports, gow2-iopn38 "Step 4 done" below; the native LIBSD still by ordinal with the context): the kernel / ioman / cdvd / sifcmd calls the native code makes take their
   arguments as C++ values (stack arguments as a span), no context; the import stubs serve only the IRX=ON oracle.
5. **Dead guest stacks** (done, gow2-iopn37 .. 40: see "Steps 4 + 5" and "Step 6"): the frames / fifth-argument stores become C++ arguments of the native callees; the
   stack allocations stay (heap layout), their contents are no longer written in NO_IRX; RAM compare excluding them.
6. Then the call context of step 2 is only the threads' C++ state (arguments of the next entry), no sp / ra / pc. (done, gow2-iopn40: "Step 6" below)
**Steps 1 + 2 done (gow2-iopn36, ext gow2-iop)**: `emulator/core/iop_context.h` is the one type the shared code uses
for a thread's / call's state (`IopContext`; the kernel's `IopThread::cpu`, `IopNativeCall::cpu`, every import /
kernel / RPC dispatcher, `IopNativeServices::callImport` / `signalSemaphore` / the waits). With the IRX code
(IRX=ON) it is the R3000 state of `iop_cpu.h` (`IopCpuState` is its alias for the compiled IRX code and the
interpreter) and the accessors `v0() v1() a0()..a3() arg(i) gp() sp() ra()` are its registers, so the PC oracle runs
the same instructions as before. Without it (the Switch) it is a small C++ struct: `pc` (the resume key), `stopped` /
`yielded`, four arguments, two results, gp, sp, ra - no register array, no cop0 / hi / lo / delay slots / exception
flag / bypass; `iop_cpu.h` is an `#error` there and `iop_cpu.cpp` (the interpreter) is not built (CMake), nor is
`checkInterrupt` (the R3000 interrupt entry: only IRX code sets cop0 Status). `IOP_IRX_ONLY(...)` keeps the statements
only IRX code reads ($zero, `branchPending`, `overrideBypass`, the s-registers of the three hand-over frames: 989snd's
batch hand-over to its IRX loop, SMPD's #48 error block, the fill-done thread's s7). The fill-done thread's entry
frame still gets its s0-s7 / fp words (0 without the IRX code: a thread starts with them 0), so its stack bytes are
unchanged. The conversion was mechanical (`gpr[2]` -> `v0()`, ... over the 38 shared files; 640 uses).
PC (port/iopn36/batt_b1.log, batt_n1.log, dumps/; silent): the IRX=ON build b1 (inline / IOP thread / snd989 + SMPD
shadows 180 s / movie) as before: 0 989 ERROR, missing_audible 0, irx_reached 0, shadow 0 call mismatches (the same 20
interrupted-tick lines as gow2-iopn34 / 35); the NO_IRX PC build n1 (inline x2 / IOP thread / movie, 150 s): the same
(0 989 ERROR, missing_audible 0, irx_reached 0, VPK headers 4 / movie 2); IOP RAM (2 MB) at cmd 0x00's return
identical b1 / b1 / n1, at the first eight cmd 0x0a returns one byte apart (0x44f88, also between two b1 runs: timing).
Switch ELF (update_iopn36a, gow2-iop 18ec947, main md5 f562926267345dd5efa5112b40aaef2a): no `IopCpuCore` /
`iopExecute` symbols (update_iopn35b: 3).
**Step 3 done (gow2-iopn37, ext gow2-iop)**: without the IRX code the IOP threads and calls are stacks of native
bodies, not a program counter. `IopContext` (NO_IRX) has no `pc` / `ra`: `frames[]` (`IopFrame`: the function pointer
the body was reached by, the C++ handler resolved from it once, `resumed`), `depth`, `root` (the bottom frame's caller:
the kernel's thread-return / call-return marker). StartThread and `callFunction` (RPC server functions, interrupt
handlers, alarms, module starts, callbacks) start a context with one frame; the run loop's `step()` calls the top
frame's handler (no per-step address lookup, no import-stub decode, no shadow / note2pitch hooks: those are oracle-only)
and moves the stack by the body's continuation, which is the same source in both builds (`IopNativeCall`):
`entry()` (the function pointer: module base / identity), `resumed()` (stayed / continued there / its callee returned),
`caller()`, `stay()`, `continueAt(x)`, `returnTo(saved caller)`, `jump` (call a body next). With the IRX code these are
the R3000's pc / $ra exactly as before (bit-identical oracle); without it: Return / ReturnTo pop, Stay keeps the frame
(resumed), At replaces it (resumed), `jump` pushes. `caller()` without the IRX code is the frame below's function
pointer (or root), i.e. the value $ra had: the bodies' own saved frames and the one stack word that stores it (the
fill-done thread's entry frame) are unchanged; `returnTo` checks it against the frame below (`[IOP] body at ... returned
to ...` if not: none). A function pointer with no body is `irx_reached` as before; an import stub reached as a function
pointer would be served and counted (`import_entries=`: 0, none in the game).
The live chains in the shipped build (`GOW_IOP_CHAINLOG=<file>`: entry, call, caller, thread per 5 s window; PC
NO_IRX, gameplay + movie): the RPC function 0x1878 -> the command wrappers (0x113c 64 764, 0x177c 4896, 0x1110 888,
0x518, 0x13c0, 0x310, 0xffc, 0x1044, 0x1084, 0x1410) -> 989snd + 0x1d35c; cmd 0x68's glue 0x1410 -> SMPD 0x3050 ->
0x1d370 -> 0x1d35c (depth 3, the deepest); the tick thread 0x7810 -> the tick 0x108c4 (18 147 per 150 s); the fill-done
thread 0x15778 / the voice-transfer thread 0x170e8 (and its resume 0x1d360) -> 0x178e8 -> 0x1d36c / 0x1d360; every
other thread / handler returns or stays.
`PS2X_IOP_NATIVE_STATS` (NO_IRX) adds ` | bodies <module>+<offset>=<ms>/<calls>` (the eight largest host times per
window) to the `[IOP:native]` line, and `[IOP:kernel] thread <id> entry <x> stack <lo>-<hi>` per CreateThread (RAM
compares that exclude the stacks).
PC (port/iopn37, silent): NO_IRX n1 (gameplay inline / IOP thread / movie, 150 s each): 0 989 ERROR, missing_audible 0,
irx_reached 0, import_entries 0, no frame-return mismatch, VPK headers 4 / 4 / 2; IOP RAM (2 MB, stacks included) at
cmd 0x00's return and the first eight cmd 0x0a returns byte-identical to the NO_IRX build before (n0; two n0 runs differ
in the one timing byte 0x44f88); IRX=ON b1 (inline x2 / IOP thread / no sound thread / snd989 + SMPD shadows 180 s / movie):
as before (0 989 ERROR, missing_audible 0, irx_reached 0, shadow 0 call mismatches, the same 20 interrupted-tick lines),
its IOP RAM at the same points byte-identical to the NO_IRX builds'. Switch ELF update_iopn37a (gow2-iop 1466e3c, main md5 197cb6a773cd143fbb23c0401a3b30ff).
**Steps 4 + 5, the import ABI part (gow2-iopn37, ext gow2-iop)**: the fifth and further arguments of the native code's
import / native-LIBSD calls are C++ values without the IRX code: `IopStackArgs<Memory>(cpu, memory, frame, {...})` in
the scope of the call (iop_context.h) stores them where o32 has them (frame + 16) with the IRX code (the oracle's IOP RAM
as before) and puts a span on the context without it (IOP RAM not written); the readers take them through
`iopStackArg(cpu, memory, i)` (stdio printf, sysclib sprintf, sifcmd SendCmd / RegisterRpc, the native LIBSD argument
reader). Converted callers: 989snd's RPC threads (RegisterRpc's callback / buffer / queue), 0x2018's error printf,
cmd 0x5a's VoiceTrans (0xb484's size), the stream loader's VoiceTrans (0x16fe4), SMPD's loader (0x99fc), SMPD's TOC walk
(three printfs, the date sprintf into 0x9bb0). A stack argument no caller gave is still read from IOP RAM at sp + 16 and
counted (`iopStackArgRamReads`, ` stack_arg_ram_reads=` in the stats line: 0 expected). Dead frame stores dropped
without the IRX code (step 5, only stack bytes): the fill-done thread's entry frame (saved s0-s7 / fp / ra: only the IRX
loop of a hand-over reads them), the fifth
argument words the voice-transfer / stream loader threads store for IRX callees, cmd 0x68's glue word for SMPD's boot
(and, PC only since 8cf0292, the request / SMPD loader threads' words for IRX callees and the loader's GetOtherData mode).
**Not done (steps 5 / 6, what still uses the guest stack without the IRX code)**: guest data structures the native code
builds on its thread / call stack and passes by pointer (CreateThread / CreateSema parameter blocks, the RPC server and
queue data of 989snd's RPC threads, sceCdRead's mode block, LIBSD 23's attribute block below sp in the Engine's apply),
locals the native threads keep in their IRX frame (the request / loader threads' frames; the fill-done thread's
are C++ state since gow2-iopn37 ext gow2-iop fb2b0a2: `FThread::local`, `Run::loc` / `setLoc`, IOP RAM only with the IRX
code; PC NO_IRX gameplay / movie clean, VPK headers 4 / 2, RAM identical; not in update_iopn37b, no console check yet), SMPD's boot (its whole IRX-shaped frame tree: TOC sector buffer, directory stack), and the Engine's
overlay frame (the tick's `localLo` / `localHi` are sp-relative addresses, never written to RAM). Each is a C++ object in
place of the stack bytes (sp then only the address of the guest structures that must stay guest-visible: the RPC data);
then IopContext keeps no sp (step 6).
PC (port/iopn37): NO_IRX n2 / n3 (gameplay / IOP thread / movie): 0 989 ERROR, missing_audible 0, irx_reached 0; IOP
RAM at cmd 0x00 + 8 x cmd 0x0a identical to the step-3 build outside the thread stacks (`[IOP:kernel]` ranges) and the
call stacks (0x1fe000-0x1fff00): the differences inside are exactly the dropped stores (RegisterRpc's queue word, the
fill-done thread's saved $ra marker, the TOC sprintf's date words); IRX=ON b2 / b3: the whole IOP RAM identical to b1,
shadows 0 call mismatches. `stack_arg_ram_reads=1`: one boot printf outside a thread (`[IOP] stdio:4 read a stack
argument from IOP RAM`) whose format takes more arguments than the native caller passes, as the IRX code's did.
**Perf found on the way** (the `bodies` / `[snd989-batch] command time` lines): on the console (update_iopn37a, fight)
the native bodies on the EE thread are 989snd's batch 0x177c ~100-112 ms and the tick 0x108c4 ~70-76 ms per 5 s; in
the batch, cmd 0x68's SMPD fn 0b (0x33ec: 73 % soundSet = 989snd #25 + the setters, 22 % stream) takes ~90 % of the
time (PC: 260 ms per 22 k calls, 11.8 us each). Done: the Engine's reads skip the overlay probe for 16-byte lines it
holds no byte of (`Engine::lineDirty`, a 4096-bit map built from the overlay's entries in store order: exact), PC tick
23 -> 16 ms per 5 s, batch unchanged (fn 0b's cost is not overlay reads); the RPC resume (every 989snd RPC) read
`PS2X_IOP_CMD0_DUMP` with getenv on every call (65 k per 5 s while loading): read once.
**Console (handheld, FTP)**: update_iopn37a (step 3 alone, check r1 vs update_iopn36b) and update_iopn37c (gow2-switch
71ed310 = update_nat34e's sources + steps 3 / 4 / 5 + the Engine read fast path, check r3 + pair r4 vs update_nat34e):
every run ACCEPT ok, irx_reached 0, 0 989 ERROR / OUT OF DATA, movie ended x2 with missing_audible 0, save / Load /
migrated card -> gameplay; `[IOP:native]` total in fights 85-91 vs 95-96 ms per 5 s (the tick 49-57 vs ~72), fight fps
equal over four pairs (46.6 vs 46.5). update_iopn37c became the default (gow2-iopn37).

**Step 4 done: the kernel / HLE imports as C++ functions (gow2-iopn38, ext gow2-iop b21b310)**: the native code calls
`IopImports` (native/iop_native_imports.h, reached as `call.services.hle()`): typed C++ functions with C++ arguments and
results - thbase CreateThread / StartThread / GetThreadId / SleepThread / WakeupThread / DelayThread / USec2SysClock /
GetSystemTimeLow, thsemap CreateSema / SignalSema / PollSema, intrman CpuSuspendIntr / CpuResumeIntr, sysmem
AllocSysMemory / FreeSysMemory, loadcore RegisterLibraryEntries, sysclib (memcpy / memmove / memset / strcpy / strlen /
strncmp / strchr / strtok / strtol / toupper / sprintf), stdio printf, ioman open / close / read / lseek, cdvdman
sceCdRead / GetError / Sync / DiskReady / Status / Callback, sifman / sifcmd (SifInit / CheckInit, InitRpc,
RegisterRpc, SetRpcQueue, RpcLoop, GetOtherData), timrman (AllocHardTimer / SetTimerHandler / SetupHardTimer /
StartHardTimer). No library name / ordinal and no register context on that path: the emulator (`IopEmulator::Impl`)
implements `IopImports` on typed functions of the HLE modules (`IopKernel::createThread` ... `IopTimrman::
startHardTimer`, moved out of their switch cases), and the register dispatchers the IRX stubs reach (PS2X_IOP_IRX=ON
only) read a0-a3 / gp / the stack and call the same functions, so both paths have one implementation. A blocking import
(SleepThread / DelayThread / RpcLoop) takes the calling thread's `IopContext` only to mark it yielded. printf / sprintf
take their variadic arguments as a C++ list (an argument the format reads beyond the list prints 0: only the boot
printf that iopn37's `stack_arg_ram_reads=1` counted, a log line). SMPD's reader / CD thread pieces, computed as data
before they are applied, end with a typed import id (`RImp`: Delay, TimeLow, Close, Lseek, Read, CdRead, CdSync,
CdError, CdReady, CdStatus) instead of a library name + ordinal. `IopNativeServices::callImport` is gone; what is
still reached by ordinal with the register context is the native LIBSD (`callLibsd` / `iopNativeLibsdImport`: 989snd's
"libsd" imports, its own C++ module).
Step 5 parts in the same commit: the o32 stack words of the typed calls' fifth+ arguments (printf / sprintf in SMPD's
TOC walk and 989snd's error report, RegisterRpc's callback / buffer / queue, GetOtherData's mode) are written only with
the IRX code (`iopOracleStackArgs`, iop_context.h: the oracle's IOP RAM as before); the CreateSema / CreateThread
parameter blocks of SMPD's boot helpers and 989snd's thread helper are C++ values (the blocks on the call stack only
with the IRX code). Still IRX-shaped stack data without the IRX code: CpuSuspendIntr's state word (read back by
CpuResumeIntr), USec2SysClock's clock, sceCdRead's mode block, 989snd's CreateSema blocks (one leaves the option word
unwritten: its value is the stack's), the CpuSuspendIntr / boot frames of SMPD's boot tree, the Engine's overlay
frame, the request / loader frames.
PC (port/iopn38, silent, GOW_PC_NOPAD=1): NO_IRX n1 (typed imports alone): gameplay inline / IOP thread / movie 0 989
ERROR, missing_audible 0, irx_reached 0, VPK headers 4 / 4 / 2, `imports missing 0`; its whole IOP RAM at cmd 0x00 and
8 x cmd 0x0a byte-identical to the build before (n0 = gow2-iop 8cf0292 + the NOPAD cherry-picks) but for the timing byte
0x44f88; n2 (+ the parameter blocks): the same results, RAM identical to n1 outside the call stacks 0x1fe000-0x1fff00
(the dropped CreateSema / CreateThread blocks); IRX=ON b1: inline / snd989 + SMPD shadows 180 s / movie 0 989 ERROR, missing_audible 0, irx_reached 0, shadow 0 call mismatches (the same 20 interrupted-tick write lines as before); its RAM identical to n1's outside the thread /
call stacks (the stores iopn37's steps drop without the IRX code).
Console (handheld, FTP): **update_iopn38a** (ext gow2-iopn38-sw 0e6ea82 = gow2-switch 71ed310 + these IOP files and
iopn37's PC-only fb2b0a2 / 8cf0292; main md5 7187a192a4fa96ba8c6700d30b26077e), check r1 `M M 1 2 3 1b Pb Pb 1b` vs
update_iopn37c (port/iopn38/r1): ACCEPT ok x7, irx_reached 0, 0 989 ERROR / OUT OF DATA, missing_audible 0 in every
run, movie ended=1 x2, save / Load / migrated card -> gameplay; `[IOP:native]` total in fights 1b 86 / 86 vs Pb 84 / 87
ms per 5 s (a refactor: no change expected), `[gow-perf]` iop_ms 177 / 178 vs 168 / 186, fight fps (windows from the
23rd) 1b 46.3 / 47.5 vs Pb 42.6 / 47.5. update_iopn38a became the default (gow2-iopn38).
**LIBSD as typed calls + step 5 parts (gow2-iopn39, ext gow2-iop a868547)**: the native LIBSD has no register context
on the native path: `iopNativeLibsd(services, memory, IopLibsdCall, v0, cycles)` (iop_native.h) takes one call as C++
values (`IopLibsdCall`: ordinal, `a[0..4]` in o32 order, the caller's gp for sceSdSetTransIntrHandler, LIBSD 23's
attribute block `attr` by value); the exports are typed functions of that record (iop_native_overrides.cpp `SdCall`,
`sdEntry`: the result is the return value, a setter leaves v0). `iopNativeLibsdImport` is only the register-context
entry of the IRX stubs / LIBSD.IRX overrides (`sdFromRegs`: a0-a3, VoiceTrans's fifth word from the stack, the block
read at a1). `IopNativeServices::callLibsd(IopLibsdCall, v0)` (989snd's stream / loader threads) charges LIBSD's
cycles on the IOP clock as the "libsd" import dispatch did. Every native caller passes C++ values (989snd boot / cmd 0x5a
/ fill thread / Engine apply / stream loader, SMPD's loader): VoiceTrans's fifth argument as `a[4]`, its o32 stack word
(0xb484 / 0x16fe4 / 0x99fc frames) and LIBSD 23's block below sp (the Engine apply, a1 = its address) only with the IRX
code (`iopOracleStackArgs`); without it a1 of LIBSD 23 is 0 (GOW_SND_LIBSDLOG prints `sd 23 <core> 0`).
Step 5 parts in the same commit (all IRX-shaped stack data, written only with the IRX code): CpuSuspendIntr's state
word (`iopCpuSuspendIntr(.., stateAt, state)`: CpuResumeIntr takes the C++ value; 8 sites in 989snd's boot, 3 in SMPD's),
USec2SysClock's clock (`iopUsecToSysClockLow`: 989snd's tick timer, SMPD's timer), sceCdRead's mode blocks (SMPD boot
0x1bc {0x14, 0, 0}, the CD thread's 0x1a5c {1, 0, 0}), the CreateThread / CreateSema blocks of 989snd's 0x74e4 (tick
thread + `sema()`) and of cmd 0x68's four stream threads / five semaphores. A CreateSema block whose option word the
IRX code leaves unwritten passes 0 without the IRX code (the kernel keeps it only for ReferSemaStatus, which no native
code calls); with the IRX code it still reads the stack's word.
Kept as they are: 989snd's RPC-thread CreateSema block at f + 0x18 (it overlaps the RPC queue at f + 0x20, guest data
the HLE fills in place), the RPC server / queue data, SMPD's boot frame tree, the request / loader frames, the Engine's
overlay frame; IopContext still has sp (step 6 not started).
PC (port/iopn39, silent, GOW_PC_NOPAD=1): NO_IRX n1 vs n0 (= gow2-iop b21b310): IOP RAM at cmd 0x00 + 8 x cmd 0x0a
identical outside the call stacks 0x1fe000-0x1fff00 and the timing byte 0x44f88 (thread stacks identical too; the
differences inside are the dropped suspend / block / VoiceTrans words); gameplay inline / IOP thread / movie 0 989
ERROR, missing_audible 0, irx_reached 0, VPK headers 4 / 4 / 2, imports missing 0, stack_arg_ram_reads=0; LIBSD
trace (GOW_SND_LIBSDLOG, 60 s): the first 928 calls (boot, effect attributes, the first transfers) identical but for
LIBSD 23's a1, later order differs by run timing as between any two runs. IRX=ON b1: inline / snd989 + SMPD shadows
180 s / movie 0 989 ERROR, missing_audible 0, irx_reached 0, shadows 0 call mismatches; its RAM identical to n1's
outside the stacks (excl.txt) but for the timing word 0x44f88..8b. (fps of the NO_IRX runs 7 fps for n0 and n1 alike:
the PC was loaded at the time.)
Console (handheld, FTP): update_iopn39a (ext gow2-iopn39-sw 8749c81 = gow2-switch 336e648 + these IOP files, main md5
3ce0a22ab122171699e975dff40a4c93) check r1 `M M 1 2 3 1b Pb Pb 1b` vs update_iopn38a: ACCEPT ok x7, irx_reached 0, 0 989
ERROR / OUT OF DATA, missing_audible 0, movie ended=1 x2, save / Load / migrated card -> gameplay; fight fps (windows from
the 23rd) 1b 45.2 / 49.1 vs Pb 40.6 / 49.4, `[IOP:native]` total 86 / 84 vs 82 / 86 ms per 5 s. update_iopn39b (ext
gow2-iopn39-sw2 bb0f071 = gow2-switch c5e7783 + these IOP files, inputs-ee2 = update_ee2b's; main md5
ce5a59df88bd244f91c69caa21bf0fc6) check r2 vs update_ee2b: ACCEPT ok x7, the same clean results; fight fps 1b 41.9 / 43.5
vs Pb 43.5 / 47.0, IOP native 85 / 87 vs 84 / 83 ms per 5 s (port/iopn39/r1, r2).

**Step 6: no stack pointer without the IRX code (gow2-iopn40, ext gow2-iop 5512fba, diagnostics 8d0afe2)**: `IopContext`
(NO_IRX) has no `sp()`; the kernel's StartThread and `callFunction` set one only with the IRX code. Every address in an
IRX-shaped frame is an `IopOracleAddr` (iop_context.h): with the IRX code a plain `uint32_t` (the R3000's $sp and the
frames below it, as before), without it an empty value whose arithmetic gives itself - nothing can read or write IOP
RAM through it, so a frame word the native code still stored would not build (the compiler is the check). The bodies
take it from `iopOracleSp(cpu)` / give it back with `iopOracleSetSp(cpu, ..)` (both no-ops without the IRX code);
`iopOracleStackArgs`, `IopStackArgs`, `iopCpuSuspendIntr`'s state word and `iopUsecToSysClockLow`'s clock take it;
`IOP_IRX_ONLY(..)` keeps the frame stores. `iopShadowSp(cpu)` (0 without the IRX code) is the shadows' $sp word: they
compare against the IRX code and never run without it. `iopStackArg` / the overrides' `arg()` return 0 (counted) for
a stack argument no caller gave, instead of reading IOP RAM at sp + 16.
What used the stack without the IRX code until now, and what it is now:
- **SMPD's boot frame tree** (0x3050 and its steps, 989snd #48 inside the reader step, the module start 0x3648): the
  CreateSema / CreateThread blocks, the arena's CpuSuspendIntr words, sceCdRead's mode, the TOC walk's frame and #48's
  frame words (+0x70 / +0x74 / +0x7c / +0x40, read only by its IRX error block) are oracle-only; the TOC record name
  (the IRX code's buffer at sp + 0x238: memcpy, terminator, printf("%s\n"), strchr(';')) is a C++ string, its log line
  through `IopImports::printText` (stdio's printf line of a text the native code formatted), the three imports' stub
  cycles counted as before; the buffer only with the IRX code.
- **989snd's module start / boot pieces**: the error report 0x2018 takes its fifth argument as a value (the caller's
  word at f + 0x10 only with the IRX code), the banner's fourth printf value (p + 3, its stack word) is passed (both
  builds print it now; before, the C++ list had three and the line printed 0), the RPC semaphores {0, -, 0, 1} are C++
  values (the option word the IRX code leaves unwritten: 0 without it); the frames of cmd 0x00's init, 0x7a34's stop,
  the external stream start 0xafb8 / play 0xb878 (their wrapper's stack-argument words, 0xafb8's a3 at f + 0x54,
  0xb878's suspend word at f + 0x1c) are oracle-only.
- **989snd's RPC threads 0x18e0 / 0x1a60**: their RPC server / queue data stay guest-visible (the HLE's sifcmd keeps
  them in IOP RAM); addressed from the thread's stack top (`IopNativeServices::threadStackTop()`, the kernel's
  `currentThreadStackTop()`: the $sp the thread's entry starts with), no sp.
- **the request 0x13ae8 / stream loader 0x16c9c / voice transfer 0x170e8 / fill-done 0x1573c / SMPD loader 0x4718
  threads**: their frames are `IopOracleAddr` (their locals were C++ state already: `RThread`, `FThread::local`,
  `LThread`); the request thread's 0x15020 report word (written to IOP RAM until now) and the SMPD loader's
  sceSifGetOtherData receive data (the HLE's src / dest / size words at sp + 0x1c: receiveData 0 without the IRX code)
  only with the IRX code.
- **the tick's Engine overlay frame**: the tick kept no stack data but one word - 0x12e84's refill flag at sp + 0xd8
  (`t4Step`'s `*refilled`) - which is now a C++ bool for the tick's own calls (the IRX caller of 0x1324c still passes
  its word); with that `localLo` / `localHi` (the sp-relative store window) are gone and `iopSnd989Tick` takes no sp.
- cmd 0x68's glue frame, the batch hand-over frame, SMPD's reader / CD thread $sp0 (0x1a5c's mode block), the RPC
  function 0x1878's and the tick thread's frames: oracle-only.
PC (port/iopn40, silent, GOW_PC_NOPAD=1): NO_IRX n1 vs n0 (= gow2-iop a868547): IOP RAM at cmd 0x00 + 8 x cmd 0x0a
identical outside the call stacks 0x1fe000-0x1fff00 and the thread stacks but for the timing byte 0x44f88; the thread
stacks are identical too (the RPC data from threadStackTop at the same addresses), the call stacks differ in 18 bytes
(the TOC name "PART1.PAK" and its counters no longer written); gameplay inline / IOP thread / movie 0 989 ERROR,
missing_audible 0, irx_reached 0, VPK headers 4 / 4 / 2, imports missing 0, stack_arg_ram_reads=0, no frame-return
mismatch. IRX=ON b1: its RAM identical to n1's outside the stacks but for the timing word 0x44f88; inline / snd989 +
SMPD shadows 180 s / movie 0 989 ERROR, missing_audible 0, irx_reached 0, shadows 0 call mismatches (tick 43 772
calls), the same 20 interrupted-tick write lines as before.
**SMPD fn 0b's cost (measured gow2-iopn40, cut gow2-iopn42)**: `PS2X_IOP_NATIVE_STATS` prints `[smpd] fn 0b time ...`
(host time of the prediction per path every 500 calls) and the batch line `w<handler>/<SMPD fn>=<ms>/<calls>(apply <ms>)`
(applyServed's share; `GOW_SND_BATCH_EVERY=<n>` batches per line, default 2000); `GOW_SND_TIMEDIAG=1` adds the sound
engine reads', the setter / stream Engines' and each setter's host time and the setter Engines' overlay table sizes.
Before: console fights 35-39 us per call (the batch's largest item: ~860 ms per 22 k calls in a 2000-batch line).
**Hot spot** (gow2-iopn42, a PC wall-time stack sampler on GameThread - `port/iopn42/winsamp2.py` / `winsym2.py`, dbghelp
StackWalk64 + PDB lines - with `GOW_SND_FN0B_REPEAT=40`, which runs the side-effect-free prediction 40 more times per
call so the sampler sees it): 989snd's pitch apply 0x6a00 (`pitchApply`, for #36 and #38) and the block-sound volume
walk scan the sound's voices with 0xf52c (`nextVoice`), which reloads the voice mask word (+0x18 / +0x1c) for each of
the 48 voices; the store of the sound's +0x14 just before made that 16-byte line dirty, so every reload went through
the byte overlay (four probes per word): ~36 % of fn 0b, the lock / unlock words' overlay probes another ~20 %. Cold
(no repeat), most of the rest was the overlay's first hash probe: the setter Engines worked on **8192-slot tables**
recycled from the tick's overlay (32 KB; the hash spreads a word's four bytes over four cache lines).
**Fix (exact: the same reads, stores, LIBSD calls and cycle counts)** (ext gow2-iop 9d5df42, 6342f6d): `nextVoice`
reads each mask word once per scan (nothing is stored meanwhile); the Engine's dirty filter marks 4-byte words in 8192
bits instead of 16-byte lines in 4096 (a superset filter either way); `r32` of a stored word probes its four bytes
directly instead of four `r8` calls; `IopByteOverlay::acquire` takes the smallest spare table cut to 256 slots (its
zeroed buffer kept, no allocation) and `grow` jumps to a larger spare table at once (one rehash for the tick's big
overlay). `GOW_OVERLAY_POOL=0` restores the old pool order (diagnostic). Proofs (PC IRX=ON, port/iopn42): IOP RAM at
cmd 0x00 + 8 x cmd 0x0a identical to the previous code but the timing byte 0x44f88 (as between two runs of one exe;
gameplay-time dumps, `PS2X_IOP_CMD_DUMP_FROM=<n>` at batch 3000, differ by ~280 bytes between two runs of the same exe
too, so they prove nothing); shadows 0 mismatches (0x68 63 007 calls, the known 20 interrupted-tick lines); inline /
IOP thread / movie 0 989 ERROR, missing_audible 0, irx_reached 0.
**After** (console update_iopn42b, gow2-iopn42 r1, paired with the default update_iopn40a in the same session): batch
fn 0b 29.1 / 29.9 us per call vs 37.7 / 37.8; by path (prediction only) soundSet 24.0 vs 34.6 us, stream 32.0 vs 34.3,
m771cSet 16.4 vs 17.9; the EE thread's iop_ms 142 / 152 vs 167 / 161 per 5 s; fight fps 40.3 / 45.3 vs 42.3 / 40.9
(within the run-to-run spread). PC: soundSet ~10.8 -> ~8-9 us (the PC was never limited by the table size).
**What is left** is spread over the Engine's generic byte overlay (`operator[]` per stored byte, `find` per read of a
stored word, ~100 stored bytes per setter Engine) and the stream path (0x117c -> 0x21b4 -> 0x1660 `streamApply`, the
same setters on a type-4 sound, ~32 us on the console): no single hot spot; the next cut would be structural (a
word-granular store log for the Engine instead of the byte overlay), not a local fix.

## The front lane's control steps by stretches (agent gow2-iopn36, ext gow2-iop 8472cef)
The front lane (the driver's reads answered on the EE thread, "Mixer lanes" above) stepped every active voice sample
by sample: pitch counter, the decoded-sample index (a block header read every 28 samples) and the ADSR envelope, ~160
samples per control step, ~1500 control steps per 5 s, all on the EE thread. `SoundEngine::controlVoiceBulk` runs the
same state in stretches: the samples before the next one whose pitch step decodes a block are pitch arithmetic at once
(`decodedIndex += (pitchCounter + n x pitch) >> 12`), the envelope by its ticks (`envelopeRun`: one exact
`stepEnvelope` sample, then the samples up to the next tick only count, unless the phase check would fire without a
tick); the sample that decodes a block, a tick, a phase change and the end of a voice are stepped exactly as before
(the envelope ends a voice inside a stretch: the pitch then goes up to that sample). `GOW_SND_CTRL_BULK=0`: per sample
as before; `GOW_SND_CTRL_CHECK=1`: every control step both ways from the same state, the voice / ENDX compared
(`[snd-ctrl] check`); `GOW_SND_CTRL_TIME=1`: the control steps' time per 5 s (`[snd-ctrl] time`, also on the console).
PC (IRX=ON, silent, port/iopn36/chk_b2.log): ctrl check inline + movie 163 M voice-samples 0 mismatches, lane check
(`GOW_SND_LANE_CHECK=1`) 1.03 M reads 0 mismatches, 0 989 ERROR, missing_audible 0, irx_reached 0; front lane 18-29 ->
3.4-6.4 ms per 5 s, `[IOP:native]` cpu 43-53 -> 30-32 ms per 5 s.
**Console (handheld, FTP, check `M M 1 2 3 1b Pb Pb 1b`, Pb = update_iopn35b)**: update_iopn36a (steps 1 + 2 only,
r1) and update_iopn36b (+ the stretches, r2): every run ACCEPT ok, irx_reached 0, 0 989 ERROR / OUT OF DATA,
missing_audible 0, movie ended x2, save / Load / migrated card -> gameplay. **IOP per 5 s on the EE thread in fights:
`[IOP:native]` total 95-97 (36b) vs 154-156 (36a) vs Pb 152-166 ms, `[gow-perf]` iop_ms 165-176 vs 222-227 vs
210-235** (36b: -38 % / -22 % against the default); `[snd-ctrl] time` on the console 10-18 ms per 5 s in fights.
Fight fps over every window from the 23rd (`[gs-hw-present]`, port/iopn36/fpsall.sh): r2 1b 39.3 / 48.4 vs Pb 43.7 /
41.0, r1 1b 47.6 / 48.0 vs Pb 43.4 / 45.3 (VU1-worker-bound fights, run-to-run spread +-4 fps).

## SMPD 0x7958 and 989snd grain 37: the last IRX paths found by fullcheck (agent gow2-comb4, ext gow2-comb4)
Both ran IRX code on the PC silently; on the Switch (no IRX code) the sound RPC never returns and the game hangs.
- **SMPD 0x7958** (ext 608fd31, `smpdFn` case 0x7958, `GOW_NATIVE_SMPD_7958=0` declines): a vag bank slot freed
  (slot record SMPD 0x9bf4 + 12 a0: +4 address, +8 size into `smpdPoolFree(kind 0)` = the 0x10-aligned pool, no SPU
  guard; state 2 -> 3, else 0; the status to the EE). Reached by a Load from the main menu on saves whose Load frees
  a bank slot (the fullcheck start cards RHOD50 / BOG80): the console default update_comb3 hung at game state 9
  ([runtime-ram.md](runtime-ram.md) "Load from the main menu hung").
- **989snd grain 37** (ext 6d5635c, 0x5808): random goto, label = rand() % (byte 1 - byte 0 + 1) + byte 0, then the
  label grain (type 35) as grain 36 (+0x4a = its index - 1); no label: decline (the IRX reports error 0xc). Found by
  the fullcheck PEGA10 warp (decline `L100037`, batch w1410/2ea0).
- Checks: the PC Loads / PEGA10 warp IRX 0; the 989snd shadow (`GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1`) 0 mismatches
  (port/comb4/fixchk.sh, g37chk.sh). fullcheck now judges `IRXCODE` on any IRX code ([fullcheck.md](fullcheck.md)).

## The SMPD loader's error paths: PEGA10 / PEGA35 IRXCODE (agent gow2-iopnat3, ext gow2-iopnat3 071a72c)
- **What the entries were**: the fullcheck warps to PEGA10 / PEGA35 (`GOW_WARP`, at 60 s, from the base card) load the
  level's banks while the previous level's are still in SPU RAM. SMPD's loader thread 0x4718 (native) parses the bank
  with 989snd #129 (native); on the first piece 0x99fc asks 989snd's SPU allocator 0xfc84 for 0x2f340 bytes and there
  is no record that large: `989 ERROR 32 2f340` (0x20, inside 0xfc84), `989 ERROR 26 2f310` (0x1a, 0x99fc: no SPU
  address), `989 ERROR 18` (0x12, #129: the upload failed), the bank's IOP memory back through the free hook, the context
  cleared, #129 returns 0, the loader's abort #129(0), slot +0 = 0, status to the EE (the game retries: the same slot
  loads later in the level). Each of these steps was an IRX call of the native loader (`IRX: 2 error reports 3 other`):
  989NOMID 0xfc84 with 0xfba4 / 0xfbb4 / 0xfbd4 / 0xfbdc (SPU lock) and 0xfc00 / 0xfc24 / 0xfc74 (unlock), 0x2018 /
  0x2090 (the error report) -> SMPD 0x3604 / 0x3638 (SMPD's error callback = printf), SMPD 0x3a40 (the free hook),
  989NOMID 0x83bc (#129(0)). On the Switch each one hit the fail-soft (v0 = 0), which happens to be the error result
  of most of them; still compiled IRX code, judged IRXCODE.
- **Native now** (`iop_native_smpd_loader.cpp`, `iop_native_snd989_set.cpp`; `GOW_NATIVE_LOADER_ERR=0` = all of it as IRX
  code again, the oracle): (1) `Engine::spuAllocBlock` with `spuNoRamReport` (only the loader's `iopSnd989SpuAlloc(..,
  true)`; cmd 0x3b / fn 1e / SMPD's boot still decline there): unlock, `errReport(0x20, size)`, 0; (2) the loader's
  `err()` reports through `iopSnd989ErrReport` (the Engine's 0x2018: SMPD's 0x3604 printf at once, no stores; a client
  callback other than SMPD's still goes to the IRX code); (3) the free hook as `iopSmpdFreeHook` (the Engine's
  0x3a40, only when [0x1e5f0] is SMPD's and ctx +0x2c / +0x30 are 0; FreeSysMemory still IRX); (4) the abort #129(0)
  when the context state +4 is 0 (0x83fc -> 0x8c00, 0); (5) 0x4330 after the abort as `iopSmpdSpuFree`. A native call
  is an `Op::Resume` (the thread goes on at once with v0 as on the IRX call's return). Stats: `[smpd-loader] ...
  native error paths: <reports> reports <other> other`. Not covered: the abort in another state, 0x10044 failing
  (error 0x1b), FreeSysMemory in the free hook, #15's missing reference (all still IRX calls, none seen).
- **Check mode**: `GOW_SMPD_LOADER_LOG=1` prints per bank `st=` = FNV of 989snd's SPU block table + tree words, the parser
  context + stash count, SMPD's pools 0x8c80 .. 0x8cb4 / 0xa1fc .. 0xa670 and the slot, besides the bank / SPU hashes:
  native vs `GOW_NATIVE_LOADER_ERR=0` must print the same lines (port/iopnat3/pcq.sh steps 1 / 2).
- **PC checks** (exe port/iopnat3/bin md5 7c6863e9..., runs port/comb4/runs/i3*): PEGA10 (i3nat2) and PEGA35 (i3nat) as
  fullcheck runs them: **PASS** (0 compiled IRX entries, irx_reached 0 in every window, `native error paths: 2 reports
  2 other`, the same three `989 ERROR` lines); their `[smpd-loader] bank` lines (incl. `st=`) equal the IRX oracle's
  (i3irx, `GOW_NATIVE_LOADER_ERR=0`, still IRXCODE 187 / 87 as before) line for line (PEGA10 15, PEGA35 16). comb8
  pcq step 3 (989snd shadow, 6 items, i3snd): every class 0 mismatches, fn declines 4c/7148:3 68/3050:1 as before, no
  stops; step 4 (SMPD shadow, 5 items, i3smpd): 0 mismatches in every `[smpd-shadow]` line. Switch package
  update_iopnat3 (main md5 d70fa329ed999f439b8cb57e6c9e6781, not run on the console yet).
- **ATLAS250 (gow2-iopnat4, 2026-12-23)**: comb8's suite judged level:ATLAS250 IRXCODE (989nomid 131, smpd 34): the
  same class through the loader's other no-SPU-RAM path, 0x8208 (a bank with no SPU data left at its end, flag 4:
  0xfc84(0x30d40) fails -> `989 ERROR 32 30d40` + `989 ERROR 26 30d40` (0x1a from 0x8208, its result unused), no 0x12,
  no abort; comb8 counts `IRX: 1 error reports 1 other`). iopnat3's fix covers it (the same `spuAlloc` / `err()`):
  exe port/iopnat3/bin (md5 7c6863e9) through port/comb4/shchk.py (`port/iopnat4/chk0.sh`, run
  port/comb4/runs/i4a_level_ATLAS250): **PASS**, irx_reached 0 in all 25 windows, the same two `989 ERROR` lines,
  `native error paths: 1 reports 0 other` (the 0x20 report is inside the native 0xfc84 and not counted there), bank
  slot 2 logged normally after it. No new code, no gow2-iopnat4 branch.

## SMPD 0x4ac8 error 0x14 and 0x5584's STREAMER KILL: the comb10 fc10 IRXCODE items (agent gow2-irxfix, ext gow2-irxfix)
The comb10 full suite (port/fc10) judged five items IRXCODE: level:PEGA30, boss:Dark_Rider_Griffin, level:SPIR37 /
SPIR38 (batch stop `w13c0/4ac8`, decline L5588) and boss:Zeus_Blade_of_Olympus (`w1410/2ea0`, decline L6930, 13 x). On
the Switch (no IRX code) each one is a lost RPC result. Both paths are now native in `iop_native_snd989_set.cpp`
(ext branch gow2-irxfix = gow2-comb10 3bffa1f + b2878a4 + the follow-up), transcribed from the disassembly (capstone on
port/iop_mods/*.bin, absolute jump targets - module base):
- **0x4ac8 with slot +0 = 0 / -1**: 989snd #11 0x97dc's first test: `0x2018(0x14, 0, 0, 0, 0)` (the Engine's
  `errReport`: SMPD's 0x3604 printf `989 ERROR 20 0 0 0 0`), then its return (v0 = the report's, which 0x4ac8 ignores);
  0x4ac8 goes on as for a real bank (#15, 0x4330 if +0xc, the slot cleared, 0x2a10(1), returns 0). Cycles: 5 (bank 0)
  / 8 (-1) + 3 + 4 + the report + 4. The other #11 errors (0x15 / 0x16: a bank not in the list) still decline.
- **0x5584's eviction (0x5628 .. 0x5768, `smpdEvictStreams`)**, when no run of n free stream slots exists: every start
  s2 = 0 .. 6 - n (stepping over a stream's +0x74 slots) scores min(+0x7c (+10000 when +0x78 & 0x4000000) - prio) over
  the streams in its n slots (0x7ffffff if none); the first start with the highest score > 0 wins; each stream head
  (+0x74 != 0) in its n slots gets printf(SMPD 0x8774 = STREAMER KILL, +0x110, +0x7c, prio) and 0x1764 (the Engine's
  `smpdStreamEnd`), then the normal set-up. **No start scoring > 0** (what the Zeus run actually hit: 13 x `STREAMER
  ERROR OUT OF BUFFERS A_RHDEX4` in the comb10 run.log): 0x5584 calls 0x4d3c six times and returns -1, 0x67e4 prints
  SMPD 0x89ac with the name and returns **-2**, which the three native callers already handle (fn 00's stream path:
  0, fn 0f: -2 + status, fn 1b: -2). Cycles per basic block, as the rest of 0x5584.
- PC checks (exe port/irxfix/bin, built by port/irxfix/pcbuild.sh from the seeded tree port/irxfix/seed.sh; the five
  items one at a time by port/irxfix/chk.sh = port/irxfix/chk.py: fullcheck's card / warp / judge with the stored PCSX2
  frames, the fc10 suite held by port/fc10/hold.req), exe md5 6efa607c (port/irxfix/chk2.out, runs
  port/irxfix/runs/fx2_*): **PEGA30, Dark_Rider_Griffin, SPIR37, SPIR38 PASS, Zeus DIFF** (best-pair mad 10.0; comb8
  DIFF too, the comb10 run was judged IRXCODE before its picture), 0 compiled IRX entries and irx_reached 0 in every
  window of all five; PEGA30 prints the same `989 ERROR` lines as the IRX run (2 x `989 ERROR 20 0 0 0 0`). 989snd
  shadow (`GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1`, runs sh_* / sh2_* / shz1-3_*): 0 mismatches in every class; PEGA30's
  4c count includes its unloads (declines stay at the boot's 3); Zeus: 68 declines 15 on b2878a4 (its 14 evictions
  among them), 1 / 1 / 3 on 6efa607c (runs without an eviction). **Not oracle-checked**: the eviction itself - the native Zeus runs never reach it (the IRX run's
  slower batches filled the six stream slots: 13 / 14 x OUT OF BUFFERS in the comb10 run and the first shadow run on
  the b2878a4 exe, 0 in the native runs and in 3 shadow runs on 6efa607c). Switch recipe:
  `MSYS_NO_PATHCONV=1 wsl.exe -u root -- env PGO=1 bash "/mnt/c/Users/lovas/Claude/God Of War II/port/irxfix/build_bg.sh" update_irxfix`
  (comb10's recipe with its own overlay /root/irxfix-ov, branch gow2-irxfix 6947872; same as port/comb10/build_bg.sh
  apart from the tag / branch / log paths). **Built** 2026-12-24 by sw-pkg (-j1, nice 19, PGO=USE on the two worker
  sources, PS2X_ORACLES=OFF, PS2X_DK_DEBUG unset): package port/switch/out/update_irxfix (same file layout as
  update_comb10), exefs/main md5 **61d8e6a8b52b548b1a7a4ed4e1b94b2c**, log port/irxfix/build_update_irxfix.log, symbols
  port/irxfix/syms_update_irxfix.txt.gz, overlay /root/irxfix-ov 1.4 GB. Not installed, not run on the console.
- Seeding lesson: comb10's worktree had other agents' eenat lot files (ignored `eenat_lot_*.cpp`, `eenat_*.inc`)
  added after the fc10 exe was built; the seed copied them and the runner glob compiled them (C2011 in
  gow2_ee_native.inc). pcbuild.sh deletes them; and CL must stay exactly comb10's (`-FI<builtin.h>`, no /MP), else
  MSBuild sees a new command line and recompiles every TU (the 4.4 GB iopn_989nomid one too).

## Remaining (the order for the next agent)
0. Done (gow2-iopn7): grain 4, SMPD fn 0c / 1c / 1d / 1f (through cmd 0x4c), cmds 0x0b / 0x64 / 0x4e (above). Still
   IRX code, by in-batch declines per 195 s of sndgp (each one hands the rest of its batch to the IRX loop) and by
   dependency - the order for the next agent:
   a. SMPD's streaming core, as one native stream service together with its threads: fn 06 and fn 07 are native
      since gow2-iopn8 ("SMPD fn 06 / fn 07" above: side effects in place, waits outside a thread); still IRX: grain 7's fn 00 (0x2b58, 116: a stream / sound started by name through 989snd #115, strncpy, 0x6a18,
      0x7424, 0x4fd4) and fn 20 (0x2d6c, SMPD's 989snd callback), the stream class stop of the last user
      (0x1f84 / 0x1764 / 0x16ec), 0x68 fn 0f (0x70d8, 16) / fn 0d (0x48e4, 6) (loaders by name), fn 03 (0x7878, 3),
      fn 1e (0x3db4), fn 21 / 22 (0x3560 / 0x35b8); SMPD's stream thread (0x2428 .. 0x24ac, #25 compiled), the CD
      thread 0xda4, 0x5314, its RPC server.
      Done (gow2-iopn10): the reader 0x5900 ("SMPD's reader thread as a native IOP thread" above); the IRX code it
      still calls: the stream callback 0x2080 -> 0x1fac (989snd #49 0x115a4 / #28 0xd668, SMPD 0x1534) and 0x1764.
      Done (gow2-iopn11): that IRX code natively ("The IRX code SMPD's native threads called, native" above: the
      callback with #49 / #28 in two pieces around 989snd's stream loader, 0x1534, 0x1764 inside the threads,
      0x2a10(0)). Still IRX code from the threads: 0x230 (the CD recovery: only when the drive reports an error, never
      on the PC) and the fallbacks (a callee not served). Done (gow2-iopn12): fn 00's
      sound path 0x7424 ("SMPD fn 00" above; 123 of 129 calls per 195 s), inside the Engine for fn 0a's #114 and the
      tick, and in place. Done (gow2-iopn13): fn 00's stream path 0x6a18, fn 20 and 0x68 fn 0f ("SMPD fn 00's
      stream path, fn 20, fn 0f" above; the SIF DMA of the status block as `IopNativeWrites::dma`). Done
      (gow2-iopn14): 0x68 fn 0d's loader-thread path, the SPU RAM allocators (SMPD's pool, 989snd's table #76 / #77),
      fn 21 / 22, 0x71dc, fn 10, fn 02's queue ("SMPD fn 0d, the SPU RAM allocators" above).
      Done (gow2-iopn15): fn 06 inside the Engine (its waits in place from 0x4c), fn 1e, fn 03, lock waits ("SMPD fn 06
      / fn 1e / fn 03 inside 989snd's Engine" above). Next here: 0x68 fn 0b's remaining declines (2 per run, a stream
      method path), 0x68 0x3050 (SMPD's boot), cmds 0x0e / 0x0f (c: 0xfd7c, LIBSD 23 with its attribute block), then the
      loader thread 0x4718 (#129) and 0x4860 (#9).
      Done (gow2-iopn10, after this survey): the CD thread below. Was: the CD thread 0xda4, which is also "the stream thread" (it calls 0x2428 for each of the six streams: the
      hot compiled entries 0x24ac / 0xdd0 are this thread), on the reader's mechanism. Survey (gow2-iopn10, not
      transcribed): loop { WaitSema [0x97b0] (signalled by the alarm handler 0xf50, iSignalSema), sceCdStatus
      (cdvdman:28; the HLE returns 0xa) through the table 0x80c8 (0 -> 0xe0c, 1 -> 0xdfc [0xa19c] = 2, 2 / 6 / 0xa /
      0x12 -> 0xe24: unless [0xa1bc] & 0x40000000, the status block's +0x5ac in {2, 3} (the EE asks for the drive)
      -> 0x230 (CD recovery: 0x504, 0x158, sysclib 14 / 23, printf, DelayThread, sceCdDiskReady) then +0x5ac = 3 or
      0; else 0xe68); [0x8b30] != 0: [0x97b4 + 4 * status]++; [0x8ba8] (a reader CD error) counts [0x8b40], every
      60th: [0xa19c] = 1, 0x2a10(0); then 0x2428(0x4d3c(i)) for i = 0..5 }. 0x2428(stream): an audio stream
      (+0x74, +0x78 & 0xf, & 0x8000000, not & 0x4000000, +0x12c != -1, its group not muted in [0x8e7c]) -> 989snd
      #25 (native: iopSnd989SoundHandle) into +0x12c; 0 -> 0x1764 unless +0x104 == 0xb; else the fade state
      +0x178 by the table 0x8314 (1: +0x17c += 0x888 up to 0x10000 -> state 2; 3: the fade-out step from +0x134 /
      +0x136 / +0x144 (and 0x16c for +0x148 == 1 / 9), 0 -> state 4; both then +0x140 |= 0xc01 and 0x1534 = IRX
      call or the Engine's 0x1534; 4: 0x1764 for a live handle).
      Done (gow2-iopn9): the transfer thread 0x5cb8 ("SMPD's transfer thread as a native IOP thread" above: the
      mechanism below, implemented). Next: the reader 0x5900 (0x5830 / 0x130c pick, 0x1c3c, 0x19cc ioman reads under
      [0xa1b0], 0x1a5c CD reads with DelayThread(40) polls, thbase:43 times, the audio stream callback +0x150 = guest
      code reached by jalr: transcribe its targets or keep them behind a decline), then the CD thread 0xda4 and the
      stream thread 0x2428 .. 0x24ac (the hottest compiled entry). An in-thread DelayThread service is needed for them.
      Survey of the reader for the next step (gow2-iopn9, not transcribed yet): 0x5900 loop = lock("0x87a4"), 0x5830
      (per stream 0x130c state: 0xd / 0xa kept; +0x74 == 0 or +0x78 bit 0x8000000 clear -> 0xc; 0x1ea8; +0x80 -
      +0x100 <= 0 and +0x78 & 0x100 -> 0x1278; ring room min(+0xc - +0x10, +0x1c); +0x70 > 0 -> 0; 0x1f84 for a
      stream without a sound +0x12c (the stream class stop path); 0x1c3c's CD sector distance to [0x8ba0], [0x8ba4]
      count down; it stores +0x104) picks the stream with the state 8 closest to the CD head; none: unlock, WaitSema
      [0xa878], lock("0x87c0"). A read: chunk min(room, +0x80 - +0x100, 0x8000 unless the first read of a CD stream),
      +0x14 / +0x1c / +0x18 / +0x104 = 8, strncpy of the name (sysclib:30, 0x18), WaitSema [0xa884], [0x8db0] = 0,
      unlock, thbase:43, 0x19cc (ioman: WaitSema [0xa1b0], lseek ioman:8, read ioman:6, SignalSema [0xa1b0]; +0x78 < 0)
      or 0x1a5c (CD: DelayThread(40) while the status block's +0x5ac >= 2, 0x1c3c, 0xc0, cdvdman 11 / 13 / 6 / 8
      (sceCdRead / sceCdSync ...), 0x28d4, a printf, DelayThread polls), thbase:43, [0x8dd0] += the time, [0x8dd4] +=
      bytes, SignalSema [0xa884], lock("0x87d4"); [0x8db0] != 0 (cut short by 0x1908) -> the loop; then the totals
      (+0x104 = 0xc, +0x70, +0x100 capped at +0x80, +0x108, +0x2c, +0x10, the reader's object 0xa874 = s0); a data
      stream ((+0x78 & 0xf) == 0) signals [0xa87c] (the transfer thread), an audio stream with +0x150 set and +0x2c >=
      +0x14c: unlock, jalr +0x150 (always 0x2080: +0x150 = 0, 0x1fac = 989snd #49 and #28: these need native 989snd
      entry points, as #29's iopSnd989StopHandle), lock("0x87e0"). Needs an in-thread DelayThread and the CD import
      calls (sceCdRead / sceCdSync through `callImport`, an HLE import until CDVD becomes native).
      The original plan (now the transfer thread's design):
      an override at the thread's loop function (0x5cb8 / 0x5900) as a resumable state machine keyed by the thread id:
      each piece up to a WaitSema / DelayThread is computed Engine-style (stores + the next action, no side effects),
      applied, then the wait goes through the kernel inside the thread; when it blocks, the handler sets $ra to its own
      entry (the woken thread re-enters it; the kernel has already given it the count) and returns with the piece's
      cycles. Shadow: the same piece predicted when the IRX thread passes the previous wait's stub, checked at its next
      import stub (stores, the import and its arguments, cycles). The transfer thread first (0x5c04 pick, 0x2948 = one
      SIF DMA, 0x2a10), then the reader (0x19cc CD / 0x1a5c ioman reads) and the CD thread 0xda4.
   b. fn 10 (0x6f3c, 6: pause / resume of sound groups through 989snd #67 0xee94 / #68 0xf000: 0xedbc / 0xee28 per
      sound and its children, 0x1b1e4 / 0x1b47c the voices, 0x1238c / 0x125e0 the streams; ~500 instructions).
   c. cmds 0x0e / 0x0f (2 each: 0x610 -> 0xde00 / 0x63c -> 0xe1a0, the effect mode and depth per core: 0xde60 with the
      SPU RAM allocator 0xfd7c / 0xfec4 (also needed by the bank loader) and 0x38f4 / 0xe21c (the 0x391c depth ramps)).
   d. The boot commands 0x00 / 0x3b / 0x3c / 0x3e, the loader server 0x1964 (bank load #9 0x80f0), 989snd's RPC
      servers and its stream loader thread (item 0 below), then module start without the IRX (data image only).
   `989 ERROR 55` (seen once per console save run since update_iopn5, never on the PC): SMPD's 989snd error callback
   prints 989snd's error 0x37 = the stream channel step 0x1324c's check at 0x13600 (the voice address s5 below the
   stream's end address +0x6c without the end flag +0x10 & 0x800, then -2: the stream stops). The native channel step
   declines on that path, so the IRX code reports it: a stream that ran out of data during the New Game load on the
   console (CD / loader timing), not a native-code difference (no PC run shows it, shadow 0 mismatches). Watch it.
0. Done (gow2-iopn6): the tick's last fallbacks incl. the effect change (only 0x391c's depth ramps decline), the batch 0x177c as
   one native call with a hand-over to the IRX loop at the first command not served, cmd 0x0a through the Engine
   (`iopSnd989Command`: the place for further Engine-served commands). What the game still runs as IRX code, by the
   RPC traffic of 195 s of sndgp (`rpc` lines of `GOW_SND_LIBSDLOG`, v4 trace; command = table index): boot commands
   0x00 (wrapper 0x310 -> #4 0x72a8 init: LIBSD set-up, 0x7808 the tick thread, 0x1ba1c / 0x1ba6c / 0x1bba8), 0x3b
   (0xffc -> 0xafb8, 307 instructions: the movie / stream voice set-up with sound-DMA channels 0xae34 / 0xaefc and
   LIBSD 26), 0x3c (0x1044 -> 0xb64c, 57: its stop), 0x3e (0x1084 -> 0xb878, 365: its voices, LIBSD 5 / 7 / 8 / 9 /
   18); inside the batches (v7 trace, 7992 batches): 0x68 fn 0b 52 477 / 0x4c fn 1a 14 294 / fn 02 7147 and 0x41 /
   0x42 / 0x4a / 0x4b are native, and since gow2-iopn6 0x09 1398, 0x68 SMPD fn 0a 1325 and 0x4c fn 13 410; not yet:
   0x4c fn 06 459 (0x7148: a stream object, SMPD semaphores), fn 0c 74, fn 07 16, fn 1f 14, 0x68 fn 0f 14 / 0d 6, 0x4e 6, 0x4c fn 10 6 / 03 3 /
   1c 2 / 1d 1 / 22 1, 0x0e / 0x0f 2, 0x64 / 0x0b 1 (each one hands the rest of its batch to the IRX loop); single
   0x4c / 0x68 outside a batch; the RPC servers themselves (0x18e0 registers 0x123456
   with 0x1878, the loader server 0x1964: commands 2 (#9 0x80f0 bank load: 0x7b18 open, 0x8e6c parse and SPU upload,
   314 instructions + 0x7fbc / 0x7c6c / 0x99fc / 0x9dd8 / 0x9e28 / 0x8208 / 0x7bdc, file reads through ioman), 3,
   0x57, 0x59, 0x6a), the stream loader thread (semaphores [0x1efe0] / [0x1efe4], refill lists [0x1efbc] /
   [0x1efc4]). SMPD: its stream thread (0x2428 .. 0x24ac calls #25 compiled, the hottest compiled entry, ~70 k
   instructions per 5 s), the CD thread 0xda4 (cdvdman:28), 0x5314, its RPC server and loaders.
0. Done (gow2-iopn3): console check of b0bc546, merged into gow2-switch; the audio clock (above). Done (gow2-iopn4):
   SMPD fn 0b's object methods, the stream channel step 0x1324c, #38 on type-4 sounds. Done (gow2-iopn5): 989snd's
   whole tick 0x108c4 (above: "989snd's tick 0x108c4 as one native call"; ~99.8 % of ticks served, the rest decline
   to the compiled tick). Next targets: the tick's remaining declines (sounds with children in 0xf1d0, the looping / queued / replacement stream in 0x12e84 (0x16a0c, 0x11ce8's start path
   0x18c1c / 0x113a0 / 0x11ef8, 0x178e8 / 0x125e0), ramp records at a free 0xf728, grains 5 and 24, effect changes
   0xe2c8 / 0x391c), then the RPC side: the 989snd RPC server 0x1878 and the batch 0x177c (commands by
   `tools/iop/snd989_rpcmap.py disc/989NOMID.IRX`; every command the game sends, the per-frame ones first: 0x5a, 0x09,
   the setters already native), SMPD's stream thread (the stream class 0x117c path around 0x24ac), its RPC server and
   loaders (fn 02 / 0b / 1a are native; the loader calls behind 989snd 0x4c's 974 declines). Per 190 s of sndgp the
   game sends 989snd 64 758 x 0x5b (native), 8 398 batches 0x4d (sub-commands 0x41 / 0x42 / 0x4a / 0x4b / 0x4c / 0x68
   native one by one; the batch loop 0x177c itself compiled), 888 x 0x5a (native), 15 x 0x0a and single boot
   commands. A native batch must serve all its sub-commands or none (a decline after applying the first ones cannot
   hand the rest back to the IRX loop): predict every sub-command in one Engine overlay (the 0x41 / 0x4a ... status
   reads see the earlier ones' stores), decline the whole batch if any declines.
1. 989NOMID (989snd) and SMPD as native services at their RPC API level (0x123456 main, 0x123457 loader, SMPD's SIDs):
   GoW1's nat-iop3..9 started this routine by routine (GoW1 docs/sound.md, ext agent/natiop2: status commands
   0x41/0x42/0x4a/0x4b, SMPD fn 02/1a/0b, part of the tick) and did not finish it (weeks of work). GoW II's 989NOMID
   differs from GoW1's by 100 bytes, SMPD more (GoW II reads the TOC through ioman).
2. With no IRX code left: the IOP kernel HLE, run loop and IOP clock go (GoW1 docs/native-port.md "Plan: the IOP OS HLE
   and the guest IOP clock"); the tick and stream refills are driven by the audio output (the audio clock's floor,
   "Audio clock" above, becomes the only clock: no EE grants, no IopRun batches, no watchdog).
   Precondition (gow2-iopn31): zero compiled / interpreted IRX on the console too, not only the PC (the console's
   save / Load / fight content reaches paths the PC pad scripts do not: "Zero IRX code on every boot" above; still
   open after update_iopn31c: SMPD 0x4ac8, whatever its check r2 lists). **Met by update_iopn32b** (gow2-iopn32: 0 IRX
   windows in every console test run: save, fight, Load, movie; one rare decline left: fn 0b on a stream object while
   989snd's lock is held by another thread). What the shipped path then still takes from
   the guest IOP, i.e. the work of this step: (a) **the threads**: every native thread (989snd tick 0x7810, request
   0x13ae8, fill-done 0x1573c, voice-transfer 0x170e8, stream loader 0x16c9c; SMPD reader 0x5900, CD 0xda4, transfer
   0x5cb8, loader 0x4718) is a resumable state machine keyed by its IOP thread id, scheduled by the HLE kernel
   (`waitSemaphoreInThread`, SleepThread / DelayThread, alarms 0x7844 / 0xf50, iSignalSema from the LIBSD transfer
   callback): a host scheduler with the same priorities and the same wake order replaces it; (b) **the RPC servers**:
   EE `sceSifCallRpc` reaches 989snd 0x123456 / 0x123457 and SMPD's servers through the HLE sifcmd and the IOP RPC
   threads 0x18e0 / 0x1a60; these become direct calls of the native handlers (0x1878's command table, the batch
   0x177c) with the reply DMA done by the native code; (c) **module start**: the IRX images stay as data (the native
   code reads 989snd's / SMPD's tables at their module bases: the overrides address everything by base + offset), the
   text is no longer needed once nothing jumps into it; (d) **the clock**: the IOP cycle counts the native code keeps
   (exact against the IRX code since gow2-iopn31) only order the threads and pace the tick; the audio clock drives the
   tick and the refills. The interpreters and the compiled IRX code stay as the PC verification oracles (`GOW_NATIVE_*=0`,
   the shadows, PS2X_IOP_COVER).
   **Done (gow2-iopn33)**: the IRX code itself is out of the shipped build (`PS2X_IOP_IRX=OFF`, "No IRX code in the
   shipped build" above): no compiled IRX module, no interpreter; the IRX images are data only. Still to do: (a) / (b)
   / (d) above - the HLE kernel (already C++, but keyed by IOP thread ids, guest stacks and the run loop's per-PC
   dispatch of the override and import-stub addresses), the RPC servers reached through `executeGuestFunction`, and
   the IOP cycle clock: since gow2-iopn33 driven by the audio output alone after the first audible sample ("The audio clock as the only IOP clock"), the EE grants still run boot, and the IOP cycle counts still order the threads.
   Next steps (each behind a switch, verified like gow2-iopn33's: PC soak + full console check): (1) **direct
   dispatch**: the run loop's `step()` under `PS2X_IOP_NO_IRX` only ever finds an override or an import stub; the
   kernel can call the thread's handler by its resume address directly (no `fetch32 == jr ra` / import-cache lookup
   per entry, the shadow / cover / note2pitch hooks compiled out); (2) **RPC as direct calls**: `IopRpcBridge::
   handleRpc` -> `executeGuestFunction(server.function)` -> the override at 0x1878 / SMPD's servers: call the
   handler with a synthesized `IopNativeCall` and run the run loop only when it returns `jump` (cmd 0x68's glue);
   (3) **boot on the audio clock** too (needs the 989snd server registered before the EE's first call: the
   `989 ERROR 86` case), then no EE grants at all; (4) the threads' `IopCpuState` / guest stacks -> plain C++ state
   (the state machines already keep their locals; the guest stack only carries the IRX frames they emulate). The
   console IOP cost after (2)-(4): ~410 ms per 5 s on the EE thread in fights (update_iopn33b), mostly the native
   handlers themselves (989snd's Engine / tick), not the scaffolding (runCycles calls dropped 17-360 k -> 5 k per
   5 s with the audio clock for -7 %).
   **gow2-iopn34** ("The IOP's cost on the EE thread" above): (1) done as word-indexed override / import tables
   (the per-call hash lookups and the per-byte overlay maps gone; console -25 % IOP time, update_iopn34a); (2) the RPC
   path already calls the native server in the first run-loop step, what remains is the thread settle, kept for its
   ordering; (3) open: boot on the audio clock needs the EE's bind / first 989snd call to wait (run IOP time) until
   989snd's server has registered instead of reaching the stub service, then the reference can be the device's first
   request; (4) open, no measurable cost behind it. Left on the EE thread: the native handlers (~320 ms per 5 s) and
   the inline share of the mixing (`SoundEngine::sync` when the SoundMix worker on core 0 has not caught up).
   **gow2-iopn35** ("Mixer lanes, boot on the audio clock" above): the inline mixing is gone (front / back lanes: the
   EE answers the driver's reads from a control-only lane, the worker mixes everything; console fight IOP time on the
   EE thread -50 %); (3) done: boot on the audio clock with the bind to 989snd running IOP time until its server
   registers - no EE time is IOP time at any point now. Open: (4) the threads' `IopCpuState` / guest stacks (246
   references in the kernel HLE and the import modules; no measurable cost behind it); left on the EE thread ~160 ms
   per 5 s in fights: the native handlers (989snd's Engine / tick, SMPD) and the front lane's control steps.
   **gow2-iopn36** ("The IOP threads without the R3000 model: plan" above): (4) planned as six steps; steps 1 + 2
   done (no instruction model / register file in the shipped build: `IopContext`); the front lane's control steps run
   by stretches (PC 18-29 -> 3.4-6.4 ms per 5 s). Next: step 3 (threads as C++ bodies keyed by handler, a C++ frame
   stack instead of the ra chain / synthetic resume addresses), step 4 (imports with C++ signatures), step 5 (dead
   guest stacks). Note for step 5: the tick's Engine already keeps its stack stores in its overlay only
   (`localLo` / `localHi`, iop_native_snd989_set.cpp: the IRX frames below the entry's sp are never written to IOP
   RAM); the other pieces still write their emulated frames (fill-done / request / stream / loader thread prologues,
   fifth-argument stores at sp + 0x10 for 0xb484 / 0x99fc / 0x16fe4, cmd 0x68's glue) and the import ABI reads stack
   arguments (sifcmd 12 / 17, printf / sprintf varargs) - those become C++ arguments first.
   **gow2-iopn37** ("Step 3 done", "Steps 4 + 5" above): step 3 done (no pc / ra without the IRX code: frame stacks
   of native bodies), the stack-argument half of step 4 and the dead frame stores of step 5. Next, in this order: (a)
   the native threads' locals in their IRX frames into their C++ state (fill-done done in fb2b0a2, PC only; the request /
   loader frames); (b) the parameter blocks passed by pointer (CreateThread / CreateSema, sceCdRead's mode, LIBSD 23's
   attribute block) as C++ values of typed imports (`callImport` keyed by library name + ordinal and the register
   context is the rest of step 4); (c) SMPD's boot frame tree; (d) the Engine's sp-relative overlay frame; then step 6.
   Perf: SMPD fn 0b in 989snd's batches (soundSet / stream paths, ~11.8 us per call on the PC) is the largest native
   cost on the EE thread, then the tick.
   **gow2-iopn38** ("Step 4 done" above): the kernel / HLE imports are C++ functions (`IopImports`, no `callImport`), the
   o32 stack words of their fifth+ arguments and SMPD's / 989snd's CreateSema / CreateThread blocks only with the IRX
   code. Next: the native LIBSD as typed calls (`callLibsd` / `iopNativeLibsdImport`: by ordinal with the context, LIBSD
   23's attribute block), then the remaining IRX-shaped stack data (CpuSuspendIntr state words, USec2SysClock clocks,
   sceCdRead's mode, 989snd's CreateSema blocks, SMPD's boot frame tree, the request / loader frames, the Engine's
   overlay frame), then step 6 (no sp).
   **gow2-iopn39** ("LIBSD as typed calls + step 5 parts" above): the native LIBSD takes C++ values (IopLibsdCall),
   CpuSuspendIntr / USec2SysClock / sceCdRead mode / 0x74e4's and cmd 0x68's thread / sema blocks only with the IRX
   code. Next: SMPD's boot frame tree, the request / loader frames, the Engine's overlay frame (localLo / localHi), the
   remaining sp-relative frame addresses the bodies compute (`t.sp - ...`), then step 6 (no sp in IopContext).
   **gow2-iopn40** ("Step 6" above): done - no IRX-shaped stack data without the IRX code and no sp in IopContext
   (frames as `IopOracleAddr`, the compiler checks that only the oracle writes them). Left: SMPD fn 0b's cost in
   989snd's batches (measured: the Engine's per-call work; "Step 6" above), the tick.
   **gow2-iopn42** ("SMPD fn 0b's cost" above): fn 0b cut ~22 % on the console (37.7 -> 29.5 us per call) - the voice
   mask rescans and the tick-sized overlay tables; what is left is the byte overlay's generic per-byte work (no single
   hot spot). This was the last audio item: see "Audio: final state" at the top.
3. ~~Memory card at the libmc2 level~~ **done (gow2-hw1)**: sceMc2* answered by C++ on a host save store with an
   automatic read-only play.mcd -> store migration, [saves.md](saves.md).
4. ~~The movie display / DMA layer, the scratchpad DMA polling and the FINISH CSR store~~ **done (gow2-hw1)**:
   "Direct hardware calls" below.

## IOP hang closure: bank census, grains 6 / 10 / 12-19, SMPD fn 12 / 16, the IRX fail-soft (agent gow2-iopnat, ext gow2-iopnat)
Work package A of [native-inventory.md](native-inventory.md) (#1, #2, #13's error paths). Branch `gow2-iopnat` (worktree
ext/PS2Recomp-iopnat) off gow2-comb4 e0079f4 (update_comb7's sources), commit 66f3eef.

**Census** (`tools/iop/banks_census.py`, report port/iopnat/census.txt / census.json): every 989snd bank in
disc/PART1-2.PAK and disc_eu/PART1-2.PAK (found by 989snd's file header in front of 'SBlk' / 'SBv2': {version 1 / 3,
< 3, 0x18, header size, data offset, data size}), deduped by header bytes: **172 SBlk banks, no SBv2** (the dubbed
PAKs hold the same banks). For every grain of every sound: its type through 989snd's grain jump table 0x1e49c (45
entries: 12-19 all point at 0x6348 = error report 0x5f), where it runs (the sound's start run, the release run after
its type-43 grain, or the tick: the first grains up to the first non-zero delay), grain 7's (plugin id, function) ->
SMPD offset through SMPD's descriptor (.data 0x8bcc: 'SMPD', 0x23 functions at +0x10), grains 5 / 6 / 8 targets, the
records of 10 / 11; then crossed with the cases of `Engine::grain` / `Engine::smpdFn` (read from the source).
`--ee port/output` adds the EE side: every `lui $a0, 0x534D` call site of the recompiled game, its function index ($a1)
and wrapper (0x2a8a00 / 0x2a8a40 / 0x2a8a88 = 989snd cmd 0x4c with words, 0x2a8ad8 / 0x2a8b10 / 0x2a8b50 = cmd 0x68
with an argument block), crossed with the 0x4c / 0x68 paths that serve natively.
- Grain types in the data: 1 4 5 6 7 8 9 10 20-41 43 44. **Not native before: 6 (10 grains, 5 banks), 10 (2 grains, 2
  banks)**, grain 7 SMPD **fn 16** (3 grains, 1 bank). Never in the data: 0, 2, 3, 11, 12-19, 42. Grain 7 calls SMPD
  fn 00 (1880 grains, all in start runs except 19 in the tick), fn 20 (8, start), fn 16 (3, start): the start runs are
  SMPD fn 0a's sounds (the Engine runs them with `inTick`) and their grain-5 children; 2 grain-5 grains sit in release
  runs (a child started inside a stop: its fn 00 would decline when the stop comes from outside the tick).
- EE side: 23 (cmd, fn) pairs; **not native before: 0x4c fn 12** (0x0008, 1 site), **0x4c fn 18** (0x3480, 2 sites
  0x17d1d4 / 0x17d22c: pause / resume of a sound object), **0x68 fn 1b** (0x6fa4, 3 sites 0x1daaec / 0x268950 /
  0x268a78: a preloaded stream opened by name).
- Total: **6 reachable non-native paths, 4 made native** (grains 6 / 10, fn 16, fn 12); grains 12-19 (not in the data)
  native too. Left: fn 18, fn 1b (below), covered by the fail-soft.

**Transcribed** (exact, cycles per IRX instruction on the path, +1 per import stub, from the listing):
- `errReport` = **0x2018**(code, a1, a2, a3, e): [0x1e054] = SMPD 0x3604 (set by SMPD's start through #100) ->
  printf(SMPD 0x8524, ...) (10 + 28 cycles); no callback: printf(0x1d60c) unless [0x1e578]; another callback declines.
  The printf goes through the HLE import at once (no guest-visible state).
- **Grain 6** (0x60ac, `grainStopChild`): lock 0x1f; the record (grain data + word 0 & 0xffffff): +0xc >= 0 the template
  index in the own bank, else the name +0x10 via 0xd8d8 in every bank then in the own bank (none: printf 0x1d650 unless
  [0x1e578], unlock, 0); then **0xf46c** (`stopChildOf`) until 0: the first child of the sound (+0x2c, next +0x30) with
  +4 == the template is unlinked, +0x28 = 0, `soundStop(child, 1, 0, 0)` (0xf1d0); unlock; 0.
- **Grain 10** (0x61d0) + **0x1cbac** (`duckerSet`): ducker i = s16 record +0 (< 4 unsigned) of the table 0x26aa8
  (0x18 bytes) = {s16 +2, +4, +8, +0xc, +0x10, 0x10000}, then +0xc / +0x10 = (0x10000 - +8) / max(1, (w * 30) >> 16),
  at least 1. The census records: i 0, +2 0xd, (0x5f3b, 0, 0xcccc, 0x13333) and (0xa, 0x8000, 0x9999, 0x10000).
- **Grains 12-19** (0x6348): error report 0x5f (type), -1.
- **SMPD fn 16** (0x2d5c) and **fn 12** (0x0008): return 0 (4 / 2 cycles), cases of `smpdFn` (grain 7 and cmd 0x4c).

**Not transcribed (reachable; the fail-soft turns them into a lost command):**
- SMPD **fn 18** 0x3480(h, on): h == -1 -> 0; an SMPD object (0x4da8) -> its vtable slot 2 (+0x10 this delta, +0x14
  function): stream class 0x119c (+0x78 bit 0x1000 = on; was set and now clear with a live +0x12c -> 989snd #28;
  #27 is never reached there), 0x2694 / base class 0x26e4 / 0x4fc4 (nothing), 0x771c's 0x7804 (#27 / #28 of +8);
  no object: #27 (on) / #28 of h. Needs 989snd **#27 0xd5c8** (lock 0x50b; stream 0x1238c, other types 0xec28 ->
  0xedbc(sound, 1)) and #28's block-sound path (0xee28; `resume28` serves streams only).
- SMPD **fn 1b** 0x6fa4(size, args): fn 0f with flags | 0x4000000 (a preloaded stream) and priority args +0x1c; on
  success +0x78 |= 0x8000000 and 0x2a10(1), else -2 (no status). `smpdOpenByName` (0x67e4) declines every preloaded
  stream (0x6530's name compare), so this needs 0x65f8 / 0x6530 transcribed first.
- Grain 7 fn 00 / fn 20 outside the tick / fn 0a's #114 (`inTick` false: the 2 release-run children above).
- CD error paths (#13): "STREAMER ERROR MISSING FILE" in 0x6a18 (`smpdStreamByName`'s two declines: 0x1710 under the
  lock, then at 0x6c3c: [0x8e70] < 0x100 -> printf(0x89e0, name), strncpy(0xa888 + 9 n, name), [0xb188 + 4 n] = 0,
  [0x8e70]++; 0), SMPD's CD recovery 0x230 (CD thread, drive error status only), 989snd's loader RPC 0x1964.

**Second batch** (ext dd78ee5, Switch package update_iopnat2; cycles from the listing, +1 per import stub; each one
with an env switch that brings the old decline back):
- **989snd #27** 0xd5c8 (`pause27`): #28's mirror under lock 0x50b: a stream (type 4) 0x1238c; types 0..2 / 5 -> 0xec28,
  live -> **0xedbc(sound, 1)** (`soundPause`: its children first, no paused check). **#28** 0xd668's block path: live ->
  **0xee28(sound, 1)** (`soundResume`) instead of the decline.
- **SMPD fn 18** 0x3480 (`GOW_NATIVE_SMPD_FN18=0`): -1 -> 0; an object (0x4da8) -> `smpdPauseMethod`, the vtable's slot
  2 (+0x10 delta, +0x14 function; vtables at .data 0x833c / 0x8364 / 0x8640 / 0x8724 / 0x8afc): 0x4fc4 / 0x26e4
  nothing, 0x119c the stream (+0x78 bit 0x1000; #28 of +0x12c when the bit goes from set to clear), 0x7804 (#27 / #28 of
  +8), 0x4528 the group (slot 2 of its 8 children's objects, then #25 of its own sound and #27 / #28); no object ->
  #27 (on) / #28 of the handle; returns 0.
- **SMPD fn 1b** 0x6fa4 (`GOW_NATIVE_SMPD_FN1B=0`): fn 0f's flags | 0x4000000, priority args +0x1c, 0x67e4; opened ->
  +0x78 |= 0x8000000, 0x2a10(1), the slot; else -2 (no status). In 0x67e4, **0x65f8**: the first stream with +0x78 &
  0x4000000 whose +0x110 matches the name over strlen(name) characters through **0x6530** (`smpdNameCmp`: sysclib
  look_ctype_table + toupper per byte, stops at a difference / NUL / n) -> +0x78 = flags, then the shared tail 0x68a8
  (`smpdOpenTail`: lock "OpenResourceFile", +0x78 |= 0x8000000, +0x110 NAME.EXT); none -> the open as before.
- **Grain 7 fn 00 / 20 outside the tick** (`GOW_NATIVE_GRAIN7_ANY=0` = tick / fn 0a's #114 only): the functions read
  SMPD's [0x8bc0] / [0x8bb8] / [0x8bbc] as they are (fn 0a resets them, or leaves them set on its early return: the IRX
  code sees the same values), so a grain-5 child in a release run is served.
- **Stream missing file**: 0x632c's **0x64e0** tail (`smpdOpenFailed`; both the movie and the VAG / WAD / VPK path):
  lock "open failed", **0x1710** (0x4f84: +0 = 0; 0x1908 on each of its +0x74 channels, +0x188 apart), unlock, -1;
  0x67e4 with r < 0: unlock at 0x69ec, returns r; 0x6a18's **0x6c3c**: -1 and [0x8e70] < 0x100 -> printf "STREAMER
  ERROR MISSING FILE %s" (`printText`), strcpy (sysclib 23) to 0xa888 + 9 n, [0xb188 + 4 n] = 0, [0x8e70]++; returns 0.
- **CD recovery 0x230** in the native CD thread: without [0xa1bc] & 0x40000000 it returns 1 at once (26 instructions)
  -> +0x5ac = 0. With the flag (the SANITY.TXT check: TOC 0x504, sceCdDiskReady, CD read 0x1bc, "GODOFWAR" / "SANITY
  TEST" compares, DelayThread between tries) it stays a guest call. Reached only after a busy drive status (1) or CD
  error 0x31 (0x5540), which the HLE CD never reports (sceCdStatus is always 0xa).
- Not converted: 989snd's loader RPC server 0x1964 (RPC 0x123457: never bound by GoW II's EE, no coverage anywhere;
  a bank loader of ~300 instructions plus its parser for a dead path).
- **Console (2026-12-22, handheld, runtime default clocks, port/iopnat/con1.sh + sess.sh)**: update_iopnat1 c1 Load
  RHOD50 + fight, c2 Load BOG80, c3 Load ZEUS10: LOADCHK ok, ACCEPT ok, irx_reached=0 / failsoft=0 in every window;
  c4 (Load RHOD50 with GOW_NATIVE_SMPD_7958=0): one `[IOP] IRX FAILSOFT at 0x2787c (caller 0x4345c ...)` line
  (failsoft=2: the site reached twice) and the Load reached gameplay (game state 9 -> 11) where update_comb3 hung.
  update_iopnat2 d1 Load RHOD50 + fight, d2 Load ZEUS10, d3 New Game + intro movie: all ok, irx_reached=0 /
  failsoft=0; none of the second batch's paths ran there (no fn 18 / 1b / missing-file `reached` names). Default
  update_comb3 read back (md5 c009ed51...) after every run; montages port/iopnat/{c1..c4,d1..d3}_montage.jpg.
- **In the comb8 candidate** (ext gow2-comb8 fb1ab6b = comb7 + this branch + gow2-vu1vis, update_comb8, 2026-12-23):
  console Loads RHOD50 / BOG80 / ZEUS10 / ATLAS235 and three fights irx_reached=0 / failsoft=0; the PC queue (this
  branch's pcq.sh steps 1-5 + the NO_IRX test) is now part of port/comb8/pcq.sh (history/status-2026-11.md, gow2-comb8).

**Fail-soft** (`iop_emulator.cpp`, PS2X_IOP_NO_IRX builds only, `GOW_IRX_FAILSOFT=0` = the old stop): when a frame
has no native body (IRX code) or its body declines, `irxReachedAt` still counts and prints (`irx_reached=`, the
IRXCODE judge is unchanged), then the frame **returns v0 = 0** to its caller's frame instead of stopping the thread /
call: an RPC server function then replies from its buffer (iop_rpc.cpp: return pointer 0 -> the server buffer), a
batch command's wrapper leaves no reply word and the batch goes on, an SMPD plugin function reports "nothing done".
One `[IOP] IRX FAILSOFT at 0x.. (caller 0x.., thread n, depth d, IOP clock c): returned 0 ...` line per entry address
(256 at most), `failsoft=<n>` in the `[IOP:native]` line. A thread's bottom frame returning still ends the thread
(the tick thread declining as a whole would stop the sound, not the game). The IRX=ON oracle (PC) runs the IRX code
as before.

## IOP-side CDVD as native file reads (agent gow2-snd, ext gow2-snd, inventory #13)
**What it was** (ext gow2-comb8 fb1ab6b): no drive model was left. SMPD's reader / CD thread and its boot code call
`sceCdRead` / `sceCdSync` / `sceCdDiskReady` / `sceCdGetError` / `sceCdStatus` as C++ functions (`IopImports`,
iop_emulator.cpp -> `IopCdvd`, ps2xIOP/src/emulator/imports/iop_cdvd.cpp). `sceCdStatus` is always 0xa (pause),
`sceCdSync` 0, `sceCdDiskReady` 2; `sceCdRead` reads synchronously through `DiscSource` (`ExtractedDisc`: the
`.disc_layout` maps the LSN the game took from its own TOC to a file + offset, `.disc_meta` holds the ISO 9660
volume descriptor / directory sectors SMPD's boot walks, the language overlay and the read-ahead thread for streams;
on the Switch `romfs:/disc-usa` + `sdmc:/switch/gow2/lang`) into a heap buffer, then copies it into IOP RAM
(`writeRam`). The completion callback (SMPD 0x5540) is scheduled 128 IOP cycles later (`kCdvdCompletionCycles`). The
cdvdman ordinal dispatcher and the virtual ISO (a folder without a layout) are reached only by IRX code / without a
layout (PC). The LSNs, the CD thread's polling (alarm 0xf50 -> WaitSema -> sceCdStatus -> the six streams) and the
boot's directory walk are SMPD's own logic (transcribed, item #11), not a drive.
**Cost on the Switch** (existing logs, no new run): CD work is not visible in any frame number. comb8 c5 fights: SMPD
reader 447 CD reads per 2000 reader calls at the menu, a handful per 5 s in fights; `[IOP:native]` total 76 ms / 5 s
of which the reads are a part; no `[audio-low]` / audible gap in the comb8 c1-c5 logs. The known risk is a stream's
first read (not predictable by the read-ahead) on the EE thread under the IOP lock: 45-120 ms SD reads stopped the
audio clock before gow2-nat29 ("Disc read-ahead"); the logs never measured it per read since.
**Native read** (`GOW_CD_NATIVE=1`, default 0 in update_snd1): `IopCdvd::Impl::readNative` reads the sectors from the
host files straight into the destination in IOP RAM (`IopMemory::ramForWrite`, new), no bounce buffer, no second copy;
the same answers as the old path (error 0x30 for a range outside IOP RAM / not written yet or a failed host read, the
callback scheduled as before). A read past the disc's end (`DiscSource::sectorCount`, new: the layout's sector count)
or on a disc of unknown size (an .iso image) takes the old path, which fails without writing. The one difference
left: a short host read (a disc file shorter than its layout entry = a broken install) leaves the sectors read so far
in the destination. `[cd-native] window=.. reads= sectors= host_ms= max_ms= slow8= errors= old_path= | check n bad m`
every ~5 s with reads (and at exit): the CD's cost on the calling thread, per read and its worst case.
**Check mode** `GOW_CD_NATIVE=2`: every native read is redone by the old path from the destination's previous bytes and
compared (return value, error, bytes); `[cd-native-chk] DIFF ...` (16 at most), totals in the `[cd-native]` line.
**Host test** `sh tools/iop/cdnative_test.sh <ext worktree> disc <ops> <seed> [out]` (WSL g++, the real IopCdvd /
IopMemory / DiscSource on the extracted disc; tools/iop/cdnative_test.cpp): a seeded sequence of reads (stream runs of
16-sector refills that hit the read-ahead, random LSNs / counts up to 64, metadata sectors 16-300, file ends, the
disc's end, destinations outside IOP RAM / not written yet, zero counts) with GOW_CD_NATIVE=0 / 1 / 2; per call ret,
error, callback, FNV-1a of the destination. Result: seeds 1, 7, 12345 x 4000 calls: the three outputs identical,
check 3970 bad 0, the independent file oracle (reads inside one file compared with the file read directly) 3342 bad 0.
Negative control: without the disc-end guard the test found the 9 reads past the disc's end whose destination differed
(old: unchanged, native: zeros), which is why the guard exists.
**Console (update_snd1, 2026-12-23, port/snd s1-s5)**: check mode on the intro movie and Loads RHOD50 / BOG80 /
ZEUS10: 7520 reads checked, 0 bad; worst single read 8.3 ms, host read time ~0.1-0.2 % of the EE thread; no audio gap;
fights with GOW_CD_NATIVE=1 vs update_comb8 48.1 vs 47.5 fps (tie). Merge candidate (flag to 1 in a combined build).
