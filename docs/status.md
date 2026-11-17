# Status

## CURRENT CONSOLE DEFAULT (single source of truth)
CURRENT_DEFAULT: update_gpu20m main_md5=4514d018bf0b79baeaa15851b3ae8dc1 source=gow2-switch 734b420 (= 1645c95 + gow2-gpu20 17435db: pulled runs, GOW_GS_HW_PULL default on) on inputs-ee2 (update_ee2b's generated code, lang patch / overlay), port/gpu20/build_sw.sh (BRANCH=gow2-switch); rebuilt main identical to the checked candidate update_gpu20a (same md5); gow2-gpu20 full check f1 (max, M M 1 2 3 1b Pb Pb 1b) + f2 (default clocks, 1b Pb Pb 1b) vs update_iopn42c all ACCEPT ok, raw / pull check 0 bad; fight GSThread -0.5 / -0.9 ms/f, fps unchanged. Previous default: update_iopn42c (md5 c7b02ddd, gow2-switch 1645c95).

LANG_OVERLAY (sdmc:/switch/gow2/lang/, gow2-lang3 2026-11-15, not restored by restore scripts): gow2-lang2's texts + dubbed voices and movie sound from the PAL disc (docs/lang-audio.md); source port/switch/out/lang_eu3/ (make_overlay.py disc <out> --eu disc_eu --movie-langs it,fr,de,es), all 149 files' md5 in port/lang3/lang_eu3.md5. English unchanged (GODOFWAR_nx.toc fbce1a14, R_PERMA_nx.WAD 5edcf418, R_SHELLA_nx.WAD f8a47f69, en_en_nx.layout 50994eae); WADs as before (R_PERMA_<l>_nx.WAD it be946644 fr 1f11e40b de 9a41ebd0 es 664f697b ru ed8c764b, R_SHELLA_ru_nx.WAD 08b439d2); new TOCs GODOFWAR_<l>_nx.toc it fcc1a00d fr 39287b5d de da55629e es fc4af640 ru 88ba5c67, layouts <l>_<l>_nx.layout it 2b59aa84 fr c84686a9 de 14185360 es db672613 ru 4007d551, VOICE_<l>_nx.bin it 1ade8eef fr fe0f8539 de 622b317a es f9974bdc ru d0494e05, <l>_mov/ (31 GOWDUB2 movie dubs each, it fr de es; played only by builds with ext gow2-lang3 3c113e2, older builds keep English movies); before: gow2-lang2's set (port/lang3/con1/lang_before/).

Restore scripts read ONLY this line (`grep '^CURRENT_DEFAULT:' docs/status.md`). The agent that installs a new
default replaces this line (and commits it) before installing. The older "THE console default now" lines in agent
sections are history, not chronological; never pick the default from them.

Acceptance (coordinator rule, 2026-11-12, after update_iopn15b shipped without the master overrides): a build may
become the default only if its console log.txt contains both `[mc2] native save store` and
`[gow2-hw] direct hardware calls: on`. Both come from `port/overrides/gow2_overrides.cpp`; every Switch build must
copy that file into its inputs' `runner/` first (port/hw/build_sw.sh does; a build from an inputs snapshot alone gets
an old copy). `port/hw/console_hw.sh` prints `ACCEPT ok` / `ACCEPT MISSING ...` after every test-build run.

## Where it stands (2026-11-08, setup agent gow2-setup)
GoW II is the main focus now (GoW1 paused). The Switch console is **not** available until the user says so: PC and
WSL only.

Done:
- Disc found (docs/disc.md): only the USA disc SCUS-97481 (+ the Colossus Battle demo) exists on this PC, in the
  D: archive. Copied to `iso/`, extracted to `disc/` with `.disc_layout` / `.disc_meta`.
- Survey (docs/elf.md): same SDK 3.0 libraries and engine lineage as GoW1; SDK code matches by signature, game code
  mostly does not (~17 % of GoW1's game bytes unchanged). 8 of 11 IOP images identical to GoW1 USA; 989NOMID,
  LIBSD, SMPD differ. GODOFWAR.TOC has a new format.
- `ext/PS2Recomp` (own git repo, not a submodule; gitignored here):
  - `gow1-usa-kl` = GoW1's `gow-usa-kl` (7d15a2a, the PC port head),
  - `gow1-switch` = that + a snapshot of GoW1's WSL Switch tree `/root/src-mlang` (e91084c: deko3d GS, native
    VU1 / HLE, IOP thread, Switch runtime, saves, languages; GoW1 `gow_overrides.cpp` kept as reference),
  - `gow2` (checked out) = `gow1-switch`, where GoW II work goes.
  - `out/build-tools`: Release ps2_recomp + ps2_analyzer (MSVC, `-DPS2X_BUILD_RUNTIME=OFF -DPS2X_BUILD_TEST=OFF
    -DPS2X_BUILD_STUDIO=OFF`).
- `port/recomp.toml`: ps2_analyzer output (kept as `port/recomp-analyzer.toml`) with GoW1's hand edits: function map
  `port/functions.csv`, `patches.instructions` emptied (all 89 flagged "self-modifying" instructions are plain `sw`),
  sin/fabs/floor/pow/sqrt/rand left as guest code. Analyzer bindings agree with the signature map
  (`port/sdk_map.csv`) on 350 of 352 shared names (`_sceCd_Poff_Intr`, `kCopy` differ: check).
- **First full recompile works**: 6437 functions, 6362 recompiled, 75 stubs, 0 unhandled instructions, 0 errors,
  12 unresolved-JR warnings (switch tables, fallback entries), `port/output/` 6440 files / 105 MB, 8 s.

Regenerate:

    python -I tools/find_functions.py disc/SCUS_974.81 port/output port/functions.csv
    rm -rf port/output && ext/PS2Recomp/out/build-tools/ps2xRecomp/Release/ps2_recomp.exe port/recomp.toml > port/recomp.log

## Boot work (agent gow2-boot, 2026-11-08)
PC runner on ext branch `gow2`, build folder `ext/PS2Recomp/out/build` (RelWithDebInfo), configured with
`-DPS2X_BUILD_RECOMP=OFF -DPS2X_BUILD_TEST=OFF -DPS2X_BUILD_ANALYZER=OFF -DPS2X_BUILD_STUDIO=OFF
-DPS2X_ENABLE_AGRESSIVE_LOGS=OFF -DPS2X_ENABLE_DEBUG_UI=OFF -DPS2X_ENABLE_IOP_RPC_TRACE=OFF -DPS2X_ENABLE_RUNTIME_LOGS=OFF
-DPS2X_ENABLE_SCCACHE=OFF` (no VU1 microcode / pregenerated dirs: VU1 runs on the interpreter path). Build:
`cmake --build out/build --config RelWithDebInfo --parallel 3 --target ps2EntryRunner > port/build.log` (first full build
~45 min; the runner has no /MP, so memory stays low). Run: `tools/run.sh <s> <name> GOW_WINDOW_BACKGROUND=1 ...`
(minimized, unfocused; log `port/<name>.log`; `GOW_HOST_SHOT=<host frame>` writes `disc/host_shot.png`).

Done:
- GoW1's runner `gow_overrides.cpp` removed from the runner; `port/overrides/gow2_overrides.cpp` registered for
  SCUS_974.81 (tools/sync_runner.sh copies it with port/output). It links without GoW1 hooks (the runtime only needs
  `gowDumpBranchRing`, defined in ps2_runtime.cpp).
- The Switch snapshot did not build with MSVC: GNU `__builtin_expect` / `__builtin_prefetch` (now `PS2_UNLIKELY` /
  `PS2_PREFETCH` in ps2_inline.h) and GNU vector types in the native VU1 (`ps2_vu1_native.h` typed accesses,
  `MacBits`, `lane`): MSVC branches with plain SSE intrinsics (ext 1c5d744, 5602619).
- IOP: the native IRX overrides (`iop_native_overrides.cpp`, mc2_d / sio2man / sio2d / libsd offsets) now apply only to
  the module version they were written for (`moduleHash` = GoW1's text hash), so GoW II's different LIBSD keeps its own
  code (ext 15d57fe). The GoW1 `iopn_*` modules are still compiled in; they run only on an exact base+hash match.
- First boot (no hooks): EE spins in `_sceCd_scmd_prechk` 0x2B67A8 (binding cdvdfsv 0x80000593, which this IOP does
  not serve), called only from sceCdReadDvdDualInfo 0x2B6BF0: GoW1 had the same and answered it in its overrides.
- SDK hooks ported from GoW1's overrides (addresses via sdk_map.csv / `tools/survey/sigfind.py`):
  sceCdReadDvdDualInfo 0x2B6BF0 (layer 1 at 2083872), sceSifLoadStartModuleBuffer 0x2D4850 (GoW1 0x298CE8),
  DelayThread 0x2D06A0, InitTimer 0x2D5428 / StartTimerSystemTime 0x2D5588 (no-ops), scePad2* 0x2B78D8-0x2B7C88 and
  sceVib* 0x2B8080 / 0x2B8100 (pad on the EE from the host backend). Plus `GOW_THREAD_WATCH=<s>` (EE threads).
  sceSifInitRpc / iWakeupThread do not need GoW1's address binding (GoW II's recompile has them as proper stubs).
  The 989snd send-command wrapper is 0x2A7FA0 in GoW II (GoW1 0x26BF28; logging only, not ported).
- Boot args: the Switch snapshot had lost GoW1-EU's SetupThread fix; with argc 0 GoW II (0x1875E0, boot mode word
  0x2D7FE8) takes a host boot and loads no IRX, then spins in sceDbcInit 0x2B6DF0 binding DBCMAN 0x80001300. Now
  SetupThread writes argc 1, argv[0] `cdrom0:\SCUS_974.81;1` (ext f38de98): IOP reboot + all 8 IRX load from
  `cdrom0:\` (sio2man 0x10000, dbcman 0x11000, sio2d 0x16200, mc2_d 0x19000, ds2u_d 0x1DD00, libsd 0x20400, 989nomid
  0x26100, smpd 0x4CD00), 989snd v3.1.7 and the SMPD streamer initialise (ISO9660 sanity read of sector 261 works),
  the pad sockets open.
- IOP natives regenerated from a GoW II dump (`PS2X_IOP_DUMP_MODULES=port/iop_mods`, idents without ";1"):
  `python -I tools/iop/iopn_gen.py port/iop_mods <ext>/ps2xIOP/src/native` (sio2man, dbcman, sio2d, mc2_d, ds2u_d come
  out byte-identical to GoW1's). `tools/iop/native_overrides.txt` now has `hash <ident> <fnv>` lines: GoW1's hand-over
  offsets are only compiled into the module text they belong to. GoW II's LIBSD therefore runs as compiled IRX code
  (no SoundEngine shortcuts yet: re-find sceSdInit & co. by LIBSD's export table for step b).
- First missing target: JALR 0x1890C0 -> 0x185748, a function after one that ends in a branch to a shared epilogue
  (no `jr $ra` before it). `tools/find_functions.py` now also takes J / pointer / code-built targets and any data
  pointer that start with `addiu $sp,$sp,-N`: +67 starts (6504). Recompiled (6507 files).
- `tools/sync_runner.py`: the sync in one Python process (37 s instead of ~10 min for the shell version).
- Run boot5 (6504 starts, all 8 IRX native): IOP fine, pad sockets open, then missing target JALR 0x272138 ->
  0x288468, a vtable `jr $ra` method behind two dead `addiu $sp,+N` words. find_functions `on_boundary` now skips
  nops and dead `addiu $sp,$sp,+N` after a return, and every data pointer to an on-boundary `jr $ra` is a start:
  6542 starts (incl. 0x18A278 = the GS interrupt handler, GoW1 0x182DD8). Recompiled 6545 files.
- SMPD.IRX (GoW II) reads `cdrom0:\GODOFWAR.TOC` with ioman open/lseek/read/close (imports ioman 4/8/6/5, version
  0x104), which the IOP HLE did not serve: `IopIoman` now opens host files through `translateGuestPath` (read-only;
  `PS2X_TRACE_IOMAN=1` logs the calls). (GoW1's SMPD_IOP read the TOC by raw sectors.)
- Run boot6: the TOC read through ioman works (39,000 bytes), then missing target JALR 0x2721C4 -> 0x27F820, again
  a virtual method. GCC 2.x vtables are 8-byte {u16 delta, u16 index; pfn} entries: find_functions now treats a run
  of 3+ {small word, text pointer} pairs in .data/.rodata as a vtable and every pfn as a start (shorter runs only at a
  function-start shape): 6578 starts, 6581 files.
- GoW1 vid hooks found by signature for later (speed / native display, not needed to boot): GS FINISH handler
  0x18A278 (GoW1 0x182DD8), its installer 0x18A328 (0x182E88), display setup 0x18A8B8 (0x183360), vid VSync wait
  0x186D38 (0x17A1D0, prefix match), WaitForDMAComplete 0x186E08 (0x17A2A0, prefix). The frame clock (GoW1 0x17D778)
  was not found. Their game-data addresses (flags, timers) must be re-read from the GoW II code before porting.

## Next steps (handoff from gow2-boot, 2026-11-08)
State: boot7 (6578 starts, ext gow2 31697d2, main 2759a9d + this commit) runs without any missing target for 75 s:
all 8 IRX run native, the TOC is read, the pad sockets open, but nothing is presented yet (host shot magenta =
no GS frame, `port/boot7_host_shot.png`). The main thread (no wait, EE thread 2 = 0x2B8CC0 dormant) polls a state
machine in 0x18CF70: state word 0x2D8130 (1/2/3), timer from COP0 Count (0x2D7780/84), calls 0x18CE38, 0x14B248,
0x179228 / 0x179078, 0x18D6D8 / 0x18D738 (a ring of 0x20-byte records at 0x32F758, a buffer object at *0x2D8168).
It looks like the boot movie / stream reader waiting for data (compare GoW1's movie hooks 0x188B80 stream service,
0x18A788 video ring write in the old gow_overrides.cpp, ext branch gow1-switch; GoW1 docs/fmv.md).
1. Find what 0x18CF70 waits for: `GOW_EE_SAMPLE`, `PS2X_TRACE_RPC=` (989snd 0x00123456/7, SMPD's SIDs),
   `PS2X_TRACE_CDVD=1`, `PS2X_TRACE_IOMAN=1`; a JALR through *0x362CA0 (vtable +0x8C / +0x94) feeds s6. If it is the
   movie: either make the stream deliver (SMPD reads, sceCdRead, IPU) or skip movies first (GoW1's GOW_SKIP_FMV
   hooks, re-found by signature) to reach the title.
2. GS: nothing reached the GS yet. The vid hooks are located (status above) if VSync / FINISH waits stall later.
3. Sound: GoW II LIBSD runs as compiled IRX (no SoundEngine hand-over); re-find the libsd entry points through
   LIBSD's export table and give `iop_native_overrides.cpp` GoW II offsets + hash (native_overrides.txt `hash` lines).
4. Build cost: every new function start changes `ps2_recompiled_functions.h` (in the runner PCH) = full runner
   rebuild ~40 min at `--parallel 3`. Batch function-map fixes; consider dropping that header from the PCH.
5. Free RAM was 5.5-8 GB (a foreign qemu holds 8.4 GB); the runner build has no /MP and stayed well within it.

## Boot work (agent gow2-boot2, 2026-11-08)
- **The 0x18CF70 "hang" was a frozen COP0 Count.** 0x18CF70 is the resource loader's step (state word 0x2D8130:
  1 = open pending, 2 = reading records, 3 = record payload), called in a loop by the loader 0x18D528 / 0x1EAAE0 together
  with the 989snd pump 0x17F578 (which runs the batch callbacks, e.g. 0x187808 that fills the stream handle at
  0x32F740 when SMPD answers an open). Each step polls `mfc0 Count` for a ~0.5M-cycle budget (64-bit with the wrap
  counter 0x2D7780/84) and only returns when it runs out. The recompiler read Count from `ctx->cop0_count`, which
  nothing advanced, so the first step never returned and the open callback never ran. Fix (ext 7735a50): generated
  `mfc0 Count` = `ctx->cop0_count` (now a bias set by mtc0) + `PS2Runtime::eeCycleLow()` (low 32 bits of the EE guest
  cycle). Only one GoW II function reads Count.
- Loader record handlers (0x18CC00 registers them by type with 0x18D988): type 0x15 = 0x18CB68 (sets the
  "no-time-budget" flag 0x2D8170), 0x16 = 0x18CBE0 (clears it).
- SMPD protocol so far (989snd sid 0x123456, cmd 0x68 / batched 0x4D, plugin 'SMPD'): fn 1 init (EE status blocks
  0x338500 +0x40 and 0x338540 +0x5C0, word 0 = sequence counter), fn 0xF open by name ("R_LglScA", "R_PermA",
  flags 0x10000210), fn 6 fill EE buffer (0x3DD2C0 / 0x3FD2C0, 0x20000 each, by SIF DMA), fn 7 close, fn 0xD load sound
  bank from EE memory ("SBP_general"), fn 0x1F / 0x1D (startup). Disc reads are 16-sector cd reads into an IOP ring
  0xBCE90..0x11CE90.
- **First picture (boot8)**: the "Sony Computer Entertainment presents" legal screen, `port/boot8_host_shot.png`.
  It then stops: the EE loops in the loader (0x1EAAE0 / 0x18CF70, state 2) after SMPD fn 0xD "SBP_general" (sound
  bank load into SPU RAM); no more disc reads. GoW II's LIBSD ran as plain compiled IRX code, whose SPU2 DMA never
  completes on this IOP. Next fix: hand GoW II's LIBSD to the native SoundEngine like GoW1's: the same 16 entry points,
  offsets from LIBSD's export table (same export numbers; sceSdVoiceTrans now takes size from the stack like the
  native code expects), bus setup 0x1550 by signature. `tools/iop/native_overrides.txt` now has one `hash` group per
  module version (iopn_gen.py reads offsets per (ident, hash)); `iop_native_overrides.cpp` has the GoW II rows.
- **Title screen reached (boot11, `port/boot11_title.png`)**: main menu (New Game / Load / Options / Treasures) drawn
  by the native GS renderer, 695 disc reads in 120 s; the main thread is in the frame loop (vid VSync wait 0x186D38).
  Steps after the legal screen: the LIBSD hand-over above made the bank load finish (ext db089d8), then a missing
  target JALR 0x14D8FC -> 0x280FE8 (a DMA-tag end routine reached through a draw-callback list; the code before it is
  a block of `lw $v0,X($v0); nop` fragments with no `jr $ra`, so no rule sees a boundary): `port/extra_starts.txt`
  (read by find_functions.py) lists such run-time starts; 6579 starts.
- Not checked yet: sound output, intro movie (the boot went legal screen -> title without one; GoW II may play the
  intro only on New Game), pad input in the menu, speed.
- Diagnostics: `GOW_PEEK=<hex addr>[:<words>],...` prints guest words with every `GOW_THREAD_WATCH` line;
  `PS2X_IOP_TRACE_DMA=1` (IOP -> EE SIF DMA), `PS2X_TRACE_RPC=123456`, `GOW_CD_TRACE=1` are the useful boot traces.
- Build: cmake is not on PATH in Git Bash: `"/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/
  CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"`. A ps2_runtime.h change rebuilt the runner in 20 min at
  `--parallel 3` (6.4 GB free RAM). Moving `ps2_recompiled_functions.h` out of the PCH would not avoid that: every
  generated file includes it directly; only per-file callee declarations from the recompiler would.

## Estimate (rough, by analogy with GoW1; agent-days of focused work)
Carries over unchanged: recompiler + its fixes, EE runtime, DiscSource / HLE cdvdman, native pad / memory card /
SIF chain (identical IRX), native GS renderer (PC GL + Switch deko3d), FMV (libmpeg2, same PsIIShlMpeg 1230),
Switch toolchain, NSP packaging, per-account saves logic, test tooling.
Needs porting: game overrides (every address), 989NOMID / LIBSD / SMPD native IOP (regenerate + recheck protocol),
TOC/WAD tools, VU1 captures + regenerated native VU1 (one program family changed), game-specific GS/VU1 fixes,
languages (USA disc only: English unless another disc appears), save format (title id SCUS-97481).
- (a) boot to title on PC: 2–5 days (runner without GoW1 overrides, regenerated IOP, first missing targets).
- (b) playable on PC: 2–4 weeks (game hooks re-found, rendering / sound / movie bugs, VU1 native for speed).
- (c) Switch package: +1–3 weeks after (b) (build env exists; speed work toward 50–60 fps is the open-ended part).

## Play work (agent gow2-play, 2026-11-08) - handoff
- **Test tooling**: `tools/pad_run.sh <s> <name> [ENV=..]` runs the PC build minimized without focus
  (`GOW_WINDOW_BACKGROUND=1`, ported from GoW1 into ext ps2_runtime.cpp; the ShowWindow helper sits in
  ps2_pad_rumble_win.cpp so the unity lists stay unchanged), `GOW_PAD_TEST=1` + `GOW_PAD_GUION="15:x,25:x*0.3,30:lup*4"`
  (scripted pad 1, English or GoW1 Spanish button names, sticks), `GOW_PAD_CAPTURAS="t1,t2"` (presented frames ->
  port/<name>/gow_pad_test_<n>.png), `GOW_FPS_LOG=<s>` (`[gow2-fps]`: game frames/s from the vid VSync wait 0x186D38 +
  pad reads/s). All in port/overrides/gow2_overrides.cpp (padTestApply, gow2VsyncWait). tools/eedis.py (disassembly of
  port/output), tools/ppm2png.py, tools/vifbad.py (reads `GOW_VIF_BADDUMP` files), tools/prof/muestrear.exe (sampling
  profiler, built from GoW1's ref copy: `muestrear <pid> <s> 6 25`).
- **Verified**: pad works in the menu (X on New Game -> "Choose Difficulty", X -> Spartan starts the new game:
  camera zooms on Kratos, port/play2_sheet.png, port/play3_sheet.png). Title shows at ~10 s.
- **Speed**: title/menus ~5.4 game fps, ~3.8 after New Game (RelWithDebInfo, PC). Profile (port/prof1.prof): ~80 % of
  the game thread in the VU1 interpreter (stepInterpreted / execUpper / FMAC flags): GoW II has no captured /
  native VU1 programs yet (plan.md "VU1"). This is the main speed lever.
- **Blocker (open)**: ~25 s after choosing the difficulty the intro movie starts (`[MPEG:AddCallback]` type 1 0x192BA8
  Nodata, type 4 0x192CE0 Background, type 0 0x192D18) and the main thread hangs in 0x18ADD0 (spins while
  0x2D8104 == 1, waiting for the GS FINISH interrupt 0x18A278 that sets it to 2) called from 0x14E380 (flip-time
  list kick: buffer *0x364004, list stack 0x3632E4/0x3632E8, list pointer *0x3636E8, open tag *0x363FD8, list start
  *0x363FDC; 0x14CF60 opens a cnt tag, 0x14D440/0x14D468 open/close DIRECT, 0x14D000 closes the tag, 0x14D2E8 selects a
  buffer). FINISH never comes because the VIF1 chain is corrupt: tag 0x56B500 (the frame tail "MARK 0x1234, DIRECT 2,
  FINISH") is OR-ed with a wrapped qwc (0x1FFA94BF) by 0x14D000 called from the menu drawer 0x126148 (via vfunc
  0x126EB0) with list pointer 0xD4.
  Cause found with `GOW_DL_DIAG=1` (ring of list calls with the R5900Context, printed at the first bad close): two
  EE contexts of thread 1 interleave. One context runs 0x126148 and is suspended inside its 0x14CF60 call (0x126420);
  the other runs the flip 0x27F8F8 -> 0x186E08 -> 0x186C48 -> 0x14E380 (sets the list pointer to the flip buffer, kicks,
  waits for FINISH) and blocks in the spin; then the first context resumes at 0x126428 and writes into the flip
  buffer state (pointer moved, open tag stale). Nested contexts = GuestInvocations of the scheduler (Interrupt / Alarm /
  GsCallback / HleCall...). Most likely the libmpeg HLE (ext Stubs/MPEG.cpp: dispatchNodataCallback, the background
  callback) runs the game's movie callbacks as HleCall invocations, and GoW II's background callback runs a full game
  frame (draw + flip) while the code that called sceMpeg is itself mid-frame - or the reverse. Not yet confirmed which
  context is the invocation and which kind.
- **Next**: (1) log GuestInvocation push/pop (kind, pc) around the movie start to see which context is which; on the
  PS2 the callbacks run synchronously on the caller's stack, so an invocation must never let the suspended parent
  context run until it completes (check how the scheduler resumes the parent when the invocation blocks in a spin /
  VSync wait). (2) Option: skip the movie first (GoW1 GOW_SKIP_FMV hooks, re-found) to reach gameplay. (3) Then sound
  output, then VU1 captures + native VU1 for speed.
- Diagnostics added: `GOW_VIF_BADDUMP=<file>` (ext: first unknown VIF1 code dumps the chain bytes + the tags of the
  last VIF1 chain), `PS2X_EE_WATCH_MAX=<n>` (ext ee_watch.cpp, default 400), `GOW_DL_DIAG=1` (overrides: list
  diagnostics above).

## Play work (agent gow2-play2, 2026-11-08) - handoff
- **Movie-start hang fixed** (ext 0a720d8): the "interleaved contexts" were the upstream `sceIpuInit` stub running a
  fixed guest address 0x126428 (another game's setD4_CHCR) as an HleCall; in GoW II that is the middle of the menu
  drawer 0x126148. Removed. `GOW_INV_LOG=<n>` (invocation push/pop) found it.
- **Intro movie plays with sound** (docs/fmv.md): the game waits in movie state 10 (0x2D8190) until the level script
  sets 0x33757C (~170 s of in-engine scene at the current speed; `GOW_MOVIE_NOW=1` starts it at once), then plays the
  Rhodes movie (3750 pictures, ~125 s, ~26 pictures/s = 0.87x) and returns to the game. Sound: PSS audio is SPU ADPCM
  (SShd type 0x10, sub-stream 0xA1) -> the stub picks the codec from SShd; the game's deinterleave uses scratchpad DMA
  interleave mode (ext cd65fb1, `tryProcessScratchpadDma` MOD 2). Checked with a `GOW_AUDIO_PCM` dump (smooth audio,
  RMS 2-8k) and `taken=N refused=0`. Title sound also produces samples (RMS ~2k).
- **After the movie** (port/play23, `tools/pad_run.sh 420 play23 GOW_PAD_GUION="15:x,22:x,240:lup*15,..."
  GOW_MOVIE_NOW=1`): in-engine scenes with Kratos (port/play23/gow_pad_test_6..8.png); the last two show a flat green
  environment around Kratos (*unverified* whether a scene effect or a rendering bug: PCSX2 lists autoFlush / RT
  readback and bloom fixes for GoW II, docs/prior-work.md). Kratos moving under the stick was **not** confirmed: the
  game was still in scripted scenes at 415 s.
- **Speed (PC, RelWithDebInfo)**: title ~5.5 fps, New Game / in-engine scenes ~4 fps (game frames per second from
  the vid VSync wait). Guest time follows executed cycles, so everything (scene scripts, sound) runs at ~7 % of real
  time; only the movie is paced to the host clock. The VU1 interpreter is ~80 % of the game thread (prof1).
- **Next**: (1) speed: VU1 microcode captures + native VU1 programs (plan.md "VU1"; GoW1 tools/vu1/vu1n_gen.py,
  GOW_VU1N_RECORD) - without it every test past the intro takes minutes; (2) reach player control (keep pressing
  through scenes; the cutscene-skip flag 0x2D8194 = 1 from the PCSX2 patch may let X skip scripted scenes) and confirm
  Kratos moves; (3) check the green environment against a reference (PCSX2 screenshot or the ps2-web-recomp notes);
  (4) prior-work leads still to check: recompiler delay slot at the end of a 16 KiB unit, VU clip-flag latency 3,
  exact VU1 status flags (mvuFlag 0).
- Diagnostics added: `GOW_INV_LOG`, `GOW_MPEG_DIAG=<n>`, `GOW_MOVIE_NOW`, `PS2X_TRACE_RPC` short sends/replies,
  `GOW_SND_TRANSLOG`, `GOW_SND_VOICEDUMP=2` (docs/fmv.md "Diagnostics"). Build note: `port/overrides/gow2_overrides.cpp`
  is compiled from its copy `ext/PS2Recomp/ps2xRuntime/src/runner/gow2_overrides.cpp` (git-ignored there): copy it
  (tools/sync_runner) before building. Runtime-only changes relink in ~20 s.

## Web-recomp review (agent gow2-web, 2026-11-08) - handoff
- **ps2-web-recomp read** (MIT, commit 76554ba; docs/prior-work.md "ps2-web-recomp source review", docs/credits.md):
  it has no GoW II-specific code; its GoW II fixes are generic (IOP hard timer, scratchpad dest chain, memory IRX,
  boot path), all already present in our runtime, plus two that belong to gow2-vu1 (VU clip flags 4 cycles after CLIP
  *counting stalls*, their test 9; recompiler delay slot at a unit boundary -> render-list overrun).
- **Ported: PCSX2 pnach support** `GOW_PNACH=<file>` + `GOW_PNACH_SECTIONS` (port/overrides/gow2_overrides.cpp,
  docs/patches.md), data patches only (code patches need recomp.toml + recompile). `tools/pad_run.sh` takes
  `GOW_RUNNER=<exe>` to run a private copy of the runner (so tests don't race another agent's rebuild).
- **Gameplay reached** (port/web1, `GOW_PNACH=SCUS-97481_2F123FD8.pnach "GOW_PNACH_SECTIONS=Skip Cutscenes"
  GOW_MOVIE_NOW=1`, X every 10 s from 40 s, stick up 260-290 s and 310-330 s): the combat tutorial ("Press O for Light
  Attack", HUD with health/magic bars) from ~60 s, fights with soldiers, the camera moves through the Rhodes streets
  while the stick is held; at 400 s a dark screen with near-empty health (*probably* Kratos died; not checked).
  Game frames/s (`[gow2-fps]`, runner built 20:33 incl. gow2-vu1's uncommitted VU1 work): title 60, gameplay 43-52,
  heavier spots 32-34.
- **Baseline without the patch** (port/web0, same exe without the pnach code, same pad script): intro movie ~20-170 s,
  then in-engine scenes **rendered correctly (no green)** (Kratos with lightning, the throne room), gameplay with the
  green layer from ~240 s; gameplay fps the same (46-52). So the patch costs nothing and saves ~3 minutes per test.
- **Open: green layer over the whole 3D scene in gameplay only** (HUD not tinted, scene visible under it; port/web1 shots).
  ps2-web-recomp saw "huge flat polygons" in the same intro and "giant polygons over parts of the screen" in combat,
  caused by culled triangles drawn because FCGET read stale clip flags; prime suspect for us too (VU1 clip latency /
  native VU1 clip programs, gow2-vu1's area), else a GS issue (PCSX2 GameIndex fixes: autoFlush, halfPixelOffset).
- Next: (1) gow2-vu1: check `test 9` pattern in the interpreter and the native clip programs against the green layer;
  (2) 16:9 later via the OSD screen type (their `--widescreen`) or the pnach data + the code patch at 0x234A48 in
  recomp.toml.

## VU1 work (agent gow2-vu1, 2026-11-08) - handoff
Details: [vu1.md](vu1.md). Ext commit a10e070 (branch gow2).
- **Captures**: 989 micro memories (`port/vu1_micro`, git-ignored) over title, New Game, intro movie, post-movie scenes
  (`GOW_VU1_CAPTURA` works only with `GOW_VU1_NATIVE_OFF=1`). vs GoW1: fixed code 405870c1 (GoW1's main version) in 880
  images, a20bd049 in 6, new a34398dc (102, a different program) and d501c4d9 (movie); 84 % of GoW II's distinct pairs
  occur in GoW1. GoW1's hand-written families match GoW II by code key (`GOW_VU1_NATIVE_RUN=m`, 1.35M runs: 7ab32108
  556k, misc 496k, 6df5c750 202k, 39f38df4 86k, 93febeec 3.6k, 3d0d1206 3k): not enabled (need natcheck against the exact
  engine; they were verified against GoW1's vu1n blocks, which had the MADD bug below).
- **Build** now uses `PS2X_VU1_MICROCODE_DIR=port/vu1_micro` + `tools/vu1/generar_vu1.cpp` (CMake runs vu1n_gen.py too).
- **Exactness**: interpreter recordings (`port/vu1rec/rec_a.rec`, `rec_b.rec`, 11000 runs) replayed bit-exact on the native
  blocks: 1228 differ with GoW1's backend as is, **11 after two fixes** (MAX/MINI denormal operand; MADD/MSUB wide path
  rounding all four lanes once). Left: MSUB product underflow (-0 + MAC U in the exact engine, +0 native). So the native
  blocks are **opt-in** (`GOW_VU1_NATIVE=1`); default = the exact engine's compiled programs (`GOW_VU1C_VERIFICAR=50`:
  6.4M blocks, 0 mismatches).
- **Speed** (PC RelWithDebInfo): interpreter title ~5.5 / scenes ~4 fps -> compiled (default) title 20-25, gameplay 12-14
  -> native (`GOW_VU1_NATIVE=1`) title 60 (cap), gameplay 48-54 fps.
- **Clip timing (ps2-web-recomp test 9)**: `GOW_VU1_SELFTEST=1` -> the exact engine gives both clips (vi2=0x48) when MTIR
  stalls on MFIR: correct. The native blocks agree with the exact engine on GoW II's real pattern (0x1770-0x1798) in all
  recorded runs. Not the cause of the green layer.
- **Green layer over gameplay**: present with the exact engine too (port/exact2/gow_pad_test_2.png, compiled path,
  verified exact) and with the native blocks (port/fps_nat): not a native-VU1 bug, and not the clip-timing case. Leads:
  (a) the exact engine's MAX/MINI flush denormal operands while the hardware compares them as integers (PCSX2 mVU
  `MIN_MAX_PS`; GoW II moves integer 0x400 through MAX into GIF packets, docs/vu1.md) - try hardware semantics in the
  exact engine + compiled + native together; (b) GS side (PCSX2 GameIndex fixes for GoW II: autoFlush, RT readback).
- **Recompiler delay-slot lead**: not present. Our recompiler emits per function (no 16 KiB units); a scan of all 6580
  functions found one ending in a branch (sub_002D2700, a stub: sceSifWriteBackDCache) and no branch into another
  branch's delay slot. A branch whose delay slot lies outside the function gets a NOP slot (function_emitter.cpp
  makeSyntheticDelaySlot) - would be a bug if it ever happened, but no GoW II function has it.
- **Next**: (1) finish native exactness (underflow lanes in maddc's slow path with FTZ off + a U mark for macVal / status),
  replay rec_a/rec_b to 0 differ, then make native the default; (2) green-layer lead (a); (3) natcheck GoW1's hand-written
  families on GoW II recordings (Switch speed later).

## VU1 exactness (agent gow2-vu1b, 2026-11-08) - handoff
Details: [vu1.md](vu1.md). Ext commit 74ec166 (branch gow2).
- **Native VU1 exact, default again**: 0 differences against the exact engine on every recording: rec_a 6000, rec_b 5000
  and four new gameplay recordings (combat tutorial and fights with Skip Cutscenes: rec_g1 .. rec_g4, 28 769 records)
  plus 4000 consecutive gameplay runs (rec_live). Fixes in `ps2_vu1_native.h`: (3) MADD/MSUB underflow / cancellation -
  `maddc`'s test also catches a zero product or sum of non-zero factors and `maddExact` repeats the exact engine per lane
  (replaces maddWide); (4) ADD/SUB/MUL MAC flags - `fcar` (exact O at +-FLT_MAX, U on FTZ-flushed results); MAC U is
  tracked through a flags carrier (`raw` / `q<n>`: a denormal = Z + U). Replay harness: the clip chain is reset per
  record (rec_a's "irreproducible" record 66). New: `GOW_VU1N_RECORD_EXACT=1` (exact-hash recordings from any build),
  `GOW_VU1N_REPLAY_FAMS=<mask>`, `tools/vu1/run_quiet.sh`.
- **GoW1's hand-written families**: all six (3d0d1206, 7ab32108, 93febeec, 39f38df4, 6df5c750, misc) match the exact engine
  in every observable field on the six recordings (39 169 family runs) after two fixes (6df5c750's FastOps pass now
  tracks the underflow test; misc's `max vf4, vf17, vf17` raw copy only with GOW_VU1_HWMINMAX). Only the end-of-run MAC
  and ACC differ, both dead at every run start (GOW_VU1N_REPLAY_LIVEIN on rec_live). **On by default on PC** now
  (`GOW_VU1_NATIVE_RUN=0` turns them off).
- **Speed** (PC RelWithDebInfo, gameplay with the fight pad script, same exe): default (native blocks + families) 43-54 fps, native blocks only 39-48, compiled programs
  (`GOW_VU1_NATIVE=0`) 12-13; title 60 (cap). The exactness tests cost ~20 % of the native blocks' VU1 time (replay
  timing, `VU1N_EXACT_TINY=0` build for comparison); the families win part of it back.
- **Green layer**: `GOW_VU1_HWMINMAX=1` (hardware MAX/MINI in interpreter, compiled programs and native blocks) changes
  nothing visible; the layer is gone in both runs, most likely because of gow2-gs's uncommitted `gs_hw_backend.cpp`
  shuffle change in the tree (the earlier green runs were on the verified-exact compiled path too) (port/hw_nat vs port/base_nat). Switch stays off. Under the switch the engines agree (rec_hw: 0 differ; 14 of 6000 runs
  change with it).
- **Next**: (1) VU1 captures in gameplay (port/vu1_micro has title / movie / scenes only; micro memories without generated
  blocks run on the exact engine) and regenerate; (1b) cheaper underflow test (one per block, exact redo); (2) the native blocks' status register (not maintained; dead in
  rec_live); (3) the large lighter flat polygon over the sky in gameplay (not MAX/MINI; GS or culling, gow2-gs's area).
- **Incident**: at ~23:00 I stopped every `ps2EntryRunner` by image name once (PowerShell `Get-Process ... | Stop-Process`);
  a gow2-gs test run at that moment, if any, was killed. Not repeated.
- Records / replays: with families on by default they are switched off automatically under `GOW_VU1N_RECORD` /
  `GOW_VU1N_REPLAY` (else the replay never starts). Use `tools/vu1/run_quiet.sh` and private exe copies
  (port/bin_vu1/<build>/, git-ignored) for parallel runs.

## GS work (agent gow2-gs, 2026-11-08) - handoff
Details: [gs.md](gs.md). Ext commit 117586d (branch gow2), `gs_hw_backend.cpp` `tryShuffle` only.
- **Green layer fixed (GS side, not VU1)**: the gameplay shadow pass sets G = 127 over the whole frame, counts the
  volumes in G and swaps G/A back through CT16 channel shuffles (temp at fbp 344). GoW II draws those shuffles on
  texel centres (u = x + 8.5, bottom edge 895.4); `tryShuffle` wanted whole numbers (reject reason 9), so the swap was
  dropped and the environment kept G = 127. Now GS sprite coverage / texel rules (ceil edges, floor(u), one 8 px
  offset at both ends).
- **Flat polygon over the sky fixed**: the `A <- Z[15:8]` shuffle then failed (reason 13) because the Z source was the
  last target with ZBP 0x78 (a small bloom target); now the one whose depth was written last. Light shafts fade with
  depth again.
- Verified: dumped gameplay frame has no rejected shuffles; shots `port/gs_fix/` (before / after, not in git);
  fps 45-48 in the combat tutorial (46-51 before), native VU1 default.
- Open: a horizontal lighter band across the sea below the horizon (probably haze; check against PCSX2);
  PCSX2's other GoW II GS fixes (autoFlush for sun occlusion, halfPixelOffset bloom, alignSprite water) not checked.
- Test tip: run from a private cwd (the runner writes `gow_pad_test_*.ppm` and `gs_hw_rt*.ppm` into the cwd).

## GS work 2 (agent gow2-gs2, 2026-11-09) - handoff
Details: [gs.md](gs.md) ("PCSX2's GoW II GS fixes"). Ext commit fbb7512 (branch gow2), `gs_hw_backend.cpp` only.
- PCSX2's GameIndex GS fixes for SCUS-97481 checked one by one. halfPixelOffset / nativeScaling / alignSprite are
  upscaling fixes (at `PS2X_GS_HW_SCALE=1` the renderer needs none); ours runs at 2x, where two were needed:
  - **light blue outlines along every silhouette against the sea, fixed**: the point-sampled T8H fog-alpha pass uses
    texel-centre UVs (u = x + 0.5); at 2x every other host row / column read the next texel, so the fog alpha sat one
    host pixel off the depth. Sprite copies from render targets with non-whole UVs now map 1:1 onto host texels
    (`centreToHost`, `uHostSub`).
  - **bloom up-left of the lights and too narrow, fixed**: bilinear reads of render targets were (s - 1) / (2 s)
    texel off per pass and blurred s times less; the CT24 bloom chain now filters on GS texels (`uRtNative`,
    `GOW_GS_HW_RTNATIVE`), i.e. native-resolution bloom as PCSX2's nativeScaling.
  - alignSprite (water lines) and autoFlush (sun occlusion): no case in the scenes reached (new `GOW_GS_HW_SELFLOG`
    lists both kinds of draw); the water and daytime-sun scenes are not reached yet.
- **Lighter band across the sea: not a bug** (flat sea plane + lamp light cones + bloom; gs.md).
- GoW1: both fixes are gated on GS state GoW1 is not known to use (non-whole UVs on render-target copies; bilinear
  CT24 render-target views). Not run on GoW1 (no GoW1 runner built).
- fps (same pad script, t 85-165 s, sequential runs): before 52.0 mean (47-55), after 51.4 (48-55) and 50.4 (48-52) in two runs; run-to-run spread ~5 fps.
- Shots: `port/gs_fix2/` (outline_before / after, bloom_before / after, before_frame / after_frame; not in git).
- Switch: the deko3d shaders (`gs_dk_shaders_gen.cpp`) are not regenerated; they keep the old sampling.
- Next: when gameplay reaches water or sunny scenes, run with `GOW_GS_HW_SELFLOG=40` and check the alignSprite and
  autoFlush cases there (PCSX2 issue 5427 screenshot: the sun glow shows through a pillar as blocks).

## Playability check (agent gow2-play3, 2026-11-09) - handoff
Details: [play.md](play.md). Ext commit 7f0beae (register_functions.cpp); overrides in port/overrides/gow2_overrides.cpp.
- **Works**: Kratos is under player control (walk / light + heavy attack / jump / pause-Power Up menu, port/pl2);
  sound in gameplay (music + SFX, native sound engine); 600 s of scripted play on Mortal without crash or hang: the
  balcony arena is cleared, Kratos reaches the barred gate (R1 prompt) and the lion-statue hall (port/pm1); end to end
  without Skip Cutscenes (scenes -> intro movie -> scenes -> combat tutorial at ~190 s, port/ns1 / ns2): no regression;
  memory card found and read (title Load -> "No God of War II Data found", port/mc1).
- **Fixed**: (1) missing target 0x28EFE0 (crash ~105 s into the fight): find_functions' code-built pointer window
  8 -> 16 instructions + every prologue after a return is a start (6585 starts, recompiled); (2) audio underruns
  15-20 % in gameplay below 60 fps and game time behind wall time: `catchUpToWall` before every VSync wait
  (`GOW_FCLK_CATCHUP=0` off; `[gow2-fps] caught_up_fields/s`), now `missing=0`; (3) intro movie at 0.85x with 17 %
  underruns: `catchUpToHost` in the movie loop (0x191BD0), now 30 pictures/s, audio in sync.
- **fps** (PC RelWithDebInfo, native VU1, incl. gow2-gs2's GS edits of 00:30): gameplay 41-57 (arena 46-51, heavy
  spots 41-43), title / menus 60.
- **Open**: (1) saves in game: reach the first save altar (R1 at the gate, then navigate) or a debug hook into the
  save-point menu; then save + load from the title; (2) ~5 full-scale samples/s in fights (mixer clamp?).
- Test tooling: `tools/pad_run.sh` takes `GOW_RUNDIR=<private cwd>` (and `GOW_RUNNER`); give `GOW_PNACH` an absolute
  path then. Private runner copy: port/bin_play/ (git-ignored).

## Switch build (agent gow2-switch, 2026-11-09) - handoff
Details: [switch.md](switch.md). Console not used (unavailable); nothing installed.
- Ext branches: `gow1-switch` d0e99a9 now mirrors GoW1's WSL tree after kx1 (it had moved since the snapshot);
  **`gow2-switch`** (worktree `ext/PS2Recomp-switch`) = `gow2` fbb7512 + `gow1-switch` merged (one conflict in MPEG.cpp:
  both new fields kept) + per-game Switch SD folder / disc ELF (`PS2X_SWITCH_APP_DIR`, `PS2X_SWITCH_DISC_ELF`, empty =
  GoW1) + regenerated deko3d shaders + build.sh `JOBS`.
- GoW II has its own title 0100D0D0600C0000, SD folder `sdmc:/switch/gow2/` (saves `users/<uid>/play.mcd`), own WSL
  tree `/root/src-gow2` and build folder `/root/gow2-switch-build`; GoW1's `/root/src-mlang` untouched (checksums equal).
- Built: `port/switch/out/God of War II.nsp` (8.2 GB) and `port/switch/out/update/` (code-only exefs); scripts
  `tools/switch/build_switch.sh`, `port/switch/nsp/{build_nsp,make_update,make_romfs_links}.sh`, `gow2.json`, icon.
- Next: first console test (switch.md, ask the user first); collect GoW II deko3d draw-variant keys; merge new `gow2`
  work into `gow2-switch` and rebuild with `SNAP=1`; consider bringing the kx1 fixes into the PC branch `gow2`.

## Saves, audio clipping, jump (agent gow2-save, 2026-11-09) - handoff
Details: [play.md](play.md) ("Save and load", "Debug hook", "Audio clipping in fights"). Ext `gow2`: sound_engine.cpp/.h.
- **Save / load works**: debug hook `GOW_DEBUG_SAVE=<s>` opens the save altar's menu (writes mode 1 to 0x2D84C4, which
  the main loop passes to 0x25AA00); format + save + "Save Complete", quit to title (Select -> Quit Game), Load ->
  gameplay, all in one run (port/sv9) and from a fresh boot (port/sv7). Card checked with new `tools/mcls.py`
  (valid superblock, `BASCUS-97481GOWII` directory, 10 changed pages incl. data01.bin + checksum; md5 changes on save,
  not on load). The real save altar is still not reached by play.
- Card location: PC `disc/Mcd001.ps2` (or `GOW_MC0`), GoW1 uses other files; separate save directories anyway.
- **Clipping**: the game's own voice sums pass full scale in fights (both cores, MVOL / AVOL full; PCSX2 clips them
  too). GoW1's kx1 mixer fixes (exponential release step, 64-bit master mix) ported to `gow2` (halved clipping), plus
  an output limiter in `SoundEngine::step` (ceiling 32000, 100 ms release, `GOW_SND_LIMITER=0` off): full-scale
  samples 25.6/s (before) -> 13.3/s (kx1 only) -> 0 (limiter). `GOW_SND_CLIPSTATS=1` for analysis. Right for GoW1
  too (transparent below the ceiling) but not merged there; `gow2-switch` needs the limiter merged (kx1 is there).
- **X jump**: Kratos visibly airborne (double jump, port/svj shots 10-13).
- Test tip: the shared scratchpad was emptied by someone during a run (lost captures and the card); keep run folders
  in the repo (`port/<name>`), not in the session scratchpad.

## First console run (agent gow2-console, 2026-11-09) - handoff
Details: [switch.md](switch.md) "First console run". Logs/shots: port/switch/logs/console1/ (not in git).
- **Installed** on the console (NSP over FTP to sdmc:/nsp, sphaira install from SD; NSP deleted after). GoW II tile with icon.
- **Works** (handheld, max clocks): boot, user picker, per-account save folder `sdmc:/switch/gow2/users/<uid>/`, RomFS
  disc, native IOP, deko3d renderer, **title menu at ~45 s, ~50 fps**; no crash in 3 min.
- **Not tested**: New Game, intro movie, scenes, gameplay/fights fps, play.mcd. The game ignores the remote bot's
  buttons: the runtime reads P1 + handheld, and a wireless white Joy-Con (R) holds P1, so the bot is P2. A merge-all-pads
  runtime change was declined by the user. Next run needs the bot as P1 (other wireless controllers off/disconnected,
  or reassigned in Controller > Cambia impugnatura/ordine), or the user drives the pad.
- **To do from the log**: 11 missing deko3d variant keys (list in switch.md) -> dk_variant_keys.txt + regenerate;
  VU1 program 6df5c750 runs compiled (~1.9 s per 5 s on GSWorker, ~95 % busy): native block for it first.
- Remote close without HOME: botbase pokeMain of the svcSleepThread stub to `svc 0x7` (offsets in switch.md).
- Console left: home menu, nothing running; GoW1 files untouched (exefs main 29807260 B, env.txt, play.mcd unchanged);
  GoW II env.txt / pnach test files deleted. gow2's audio limiter (ext 199ee9b) not yet merged into gow2-switch.

## Switch update 2 (agent gow2-sw2, 2026-11-09) - handoff
Details: [switch.md](switch.md), [vu1.md](vu1.md) "Families on the Switch". Ext `gow2-switch` 0d37b83, a93a642, 1fa9e4c, 74cfa1f.
Console not used; the update is built, not installed.
- **Merged** gow2 199ee9b (audio output limiter) into gow2-switch (the only gow2 commit after ae99160).
- **deko3d**: 12 draw-variant keys added (the 11 from the title-screen log + 200c03 from a PC gameplay run with
  `GOW_GS_HW_STATS=1`), table regenerated: 91 shaders, 79 draw variants, 0 failures.
- **VU1 6df5c750**: ran on the native blocks because the Switch family mask was GoW1's 0x23, and cost ~2x GoW1's
  per run because the exact paths' `long double` is software quad on AArch64. Fixes: `ExactReal = double` in
  maddExact / fcarExact (= MSVC's long double, bit-identical on PC), `FastOps::maddOne` (MADD by vf0w redid 2/3 of
  skin28Loop's passes exactly), Switch mask 0x3F (all six families). A57 instruction-count estimate (aarch64 harness
  under qemu): 6df5c750 -45 % against the old blocks, 93febeec / 39f38df4 now beat the blocks too. Expected title
  screen: VU1 ~4.0 -> ~3.2 s per 5 s, GSWorker ~95 -> ~78 %. Exact on all eight recordings (aarch64 + x86).
- **Input** (bot ignored): the Controller screen shows the bot itself as P1, drawn as a white right Joy-Con.
  Prepared, untested: GoW1 `tools/switch_bot.py pad pro|fullkey6|fullkey15|system|<n>` (usb-botbase
  `configure controllerType`, GoW1 7c2b464; botbase's default is already 3 = Pro, so the type to use is found on the
  Controller screen); runtime P1 of any style + handheld and a `[pad-sw]` log line (ext gow2-switch 74cfa1f).
- **Built** (gow2-switch 74cfa1f, includes ntx's bfd503c; runner snapshot unchanged): code-only update
  `port/switch/out/update_sw3/atmosphere/contents/0100D0D0600C0000/exefs/` (`main` 48 816 577 B NSO, md5 33dc0421...,
  + `main.npdm`); update_sw2 deleted. Not installed. It needs the installed GoW II NSP; copy `atmosphere` to the SD root.
- **Next**: install the update when the user allows (console test: title fps, `[vu1nat-run]` per family, gameplay
  with the bot: `switch_bot.py pad pro`, Controller screen shot, `[pad-sw]` lines); port `ExactReal` + maddOne to the PC branch `gow2` (no-op on MSVC for ExactReal); the native
  blocks' NEON MAC U-flag difference in block 0x2320 (dead state, vu1.md); the GS sprite-sampling fix of agent ntx
  is in update 3.
- Side effect: GoW1's scratch harness folder `/root/vu1h` lost `obj_g2x` / `rt_g2x` (a name clash at the start of this
  work; the GoW1 binaries `g2x` / `g2a` themselves are intact). GoW II's harnesses there are `gw2sx` / `gw2sa`.

## ps2-web-recomp fixes (agent ntx, 2026-11-09) - handoff
Details: [gs.md](gs.md) "Upscaled sprites read the texel of their GS pixel", [credits.md](credits.md).
- **JR / JALR read the current VI** (their 18ad888): nothing to change. `gow2` / `gow2-switch` (and GoW1's trees) have
  read the current VI in JR/JALR since KIexster's `ps2recomp-vu-jump.patch`, with tests; GoW1's prior-work-web.md
  had looked at GoW1's old PAL tree. No VU1 code changed, so no VU1 replay / `GOW_VU1_NATIVE=0` A/B was needed.
- **Upscaled sprites sample the native texel** (their 98d3626 / 2ac268e): `uNativeTexel` + `nativeTexelFor` +
  `coverNative` in gs_hw_backend.cpp, `GOW_GS_HW_NATIVETEXEL` (0 off, 2 even frames). Ext `gow2` 3939fd6,
  `gow2-switch` bfd503c (deko3d table regenerated: 91 shaders, 0 failures; not built, not installed).
- Checked on PC (combat tutorial, Skip Cutscenes, port/ntx_0 off vs port/ntx_1 on, not in git): shuffles, fog against
  the sea and bloom unchanged, HUD unchanged; fps t 100-170 s 46.9 off / 46.6 on (noise). On GoW1 it fixes the intro
  movie's half-bright last row (GoW1 docs/fmv.md).

## Update 3 console run (agent gow2-console2, 2026-11-09) - handoff
Details: [switch.md](switch.md) "Update 3 console run". Logs/shots: port/switch/logs/console2/ (not in git).
- **Input works**: `switch_bot.py pad pro` makes the bot a Pro Controller P1; `[pad-sw]` shows every press.
- **Works on the console** (handheld, max clocks): title (54-58 fps, was ~50), New Game, intro movie pictures, in-engine
  scenes (39-49 / 32-35 fps), combat tutorial with Skip Cutscenes (Kratos visible, no green layer, 28-35 fps, mostly
  30-33), save (format + save) and load. GSWorker 95 % on the title (estimate was 78 %), 97 % in gameplay: VU1 is the limit.
- **Fixed**: the first save ended the program (`std::thread::detach` throws on libnx -> std::terminate), ext
  `gow2-switch` bc9d40f. Built and installed as update 3c (also has `GOW_DEBUG_SAVE`).
- **Open**: intro movie plays at ~0.55x with sound underruns (EE thread busy in the nodata/demux polling round trip, PC
  samples in switch.md); blue blocky shape over the sky in the combat tutorial (Switch only; not ntx's sampling, not the
  native VU1 families).
- Console left: home menu, nothing running; update 3c exefs installed (update 3 itself would crash on the first save);
  test env.txt / pnach / pcs files and the test card deleted; GoW1 files untouched. Bot pad type resets at reboot.

## Switch update 4: movie speed + sky blocks (agent gow2-sw4, 2026-11-09) - handoff
Details: [switch.md](switch.md) "Update 4", [play.md](play.md) "Movie in real time", [gs.md](gs.md) "Blue blocks over
the sky on the Switch". Console not used; update 4 built, not installed.
- **Movie at 0.55x: cause found and fixed (PC-verified).** The game waits for its next picture by polling (demux step
  0x192D20 ~1.4 M calls/s); what it waits for only comes as guest time advances, and the old movie-loop catch-up gave
  at most one field per loop iteration. Reproduced on the PC with `GOW_MOVIE_HOSTLOAD_US=25000` (17-19 pictures/s,
  sound behind). Fix (port/overrides/gow2_overrides.cpp `gow2MovieEndTest`): `catchUpToWall` up to 4 fields per
  iteration; PC: guest 60 VSyncs/s, sound in sync, 30.0 pictures/s with 12 ms or no extra load. Test switches
  `GOW_MOVIE_DIAG`, `GOW_MOVIE_HOSTLOAD_US`, `GOW_MOVIE_CATCHUP=host`. A native 0x192D20 was not needed.
- **Blue sky blocks: candidate fix, unverified on the console.** The blocks are the fog sheet (col 76,102,255) where
  Ad is wrong; 4 x 8 px = one CT16 shuffle unit of the A <- Z[15:8] shuffle. The PC at the Switch's settings (1x, GS
  worker + async finish, VU1 HLE kernels) is clean; the GS code is identical on both branches and the 2x-only fixes are
  off at 1x, so the cause is in the deko3d path. Fix candidate: the Z-source shuffle detaches the sampled depth from
  the destination framebuffer (GL feedback loop) - ext `gow2` 4cd3890, `gow2-switch` 9d69d94; `GOW_GS_HW_ZSHUF_DETACH=0`
  off. PC picture / fps unchanged (1x, 2x).
- **Built**: `port/switch/out/update_sw4/.../exefs/main` 48 815 526 B, md5 5e609c4da9589ee3ab42baa29878b68f.
- **Next**: console run of update 4 (checklist in switch.md "Update 4"); if the sky blocks stay, dump the frame alpha
  on the console around the A <- Z shuffle and compare with a PC dump of the same view.

## Switch VU1 speed (agent gow2-vu1sw, 2026-11-09) - handoff
Details: [vu1.md](vu1.md) "Switch VU1 speed", [switch.md](switch.md) "Update 5". Ext `gow2-switch` 2d3fef9, e372a07 (VU1
only; on top of gow2-sw4's 9d69d94). Console not used; nothing installed.
- **Profile** (update 3c, combat tutorial, per 5 s): GSWorker 4850 ms = VU1 4190 + VIF 640; every run a family:
  39f38df4 1060 ms (18.4 us/run, GoW1 12.0), misc 1910 (0f4641dd `loop0f46` 648 at 34 us/run in the exact per-op form,
  colDiv kinds 11/12 617, particles 241), 93febeec 511, 3d0d1206 251, 7ab32108 108; non-family ~110 (native blocks).
- **Done**: FastOpsF (per-FMAC underflow test replaced by a factor bound, exact by argument + replay) in the skin / lit /
  skin28 / colDiv loops and runLit's set-up groups, `loop0f46` in the fast form, secondMatrix's exact fast path; native
  blocks for the movie program's entry 0x400 (per-fixed-code heads, vu1n_gen.py); `[vu1nat-run] interp steps / exact
  runs` counters. A57 estimate: 39f38df4 -23 %, loop0f46 runs -31 %, 93febeec -19 %, kind 11 -15 %.
- **Exact**: all eight recordings, x86-64 and aarch64 harness: 0 family differences; non-family records: 0 block misses
  (no exact-engine steps) in every recording.
- **Built**: `port/switch/out/update_sw5/.../exefs/main` (md5 505de6bf...), contains update 4. Expected: VU1 ~3840 ->
  ~3190 ms per 5 s, fights ~36-38 fps (from ~33), not 50.
- **Next levers for 50 fps** (VU1 must reach ~2.4 s per 5 s): (1) runLit's per-tag set-up (~20 % of 39f38df4 / 0f46:
  register file through memory, `nrm` on every `V()`; `icsrc.py` on a `-g` harness shows the lines); (2) skinLoopT's first
  pass per call still in the FastOps form (entry f1 x / z stale small values: ~20 % of skin passes, 350 vs 190 instructions);
  (3) kCullClip in the colDiv entries (24 % of kind 11) and the particle program (241 ms); (4) VIF 640 ms on the same
  thread; (5) EE + IOP on core 1 (~3.7 s per 5 s at 38 fps) is the next limit after VU1. Port FastOpsF to the PC branch
  `gow2` (portable, exact on x86 too). Verify on the console first: `[vu1nat-run]` us per family and interp/exact = 0.

## Update 5 console run (agent gow2-console3, 2026-11-09) - handoff
Details: [switch.md](switch.md) "Update 5 console run", [gs.md](gs.md) "Blue blocks over the sky on the Switch". Logs,
shots, frame dump: port/switch/logs/console3/ (not in git).
- **Installed**: update 5 exefs (md5 505de6bf..., read back) over 3c; the icon package v65536 with sphaira ("Skip if
  already installed" On): HOME shows the new icon, the game starts; NSP deleted. The next icon change needs VERSION=131072.
- **Movie fixed on the console**: 29.7 pictures/s (was 16-18), 60 VSyncs/s, sound in sync (constant 0.47 s audio queue
  over the whole movie). Full intro without pnach plays through to the combat tutorial.
- **VU1**: interp steps / exact runs 0 in every window (title, movie, scenes, gameplay). Per-run costs dropped as
  estimated (39f38df4 18.3 -> ~15.5 us, kind21 33.5 -> ~19.5, kind11 -> 7-10), but GSWorker stays 96-98 % in fights
  (families 3200-3750 ms + other entries 500-1000 ms + VIF 570-850 ms per 5 s): fights avg 34-37 fps (3c 33-35), title
  55-59, scenes 38-56. EE 67-80 % in gameplay, 92-94 % in the movie; IOP 10-13 %.
- **Save / load**: format + save + load work (account "Claude", test card deleted). The card write takes ~15 s at 2-7 fps
  (IOP 95 %), as in 3c.
- **Open**: blue sky blocks unchanged (also with `GOW_GS_HW_ZSHUF_DETACH=0`): frame alpha is right before the A <- Z
  shuffle + T8H pass and wrong (35-42 per 4 x 8 unit, PC ~0) after it; next: split the two passes with a dump at the end
  of `flushShuffle`, compare with a PC dump of the same view. VU1 "other entries" (~700 ms per 5 s, non-family) are the
  next VU1 lever besides the ones listed by gow2-vu1sw.
- Console left: home menu, nothing running, update 5 installed, test env.txt / pnach / dumps / card deleted, sphaira
  config unchanged, GoW1 untouched. No build was made (WSL not used).

## Fight fps + memory card (agent gow2-fps, 2026-11-09) - handoff
Details: [vu1.md](vu1.md) "Switch fights", [switch.md](switch.md) "Update fps1", [play.md](play.md) "How the card file is
written". Ext `gow2-switch` 18a6087 (card), c74f51b (VU1). Console not used; update fps1 built, not installed.
- **Cores today** (update 5, fight window, per 5 s): core 0 deko3d GSThread ~2.6 s + SoundMix / log; core 1 EE 3.2-3.8 s +
  IOP 0.5 s (guest_wait 1.1-1.5 s = waiting for the VU1 thread); **core 2 GSWorker (VIF + VU1) 4.85-4.9 s = the limit**;
  core 3 GSStage (gs_ms ~2.0 s) + ChainCopy. Free: ~2.3 s on core 0, ~2.5 s on core 3.
- **Done**: ad23e1a7 family (was ~93 % of the "other entries", 600-800 ms per 5 s on the blocks), maddcM (DEST-lane FMAC
  tests; the biggest win: -14..-23 % on 39f38df4 / 6df5c750 / 93febeec / colDiv), kCullClip deferral (GoW1 patch),
  card writer thread. Exact: all 8 recordings, x86 + aarch64. Expected fights ~36-42 fps, **not 50**.
- **Next levers** (VU1 thread must still lose ~25-30 %): (1) 6df5c750 (~0.8 s after this; skin28LoopT 4.9 M of 12 M) and the
  particle program (17 M per 100 runs, unchanged); (2) runLit set-up + strip1728 / loop2250 (~45 % of an ad23 run: Op form
  through VU1State); (3) 5d7679c3 / 3ee45362 (rest of "other entries", ~50 ms); (4) VIF 0.5-0.6 s on core 2: a VIF
  pre-decoder on core 3 (GoW1's PS2X_VU1_ASYNC lost on per-MSCAL condvar hand-offs; a spinning, chain-ahead decoder was
  never tried); (5) at 50 fps core 1 (EE ~20 ms per frame in fights) becomes the next limit.
- WSL: harnesses `/root/vu1h/g2fx` (x86) / `g2fa` (arm, run with `qemu-aarch64`: binfmt is not registered any more),
  per-family records `/root/g2fps/fam/*.rec`, ad23 records `/root/g2fps/ad23.rec`; scratch scripts were in the session
  scratchpad (gone): chk = `GOW_VU1N_REPLAY_FAMS=3f GOW_VU1N_REPLAY_NONFAM=1 GOW_VU1_NATIVE_RUN=1 <harness> <rec> 1`.

## Sky blocks on the Switch (agent gow2-sky, 2026-11-09) - handoff, open
Details: [gs.md](gs.md) "Console dumps between the two passes", [switch.md](switch.md) "Sky-block console runs".
- **Split done**: the A <- Z[15:8] shuffle is right on the console (smooth); the **T8H fog-alpha pass is wrong per 4 x 8
  px warp** (PC: exact function of the index; console: ~27 % right, the rest whole warps of other values, mostly 42 =
  CLUT[0], i.e. a read of A = 0). Likely a wrong owner pixel computed in `reinterpretTexel` on Maxwell (integer div /
  mod by uniforms, `tab()` R16UI fetches): next, replace `/ B`, `% B` by shifts and test, or write px / py of the T8H
  draw into a diagnostic colour and dump it.
- **Second difference**: inside the fog-sheet polygon the PC has Z[15:8] = 0xFF (Ad 0: no fog), the console a smooth
  0xD0-0xE0 (Ad 5-8): the sky depth there differs too (different views; confirm with the same view on both).
- Ruled out on the console: Zcull, palette upload race, cache / barrier strength, variants vs uber, native / HLE VU1.
- Ext commits: `gow2` 7a6c30d, d8a2e3b, 2e3cda0 (diagnostics), eb1263e + 4619fc2 (texelFetch tried and reverted);
  `gow2-switch` ed704fe, ea329a1, 2b895f6, 8f07667, 9c49384, 09a0fbf, 8091863, ab35b74 (diagnostics + deko3d
  switches, all off by default except the upload write-after-read wait, which never fires; texelFetch reverted, deko3d
  table as at 09a0fbf). Not built since ab35b74; update 5 stays the installed build.

## fps1 + sky fix console run (agent gow2-console4, 2026-11-09) - handoff
Details: [switch.md](switch.md) "Update fps1 + sky5 console run", [gs.md](gs.md) "Fix: no integer division in
reinterpretTexel". Logs: port/switch/logs/fps1sky/ (not in git).
- **fps1 works, no regression**: fights avg 34.3 fps (update 5 33-37): no real gain. "Other entries" fell from ~700 to
  ~50 ms per 5 s and 6df5c750 from ~40 to ~33 us, but the VU1 thread's total per 5 s is unchanged (vu_ms ~4.1 s +
  vif ~0.7 s, GSWorker 96-98 %): the savings are not reaching the frame rate; find where the VU1 time went (per-family
  ms sums vs vu_ms) before the next VU1 lever. Interp / exact 0.
- **Card writer works**: save at 50-58 fps (was 2-7), load OK, second save -> `.bak` = previous card (md5).
- **Movie**: 30 pictures/s, sound in sync. Title 56-59.
- **Sky blocks fixed**: integer `/` and `%` by uniforms in `reinterpretTexel` replaced by shifts / masks (ext
  `gow2-switch` 3f25bc1); the combat-tutorial sky is clean on the console. Port 3f25bc1's shader change to `gow2` (PC)
  when convenient (harmless there).
- **Installed**: update sky5 (fps1 + the sky fix, md5 7c3820bd...). Console on the home menu, test env / pnach / card
  deleted, GoW1 untouched.

## Fight VU1 time (agent gow2-fine, 2026-11-09) - handoff
Details: [vu1.md](vu1.md) "Where the fight's VU1 thread goes", [switch.md](switch.md) "Fight-time investigation".
- **Puzzle solved**: with the worker saturated, its time per 5 s is constant by definition. Frames depend on the scene's
  runs per frame (1550-2500 in fights, more in the fps1 runs than in update 5's). On the console, fps1 sped up only
  6df5c750 and ad23e1a7. maddcM's harness estimate (-14..-23 %) did not show on the A57, because runLit's Op-form set-up
  is latency-bound through VU1State. Do not trust `a57_cost` for that code: measure on the console.
- **Where the time goes**: native bodies ~72 % (runLit set-up 12.5 %, the skin / lit loops ~17 %, kCullClip + colDiv
  12 %, the wind loops ~9 %, particles 4 %), VIF ~11-13 %, per-run overhead ~10 %, idle 4-6 %. Locks < 1 %, no
  preemption on core 2 (core idle = worker idle), counters correct.
- **No fix applied**: no single item is clear and cheap. Next levers, in order: runLit set-up in register form; a VIF
  pre-decoder on core 3; per-run overhead; kCullClip / colDiv. Check every one with a console PC profile.
- **Tools**: `GOW_GSW_FINE=1` ([gsw-fine], [vu1nat-fine]; ext gow2-switch 508b738 / f1f029a / 438998f), and
  `tools/switch/pcprof_inline.py`. update_fine2 is built but not installed. sky5 stays installed.
- **Fight fps**: sky5 34.3-34.7, fine builds 34.0-34.4 (no change, as expected).

## Fight levers (agent gow2-lev, 2026-11-09) - handoff
Details: [vu1.md](vu1.md) "Fight levers", [switch.md](switch.md) "Fight-lever console runs". Logs: port/switch/logs/lev1/.
- **No lever kept; fights unchanged (~34 fps, 31.5-37.7 per run depending on the scene).** Compare levers by worker ms
  per frame and us per run (`tools/switch/fightsum.py`), not by fight fps: the runs per frame vary 1775-2100.
- **Lever 1 (runLit register form)**: not attempted. runLit's 12 % is spread thin (no line > 1.2 %), its FMAC groups
  are already NEON-local; what is left is spill / latency glue in one 36 KB function: <= 3 % for a large rewrite.
- **Lever 2 (VIF1 pre-decoder, core 3)**: built (ext e9a77dd), exact on the console (15.4 M DATA records, 0
  differences), but VIF 2.0 -> 5.6 us per run: the decoded qwords (~6 MB per frame) written on core 3 cost more to
  read on core 2 than the original unpack of the compressed bytes. Reverted (7372dc0).
- **Lever 3 (per-run overhead)**: ~4.5 % in pieces of <= 2 %, already trimmed by GoW1's sw-dips; not changed.
- **Next**: only the native bodies (~19 of 25.6 ms per frame) or fewer runs can move fights: kCullClip + colDiv,
  the skin / lit loops, wind, particles.
- **Installed**: update sky5 (unchanged). Tools: `tools/switch/g2run.sh` (one console fight run), `fightsum.py`.

## Switch button icons (agent gow2-btn, 2026-11-09) - handoff
Details: [switch.md](switch.md) "Button icons".
- **Done and installed.** On the Switch every prompt shows the Switch button that performs the action: A = Cross,
  B = Circle, X = Square, Y = Triangle; L / R / ZL / ZR for the shoulder buttons. This is a data patch of FLP_HUDA /
  FLP_ShellA (`tools/pad_icons/`), delivered as the disc overlay `en_en_nx`. The four files are in
  `sdmc:/switch/gow2/lang/`; `make_overlay.py` makes them again into `port/switch/out/lang_nx/`.
- **Runtime changes** (ext `gow2-switch` 5ce83d2): ioman opens honour the disc overlay (GoW II reads GODOFWAR.TOC
  through ioman), and `pickLanguage()` falls back to `en_en_nx`. env.txt `GOW_PAD_ICONS=ps` turns the icons off.
- **Checked on the console.** Title, difficulty, Load, combat-tutorial prompt and Power Up screens; fps as in sky5.
- **Installed.** update_icons1 (md5 08099a9d...) = gow2-lev's 7372dc0 + the icon changes. Later builds of the
  gow2-switch HEAD keep the icons.
- **Open:**
  - QTE prompt and save-point menu not seen yet;
  - the Options "Controller Display" picture still shows the PS2 pad;
  - Start / Select not changed;
  - the PC `gow2` branch lacks the ioman change (harmless there, since the PC uses no `_nx` overlay).

## Fight bodies (agent gow2-body, 2026-11-09) - handoff (halted on request)
Details: [vu1.md](vu1.md) "Fight bodies", [switch.md](switch.md) "Body A/B console runs". Logs: port/switch/logs/body1/.
- **Kept, exact, measured**: kCullClip path A's last FMAC fast; colDivLoop checks deferred per chunk (undo log). In-run
  A/B on the console: kind11 -19 % (13.74 -> 11.14 us/run), kind12 -23 % (9.83 -> 7.60); all native runs -2 %.
- **Method**: compare with `GOW_BODY_AB=1` + `tools/switch/absum.py` (old / new form in alternating windows of one run);
  separate runs differ by more than the changes.
- **Installed**: update_body3 (md5 ef30c692..., includes gow2-btn's icons). Fight fps not yet re-measured without A/B.
- **Next**: same deferral in skinLoopT / skin28LoopT / litLoopT / wind loops, each behind `g_ab`, harness-checked, then
  one A/B run; afterwards drop the A/B switch or leave it (costs one flag test).

## Fight bodies 2 (agents gow2-perf5 / perf6, 2026-11-11) - handoff
Details: [vu1.md](vu1.md) "Fight bodies 2", [switch.md](switch.md) "Fight bodies 2 console runs".
- **Kept, exact, measured** (in-run A/B, update_perf6): skinLoopT 15.88 -> 14.42 us/run (-9 %), litLoopT 7.67 -> 6.09
  (-21 %), loop0f46 20.21 -> 18.54 (-8 %), other misc kinds -6 to -14 %; all native runs -5 %. skin28LoopT +2 %:
  reverted. Replay x86 + aarch64 + forced redo: 0 differ. The lambdas must stay `VU1N_LAMBDA_INLINE`.
- **Installed**: update_perf7 (ext 5a982d6, md5 76129d82...). Fights 32.4 fps avg (27.4-39.8), not yet 50.
- **Next for 50 fps** (ms per frame now: worker 30.2, EE 23.6, GS dk 20.3; all need <= 20): VU1 runs on a second
  worker core (the worker needs -34 %; body trims give a few % each), then EE -4 ms per frame.

## Two VU1 workers (agent gow2-vu1par, 2026-11-11) - handoff
Details: [vu1.md](vu1.md) "Two VU1 workers". Result: **not viable, nothing built for the console**.
- PC recording of 6000 consecutive fight runs with the VIF1 stream (`port/vu1rec/vif_f1.vifr`, converted by
  `tools/vu1/vifr2rec.py` to `par_f1.rec/.mask/.info`, git-ignored); replay mode `GOW_VU1N_REPLAY_PAR` (ext
  `ps2_vu1_native.inl`, gow2-switch f8f2e76, replay only) with `tools/vu1/harness/parsim.sh`.
- Registers carry nothing across runs; VU memory does: 90 % of runs read bytes an earlier run wrote, at distances
  1..8 (d3 = same input buffer the most). Two workers that see every VIF write but only their own runs: 14.5 % of runs
  wrong with alternating single runs, 40 of 47 group starts wrong with groups of 128.
- Next for fights: the worker only gets faster by cheaper bodies or fewer runs per frame; core 3 can take the IOP
  (`GOW_IOP_THREAD=1 GOW_CORE_IopRun=3`) once the EE limits.

## EE time in fights (agent gow2-ee, 2026-11-11) - handoff
Details: [switch.md](switch.md) "EE time in fights". Logs: port/switch/logs/ee1/ (not in git).
- **ee_ms per frame 23.4 -> 15.3-15.9** in fights (same-build A/B 23.1 -> 15.9). ~29 % of the old ee_ms was the host
  spinning in vid::WaitForDMAComplete (0x186E08), i.e. waiting for the GS worker; it and the VSync wait (0x186D38) now
  skip their countdowns with `advanceQuietRepeated` (GoW1's gowCountdownSkip; exact by construction;
  `GOW_DMAWAIT_SKIP=0` = off). IOP import dispatch caches the library id and resolve target (ext d7086cb).
- Real EE-thread compute: ee + iop ~19-20 ms per frame (game code ~10, IOP ~3.6, chain copy ~1.9, dispatch ~1.5).
  Fight fps unchanged within noise (32.7-35.2: it follows the GSWorker, 27.5-30 ms per frame).
- **Installed: update_ee2** (main md5 dedd201e..., ELF /root/elf_g2ee2.elf). Tool: `tools/switch/eesum.py`.
- Next EE levers (once the EE limits; with gow2-vu1par's verdict the worker stays the limit): IOP thread on core 3,
  chain copy, dispatch, malloc callers (LR run).

## VU1 vertex work on the GPU (agent gow2-gpu, 2026-11-11) - handoff
Details: [gpu-vu1.md](gpu-vu1.md). Phase 1 (feasibility) done; **no prototype, no game change**.
- Feasible: no read-back (XGKICK -> GS only); ADC comes from the input for the lit / skin / colDiv families, from clip
  codes (kind11: replaceable by GPU clipping) or winding (wind loops: back-face test in the shader).
- Replay `GOW_VU1N_REPLAY_PAR_KICKPOISON=1` (ext `ps2_vu1_native.inl` + `g_vuVerifyKicks` in ps2_vu1_core.cpp, replay
  only): only **12 of 6000** fight runs read vertex data an earlier run kicked (the "Two VU1 workers" dependency is set-up
  data, not vertex output).
- Console GPU busy in fights (update_ee2 + `GOW_DK_GPU_TIME=1`, `port/switch/logs/gpu1/t1/`): **~10.5 ms per frame**
  at 460.8 MHz (35.0 fps run): room for ~1 ms of vertex shading.
- Expected: ~9.4 ms per frame (~31 %) off the worker (30.5 -> ~21 ms, ~47 fps) if skin / lit / skin28 / kind11 / wind /
  unlit loops all move; one family alone 1-2.6 ms.
- Next (gpu-vu1.md "Decision"): (1) worker-gain check with the loops replaced by an input copy (test build, no GPU),
  (2) the 12 dependent runs, (3) by-reference path for 93febeec + 39f38df4, then kind11, wind, 6df5c750.
- Console: home menu, update_ee2 installed (unchanged), test env.txt / gow2.pnach deleted, no test saves made, `lang/` kept.

## VU1 on the GPU, steps 1-2 (agent gow2-gpu2, 2026-11-11) - handoff
Details: [gpu-vu1.md](gpu-vu1.md) "Step 1", "Step 2", "Step 3".
- **Step 1, measured on the console** (test-only `GOW_VSKIP=a`, ext gow2-switch 3a88cdc, update_vskip1, log
  `port/switch/logs/gpu2/ab1/`): with the lit / skin / skin28 / unlit11 / colDiv / kCullClip / wind / 0f46 loops
  replaced by an input copy, all VU1 time per native run goes from 10.57 to 6.67 us, i.e. **~8.8 ms per frame** of the
  worker's 27.5 (-32 %). Above the 5 ms stop rule.
  Per family, ms per frame: kind11 1.66, 39f38df4 1.44, 93febeec 0.93, 6df5c750 0.90, wind kinds 13 / 14 1.1,
  kind12 0.68, kind28 0.43, 7ab32108 0.41.
- **Step 2** (replay `[vu1n-kpq]`, ext 70aee2a): all 12 dependent runs are particle runs (`npart`), 4 per frame, on
  the qwords q565..571 and q795..801. One run per frame reads 4 XYZ that a 93febeec run kicked, so GPU-path lit runs
  must keep storing those XYZ (or all of their XYZ2). Nothing else depends on vertex output.
- **Step 3 (the deko3d by-reference path) not started**: it spans the VU1 family, a ring, a GIF marker, the frontend,
  a new backend vertex stage and the shader table. The steps are listed in gpu-vu1.md "Step 3". Next: 93febeec behind
  `GOW_GPU_VU1=1`, then 39f38df4, kind11, the wind kinds and 6df5c750.
- Console: home menu, **update_ee2** reinstalled (md5 dedd201e..., read back), test env.txt / gow2.pnach deleted, no
  saves made (both users only `user.txt`), `lang/` kept, GoW1 untouched.

## VU1 on the GPU, step 3 (agent gow2-gpu3, 2026-11-11) - handoff
Details: [gpu-vu1.md](gpu-vu1.md) "Step 3", "Verdict", "Step 4". Result: **built and bit-exact, but slower: not kept,
`GOW_GPU_VU1` stays off (default)**.
- Built (ext gow2-switch 66553b5 .. a0f3b88): the lit (93febeec) and skin (39f38df4) loops' main calls keep the CPU-exact
  XYZ / STQ chain (the particle dependency and the backend's per-draw logic read positions) and leave the lighting to a
  new deko3d vertex stage (`kVsRefSource`, variant key bit 22, SSBO 3): raw normal / RGBA qwords and per-call constants
  in the `gs_vu1ref` ring, a marker in the RGBAQ slot, `GSVertex::ref` in the frontend, a GPU mirror of the ring in the
  backend; batches stay merged. VU rounding emulated in the shader (round toward zero via fma / TwoSum).
- Console (handheld, max clocks, fight; logs `port/switch/logs/gpu3/`, not in git): check mode `GOW_GPU_VU1_CHECK=1`
  **0 mismatching colours of 42.5 M** vertex invocations (lit; lit + skin); A/B `GOW_GPU_VU1_AB=1`: **per run slower**,
  lit +0.9 us (+14 %), skin +2.2 us (+15 %), ~+1 ms per frame on the worker; GPU busy unchanged (10.7-10.9 ms per
  frame); fight fps 31-35 either way (scene spread).
- Why: the loops are bound by the position chain (FMACs + FDIV); the lighting runs in its shadow, while the ring stores
  and the per-pass form add cost. Step 1's gain needs positions on the GPU too (gpu-vu1.md "Step 4": GPU positions,
  backend draws without CPU positions, CPU XYZ only for the particle slots, ring copy done by the GS frontend).
- Not done: kind11, wind kinds 13 / 14, 6df5c750 (all need Step 4's GPU positions first).
- Code: ext branch **gow2-gpu3** (a0f3b88); gow2-switch reverts it (1655058, same tree as 70aee2a: no default-off cost).
- Tools: `tools/switch/gpuabsum.py`; `dk_shaders.py` compiles `kVsRefSource` when present.
- Console left: home menu, **update_ee2** reinstalled (md5 dedd201e..., read back), test env.txt / gow2.pnach deleted,
  no saves made (both users only `user.txt`), `lang/` kept, GoW1 untouched. Test packages update_gpu3a..d in
  `port/switch/out/` (local only).

## VU1 on the GPU, step 4 + IOP on core 3 (agent gow2-gpu4, 2026-11-11) - handoff
Details: [gpu-vu1.md](gpu-vu1.md) "Step 4" (design, exactness, console, verdict), [switch.md](switch.md) "IOP thread on
core 3 in fights" and "GPU positions for 39f38df4". **Nothing new is default; the console keeps update_ee2.**
- **IOP on core 3** (`GOW_IOP_THREAD=1 GOW_CORE_IopRun=3`, 4 alternating fight runs on update_ee2): the EE thread does
  ~2.4 ms per frame less IOP work, fight fps unchanged (31.9-34.8 either way, the worker limits), but the IopRun thread
  falls behind on core 3 (GSStage / ChainCopy there): the EE waits 1.0-1.4 s per 5 s for the IOP lead, and the worker's
  per-run packet hand-over grows ~0.15 us (+0.3 ms per frame). Sound played normally; save not tested (not kept).
  Stays off.
- **39f38df4 positions + STQ + colour on the GPU** (ext gow2-gpu4 a641ccb .. ae7a0f0, `GOW_GPU_VU1=4`): the loop leaves
  the raw inputs in the packet and marks each vertex in its NOP qword's w lane; the GS frontend packs the raw lanes, the
  vertex stage computes what the loop stores (exact float model `gs_vu1pos_model.h`, Z conversion exact). Exact: PC
  replay self-test and packet check on all recordings 0 differences; console check 0 of 12.0 M (after fixing stale
  markers: the marker is put back in VU memory after each run). Worker: 39f38df4 14.9 -> 12.6 us per run, **~0.6 ms
  per frame** (in-run A/B), GPU busy unchanged: **below the 1 ms stop rule, stopped there** (per-call costs remain: one
  store-less + one whole pass, a constant block per call, the marker). Other families have smaller ceilings or need
  inexact GPU clipping (kind11). gow2-switch unchanged; code on ext branch gow2-gpu4.
- Tools: `tools/vu1/harness/gpos_build.sh` / `gpos_run.sh` (x86 replay self-test / packet check);
  `port/switch/logs/gpu4/bench.sh` (console runs with lock, install, restore; not in git).
- **Next** (the worker, 27.5-30 ms per frame in fights, stays the limit; 50 fps needs ~20): not more per-vertex work
  on the GPU. Candidates: the per-run and per-call costs (runLit set-up ~12 % of the worker, VIF unpack ~4.4 ms per
  frame, per-run code ~2.8 ms), i.e. the user's next item below.
- **User's next items (coordinator, 2026-11-11)**: (1) the remaining VU1 pieces native: VU memory / VIF staging ->
  vertices fed directly to the renderer, and 5d7679c3 / 3ee45362 off the generated blocks; (2) later, the GS 4 MB
  swizzled memory image replaced by a native texture store. A second agent (gow2-iopn) works on the native IOP / memory
  card in ext gow2-switch (ps2xIOP, iop_*, mc files); console sessions take `port/switch/console.lock`.
- Console left: home menu, **update_ee2** installed (md5 dedd201e..., read back after every session), test env.txt /
  gow2.pnach deleted, no saves made, `lang/` kept, GoW1 untouched; lock removed.

## Native IOP / memory card / hardware inventory (agent gow2-iopn, 2026-11-11) - handoff
Details: [iop-native.md](iop-native.md). Ext branch gow2-iop (worktree `ext/PS2Recomp-iop`), **merged into gow2-switch
68ad9d4** (on gow2-nat's cb358fe; no file overlap).
- **Measured (PC oracle, title / movie / gameplay / fights / format + save / load)**: the IOP runs **0 interpreted
  instructions** (all 8 IRX are compiled code at their bases); the IOP touches **no hardware register**; EE: 83
  hardware sites, all served by the native register services (timers: T0 / T1 clock-only modes 0x82 / 0x83, no T2 /
  T3, no event-mode timer; **IPU registers never accessed**; movie display / DMA layer, scratchpad DMA polling and the
  FINISH CSR store go through the generic register path). Tools: `GOW_IO_HIST` / `GOW_IOP_IO_HIST` now whole-run,
  `PS2X_IOP_NATIVE_STATS` lists interpreted code, `tools/iop/invsum.py`.
- **Native now**: SIO2MAN, SIO2D, DBCMAN, DS2U_D, MC2_D and LIBSD are no longer loaded: GoW1's native DBCMAN + MC2_D
  service (pad / card RPCs) and LIBSD import library, ported (the five pad / card IRX are byte-identical to GoW1's).
  `GOW_NATIVE_PADMC=0` / `GOW_NATIVE_LIBSD=0` = IRX oracles. Card format unchanged (play.mcd), saves interchangeable
  with the IRX build both ways (PC and console).
- **Console** (update_iopn1, handheld, test card copy only): save into a new slot, load it from a fresh boot, sound
  missing = 0, fights 33-40 fps, iop_ms ~3.7 ms per frame. Console left on **update_ee2** (read back), test files
  deleted, `lang/` kept. update_iopn1 is not installed; the next default build from gow2-switch includes it.
- PC build note for gow2-switch: MSVC has no `__builtin_ctz` (ps2_vu1_native.inl:2707, replay counter); the gow2-iop
  worktree builds with a local, uncommitted `std::countr_zero` there (gow2-gpu4's file, not committed by gow2-iopn).
- **Next** (iop-native.md "Remaining"): 989NOMID + SMPD as native RPC services (GoW1 nat-iop3..9 started it), then the
  IOP kernel HLE / run loop / IOP clock removed, a libmc2-level host save store with a lossless play.mcd migration, and
  the movie / SPR / CSR generic register accesses as direct native calls.

## Native VU1, step 1 (agent gow2-nat, 2026-11-11) - handoff
Details: [vu1.md](vu1.md) "Native VU1 (gow2-nat)", [switch.md](switch.md) "Native VU1 console run". User order
(coordinator, 2026-11-11): everything native first, optimise later; a perf regression is acceptable for now.
- **Done: 3ee45362 / 5d7679c3 hand-written** (`nwind::loop3ee4<Div>`, ext gow2-switch cb358fe): the last GoW II fight
  entries on the generated native blocks. Replay exact: x86 all nine recordings 0 differ; the 73 records of the two
  kinds x86 + aarch64 0 differ.
- **Console** (update_nat1, cb358fe, one fight run): no crash, renders as before, "other entries" 0 in every fight
  window (update_ee2: 700-1000 runs per 5 s on the blocks), 3ee45362 14.9 / 5d7679c3 33.9 us per run (blocks ~55);
  fights 35.4 fps avg, worker 27.24 ms per frame (update_ee2's range). **Not installed** (the console keeps update_ee2):
  the next default build of gow2-switch (now with gow2-iopn's merge 68ad9d4) carries it; MSVC fix 01c1071.
- **Still on the generated blocks**: fixed code a34398dc (a second VU1 program: a data-driven particle / effect
  interpreter, header qw 20-31 of the buffer, handler addresses taken from the data, EEXP, MAC flags via FMAND, CLIPW /
  FCAND, quads from 0x1db0; ~800 runs per 5 s in fights at ~100 us, ~0.5 ms per frame; 71 records in
  /root/g2nat/nf_*.rec) and d501c4d9 (the movie program, pc 0x400, rec_a). Next: a34398dc as a family (handler table by
  code hash), then d501c4d9.
- **Not started: (2) VU state and (3) VIF staging.** vu1.md lists what a per-family packet parser must carry: the fight
  packet formats (interleaved CL=3 / CL=4 vertex streams = 85 % of the unpacked qwords, V4-32 header / matrix blocks),
  per-slot carried qwords (+244..+271, +320..+340, the ~120 qw the UNPACKs leave alone), shared qw 912-943, the
  particle run's XYZ from 93febeec. Plan: one family at a time (input from the packet streams, GIF output written
  directly, the reused packet qwords as explicit per-slot state), oracle = replay harness + a stream replay of
  vif_f1.vifr comparing GIF packets. After VU1: the GS 4 MB swizzled memory image -> native texture store.
- Tools: `tools/vu1/harness/natcheck.sh` (all families + blocks on all recordings), `natkind.sh` (records per nrun
  kind), `tools/vu1/synth_entry.py` (synthetic records with a module's other variant).

## Native VU1 2 + new default (agent gow2-nat2, 2026-11-11) - handoff
Details: [vu1.md](vu1.md) "Native VU1 2", [switch.md](switch.md) "Default update_def3" / "Default update_nat2".
- **Console default: update_nat2** (ext gow2-switch b87dfda, main md5 4be51d587319280c1157ca49402176de), installed and
  read back. First update_def3 (01c1071 = gow2-iopn's native pad / card / LIBSD + gow2-nat's 3ee45362 / 5d7679c3, md5
  9b70562d...) was checked and installed; then update_nat2 passed the same check and replaced it. Check (handheld, max
  clocks, test card copy only): title, intro movie with sound (3750 pictures / 125.5 s), New Game, debug save Save
  Complete, fight 33.1 fps avg, Load from a fresh boot into gameplay. The users' save folders held no `play.mcd`
  (backup of what was there: `port/switch/saves_backup_g2/2026-11-11_def3/`).
- **Native now**: a34398dc (GoW II's particle program) = GoW1's npart with six different LOI constants in one builder:
  npart's ext gate accepts GoW II's hash, the constants by `Gates::g2`. d501c4d9 (the movie program, entry 0x400 only
  kicks qw 128) as `nmovie`. On the console every VU1 run now goes through a hand-written family (recompiled 0, other
  entries 0, not offered 0); in the replay every record of the nine recordings is taken by a family, 0 differ x86,
  the new paths also 0 differ aarch64 (71 particle + 70 synthetic 0x1ed0 + 39 movie records).
- **Not started: task 2** (packet path without the emulated VU state / VIF unpack). Measured once more
  (`GOW_VU1N_REPLAY_PAR_VIFIMG=1` on par_f1): every entry's runs need run-written VU memory (a few % to ~30 % of the
  runs per entry are right from the VIF writes alone), so the carried state has to be found per family first.
  Plan for the next agent, 3d0d1206 first (1467 of 6000 fight runs, ~208 qw unpacked per run):
  1. A replay mode on par_f1 (consecutive runs + VIF masks) that, for the family's runs, records which qwords the run
     reads (instrument the family's `lq` / `ilw` / the kick walk in a replay-only build) and splits them into: written
     by this run's UNPACKs, written by an earlier run (which, per slot), constant since the first run.
  2. From that, the family's input as a struct: header / matrices (V4-32 blocks), the vertex streams (CL=3 / CL=4
     interleaved V2-16 / V4-16 / V4-8 ...), and per-slot carried qwords (GIF tag / register qwords kept from earlier
     runs, qw 912-943) as explicit state owned by the packet path.
  3. A parser reading the VIF command stream of the run (vif_f1.vifr; vifr2rec.py has the unpack rules with the
     interpreter's quirks) into that struct, the family's loop fed from it, GIF packet written directly; replay check:
     GIF packets bit-exact against the serial path for all of the family's runs (then 93febeec, then the rest).
  Only after all fight families: drop the VU data memory / VIF1 decoder from the shipped path.
- Commits: ext 9efb300, b87dfda; repo 08dbf61 + this. Tools `tools/vu1/a343/` (recinfo, parthash, prof, armcheck,
  synth1ed0). Console scripts `port/switch/logs/def3/console.sh` (movie / save + fight / load runs, test card copy,
  restores the default) and `install.sh` (not in git: logs folder).

## 989snd / SMPD native pieces (agent gow2-snd, 2026-11-11) - handoff
Details: [iop-native.md](iop-native.md) "989snd / SMPD native pieces". Ext branch gow2-iop **b0bc546** (not merged
into gow2-switch yet).
- GoW1's natiop2 989snd work (status commands, plugin calls, tick pieces, setters, shadows) ported to GoW II: 989NOMID
  offsets remapped by instruction alignment (tools/iop/g1map/); GoW II pieces: cmd 0x5b, SMPD fn 02 / 0b / 1a (GoW II
  SMPD layout), setters #36 / #38. Declined calls run compiled code (no interpreter: `overrideBypass`).
- PC shadow over 190 s gameplay: 0 mismatches in every native path (fn 0b 36000, fn 02 6663, block step 315k ...);
  native run interpreted=0, sound RMS within run-to-run noise. IRX still loaded (step 1 not finished).
- Audio gaps reported by gow2-nat2: same gap on the PC with all IRX loaded: EE host stalls stop the EE-cycle-driven IOP
  clock (fix belongs to step 2), not the native modules.
- Not done: Switch build / console check (the WSL build and a trace compare were stopped by host memory pressure).
  Console untouched by this agent (no lock taken); default stays update_nat2.

## Native packet path, step 1 (agent gow2-pkt, 2026-11-11) - handoff
Details: [vu1.md](vu1.md) "Native packet path". Console default unchanged: **update_nat2** (md5 4be51d58...); no console
run (nothing in the game uses the new path yet; the only shipped-code change is a null-pointer test per runLit pc step).
- **Carried state mapped for every fight kind** (tools/vu1/pkt/deps.cpp on par_f1): header-only kinds (3d0d1206,
  7ab32108, b45e3bab = kind 11, kinds 8-10, 12-14, 17, 31) read only the ITOP buffer (+0, +16.., +64..69, +73 / +76..78)
  besides their own UNPACKs; 93febeec, 39f38df4, 6df5c750, ad23e1a7 (33), kinds 18 / 19 / 29 / 35 also read slot qwords
  from the previous use of the same slot (streams not resent, in-place outputs). 928..943 and the registers carry nothing.
- **3d0d1206 runs from the VIF stream** (ext ps2_vu1_pkt.inl: VIF parser with explicit registers, explicit ITOP buffers,
  the family's input decoded from the UNPACK sources, GIF packet written directly): all 1467 fight runs of vif_f1, packets
  0 differ x86 + aarch64, carried state 0 differ (`tools/vu1/pkt/pktcheck.cpp`).
- Next, in order: (1) 3d0d1206 multi-tag batches (0x0e30 -> 0x0f20 / 0x0fd8 / 0x1030 per tag; gameplay only) and a
  gameplay VIF stream recording (`GOW_VIF1_REC`, GOW_VIF1_REC_SKIP / _N) to check it; (2) the other header-only kinds the
  same way (7ab32108 = 3d0d's noDivLoop variant, then 11, 12, ...); (3) the slot-carry kinds with per-slot vertex buffers
  as explicit state (93febeec first: lit loop, multi-tag in ~30 % of its runs); (4) when every kind runs natively: feed
  the VIF1 DMA data to the session in the game (instead of processVIF1Data), interpreter + VU state behind a flag as the
  oracle, console check (title, movie, gameplay, fight, handheld), then a new default.
- Commits: ext gow2-switch 6a15051 (ps2_vu1_pkt.inl, vu1natRunFamily / trace hook), repo (tools/vu1/pkt, harness build.sh JOBS,
  docs). Builds: `tools/vu1/pkt/sync.sh pktcheck` (2 compiles at once: the other agent's build was OOM-killed once).

## IOP: 989snd / SMPD on the console + audio clock (agent gow2-iopn3, 2026-11-11) - handoff
Details: [iop-native.md](iop-native.md) "989snd / SMPD native pieces" (console + trace compare) and "Audio clock",
[switch.md](switch.md) "Default update_def5".
- **Console default: update_def5** (ext gow2-def5 1c5ced0, main md5 b5be6f6b...), installed and read back. It is
  update_nat2's tree + gow2-iop 8729116 (not gow2-switch's head: that also has another agent's packet-path commits).
- gow2-iop b0bc546 (989snd / SMPD pieces) console-checked as update_snd1 (movie, save, fight 35.9 fps, load OK) and
  merged into gow2-switch (fa50046); /root/g2sw/inputs/iopn updated to the regenerated iopn_*.cpp (old ones in
  `inputs/iopn.pre-gow2-iop-merge`). Trace compare native vs oracle within the oracle's run-to-run noise.
- **Audio gaps fixed**: the IOP audio clock (ext bd2358b + 8729116, merged into gow2-switch 1ea2d19 / 01359a7): IOP time
  has a floor set by the audio device's demand (from the first audible sample); EE grants are enlarged to it, a
  watchdog thread runs it while the EE thread is blocked (inline IOP on the Switch), credit taken from the EE's later
  catch-up. Console: `missing_audible` 0 at the movie -> game cut and the New Game load (were ~0.37 s / ~0.3 s); the
  boot window underrun is before the first sound. Cost: iop_ms +~15 % in fights. `GOW_IOP_AUDIO_LEAD=0` = old clock.
- Not done (tasks 3 / 4 of the order, untouched): the remaining 989snd / SMPD transcription (SMPD stream class 0x117c,
  0x771c, 0x2694; 989snd tick loop 0x10aa8, sound list 0xf5fc, RPC server / batch, streaming, 0x5a / 0x09), so both
  IRX stay loaded; then the IOP kernel HLE / run loop / clock removal (the audio clock's floor becomes the only clock),
  the libmc2-level save store with play.mcd migration, the movie / SPR / CSR direct calls. Order and pointers:
  iop-native.md "Remaining".
- Scripts (not in git, port/iopnat/): `console_snd2.sh <update> <out> [phases]` (movie M, save + fight 1, load 2; lock
  name gow2-iopn3; `DEFAULT_UPDATE=update_def5` now), `install.sh <update>`, `sndgp.sh` (PC 190 s gameplay + PCM),
  PC builds of the steps in `bin8`..`bin14`. Switch builds: JOBS=2 (two parallel default-JOBS builds were OOM-killed).
- Commits: ext gow2-iop bd2358b, 8729116; gow2-switch merges fa50046, 1ea2d19, 01359a7; branches gow2-def4 (thread-only
  audio clock, superseded) / gow2-def5; repo: this + docs.

## Native packet path, step 2 (agent gow2-pkt2, 2026-11-11) - handoff
Details: [vu1.md](vu1.md) "Native packet path 2". Console default unchanged: **update_nat2** (md5 4be51d58...); no console
run (the game does not use the packet path yet; the shipped-path code change is the packet path's own file only).
- **On the packet path now, bit-exact** (GIF packets and the whole carried state after every native run, x86 + aarch64 via
  qemu; replay records `tools/vu1/pkt/reccheck.sh` on the nine recordings, streams `checkall.sh` on vif_f1 / vif_g1 / vif_g2):
  3d0d1206 (kind 2) all runs incl. multi-tag batches; 9ffe612e (kind 12) all runs; 7ab32108 (kind 3) and b45e3bab
  (kind 11) except the clip path (60 % / 60 % of their records native).
- **Carried state** is now explicit per address for the input regions ([0, 246), [341, 587), [682, 928): batches start at
  0 / 341 / 342 / 682 / 683), besides the ITOP buffers and 928..943: streams read W lanes of V3 UNPACKs, unsent spheres and
  in-place outputs of earlier runs there. The parser + this state reproduce every qword below 930 of the snapshot before
  every run of the three streams (0 differ). Header 84.x / y / w: dead register leftovers, compared as 84.z only.
- Kinds 3 / 11 reach their loop through the second-pair module callbacks: decoded from the micro program
  (`secondPairLoop`, loop hash + prime count checked), so the packet path needs the code (`vu1pktSetCode`; in the game the
  MPG uploads would have to be tracked by the parser: not done).
- New PC recordings `port/vu1rec/vif_g1.vifr` / `vif_g2.vifr` (gameplay, GOW_VIF1_REC_AT=55 / 100, 6000 runs each).
- Particle program (kind 255) carried-state map: **still open**. deps.sh 255 on par_f1 (42 runs) ran 22 CPU-minutes without
  finishing and was stopped (it poisons every word the run's UNPACKs leave alone, two patterns, one family run each; the
  particle runs are long). Needs a narrower poison set (the words the particle program actually loads: instrument its lq /
  ilw in a replay-only build) before it is usable.
- Next, in order: (1) **the clip path** (decline 6: header bit 13 not inside the second pair: nmisc::clipPath 0x0858 with
  vu1hle::kCullClip's clip flags, the clipper 0x0940 / nclip::copy0940, the strip clip test 0x16a8 + output 0x2320): the
  rest of kinds 3 / 11 and the kinds 8 / 9 / 10 / 17 (clip-path entries e4f3b5c3 / ea6b4a01 / c79fec55 / 5e1e18b3);
  (2) the direct-loop nmisc kinds 13 / 14 (windLoop), 16 (posAbLoop), 31 (loopFb1e) like kind 12 (a per-vertex function per
  loop, checked by reccheck); (3) slot-carry kinds 93febeec, 39f38df4, 6df5c750, ad23e1a7, 18, 19, 29, 35 (the input-region
  state already carries what they read), particle + movie programs; (4) MPG tracking in the parser, then the game hook
  (VIF1 DMA data to the session, interpreter + VU state behind a flag), console check, new default.
- Commits: ext gow2-switch 98a44d1, c944900, 4a1f72a; repo 3f5c870, 39e3a87 + the docs commit. Builds: `tools/vu1/pkt/sync.sh pktcheck
  reccheck` (x86), `ARCH=arm HN=pka` (aarch64); x86 and arm share /root/g2pk: run them one after the other.

## Native packet path 3: every run on the packet path, the game's VU1 path, new default update_pkt3b (agent gow2-pkt3, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 3". **Console default now update_pkt3b** (`port/switch/out/update_pkt3b/`,
**main md5 9de847bda56a0c8239659cf68d7ce4d9**, npdm f5ea5ffb..., read back) = ext **gow2-switch 4fe6c6e** (update_def5's
content + the earlier packet-path commits + this step). `GOW_VU1PKT=0` in env.txt gives back the old VU1 path.
- **Every run of the recordings is on the packet path, bit-exact** (x86 + aarch64 via qemu): vif_f1 / vif_g1 / vif_g2
  every run 0 differ in GIF packets, the whole carried state (all 1024 qw, 930..943 and the dead words excluded) and the
  micro program; the same with every run through the family path (`GOW_VU1PKT_NOTYPED=1`); every record of the nine
  replay recordings (`reccheck.sh all`, `GOW_VU1PKT_FAMILY=1`) 0 differ. Kinds in the streams: 2-19, 24, 28, 29, 31-35,
  movie 254, particle 255 (incl. the clip path of 3 / 11 / 8 / 9 / 10 / 17).
- How: carried state = one array per VU data address (the game's VU1 data block), written only by the native UNPACK
  (`unpackInto`: every form, the VIF interpreter's results) and the runs; MPG tracked into the session's micro program;
  runs not taken by the typed decoders run their family's code on that state with a run-local register file. Register
  live-ins measured: none for the main program and the movie program; **the particle program's 0x18 runs read the
  registers its previous run left** (kept as explicit state, `partRegs`). Dead store found: 929.y (clipPath's save of
  the previous run's vi9).
- Game: the VIF1 walker's UNPACK -> `vu1pktGameUnpack`; runVu1Native -> `vu1pktGameRun` (no VU1Interpreter, no VU1State
  carried, no interpreter unpack). Families for every kind by default; the typed decoders (2 / 3 / 11 / 12) only with
  `GOW_VU1PKT_TYPED=1` (exact, but update_pkt3a with them on ran the fight at 21.9 fps). Declined runs: skipped + logged
  (`GOW_VU1PKT_FALLBACK=1`: old path); `GOW_VU1PKT_STATS=1`: counts every 5 s.
- Console (handheld, max clocks, card copy; `port/vu1pkt/console_pkt.sh <update> <out> "1 M 2"`, lock name gow2-pkt3):
  update_pkt3b fight **36.4 fps avg (30.2-39.8)** vs update_def5 33.1, vu 10.7 us / run (12.0), vif 3.0 us (2.0);
  movie 3750 pictures / 125.7 s with sound (`missing_audible` 0), Save Complete, Load into gameplay; **0 declined runs**
  in every session (15.2 M runs in the fight session). Logs `port/vu1pkt/con_a` (pkt3a), `con_b` (pkt3b).
- Still emulated-shaped (next): the families' code works on a run-local VU1State as register file and on the VU data
  layout (typed batches exist only for 2 / 3 / 11 / 12, slower than the families on the console); MSCNT is declined (none
  seen). Next steps if wanted: make the typed decoders as fast as the families (then default), typed batches for the
  remaining kinds, unpackInto's speed (vif 3.0 vs 2.0 us / run), the particle program's register live-ins narrowed to the
  registers it reads.
- Commits: ext gow2-switch b8dadce, 4fe6c6e; repo 1034ed4 (tools) + the docs commit. Builds: Switch `JOBS=2
  tools/switch/build_switch.sh` (default SRC / BUILD_DIR, branch gow2-switch), ELFs /root/elf_g2pkt3a.elf / pkt3b.elf;
  tools `tools/vu1/pkt/sync.sh pktcheck reccheck` (x86), `ARCH=arm HN=pka` (aarch64).

## IOP: SMPD fn 0b methods + 989snd stream channel native (agent gow2-iopn4, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "SMPD fn 0b methods and the stream channel step", [switch.md](switch.md)
"Default update_def6".
- **Console default: update_def6** (ext gow2-def6 632a3cd, main md5 a17e4581...), installed and read back. Scripts that
  restore the default after a test should use `DEFAULT_UPDATE=update_def6` from now on.
- Native now (ext gow2-iop 3c25439, 758c781): SMPD fn 0b's object methods (stream class 0x117c -> 0x21b4 / 0x1534,
  0x771c, 0x2694; GoW II layouts), 989snd #38 on type-4 sounds (0x19558 / 0x19724), the tick's stream channel step
  0x1324c (was the hottest compiled entry). Shadow 0 mismatches in every path (sndgp 190 s); the stream step's shadow
  replays a call with the IRX code's own NAX / ENVX reads when the voice position moved in between (~1 %).
- Effect: compiled 989NOMID instructions per 5 s 3.06 M -> 1.79 M (PC gameplay); console fight 34.6 fps, iop_ms 711.
- Not done (still in the order): the rest of 989snd (tick 0x108c4 + voice loop, sound list 0xf5a4 / type-4 tick
  0x12e84, lock / list helpers, voices, RPC server 0x182c and batch, grain 5, commands 0x5a / 0x09) and SMPD (stream
  thread 0x24ac, RPC server, loaders), so both IRX stay loaded; then task 4 (IOP kernel HLE / run loop / clock out of
  the shipped path, libmc2-level save store with play.mcd migration, movie / SPR / CSR direct calls). Hot list and
  pointers: iop-native.md "Remaining".
- Method that worked: `python tools/iop/irxlist.py disc/<IRX>` listings, count instructions per path (LIBSD imports 2
  cycles, kernel imports 1), check with the shadow (`GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 GOW_NATIVE_SMPD=0
  GOW_SMPD_SHADOW=1`, `port/iopnat/sndgp.sh`); a new 989snd override needs a line in tools/iop/native_overrides.txt and
  the iopn files regenerated (PC: into ext's ps2xIOP/src/native, Switch: a copy of inputs-snd2 with them).
- Scripts (not in git, port/iopnat/): `console_snd3.sh` / `install2.sh` (lock name gow2-iopn4), `build_sw.sh`, PC
  binary `bin15`, runs `t1..t6_*`. The console was briefly unreachable over FTP once (install retried with
  `TRANSFER=ftp`).
- Commits: ext gow2-iop 3c25439, 758c781; gow2-def6 632a3cd (merge); gow2-switch ad32f8f (merge; /root/g2sw/inputs/iopn
  updated); repo: native_overrides.txt + docs.

## Native packet path 4: typed decoders fast + default, SIMD unpack, new default update_pktt3 (agent gow2-pktt, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 4". **THE console default now: update_pktt3** (`port/switch/out/update_pktt3/`, **main md5
e79e36c61e48bbaddc3e0e7b9d35e35c**, npdm f5ea5ffb..., read back) = ext gow2-switch ad32f8f: the packet path (this step) +
gow2-iop 758c781 (update_def6's IOP work). Every agent restores update_pktt3 after a test ([switch.md](switch.md)
"Default update_pktt3").
- **Why typed was slow (pkt3a 21.9 fps)**: not the vertex math. The typed decoders built each run's packet in a
  run-local vector (an allocation per run) with one insert per qword, copied it twice; and pkt3a also lacked pkt3b's
  fast UNPACK loop and direct GS buffer. Now the vertex loops write in place (as the program's stores) and the batch is
  kicked with one copy; **typed decoders on by default** (`GOW_VU1PKT_TYPED=0` off). x86 (`tools/vu1/pkt/pkbench.cpp`):
  typed 1.3-2.2x faster than the families on their runs. On the console the gain does not show (vu / run within noise).
- **UNPACK** with SIMD vector decode (the VIF interpreter's fast-loop decode), CL == WL in groups of four, prefetch:
  parse + unpack 0.74 -> 0.44 us / run (x86); console vif 3.03 -> 2.31 us / run (-1.4 ms / frame in the fight).
- Exact: pktcheck vif_f1 / vif_g1 / vif_g2 and `reccheck.sh all` on the nine recordings, 0 differ, x86 + aarch64.
- Console: update_pktt2 (gow2-switch a4a7a6f) fight 36.9 fps (pkt3b 36.4), 0 declined, movie with sound, Save Complete,
  Load. update_pktt3 (the combined default): fight
  **38.0 fps** (32.6-42.4), vif 2.27 us / run, worker 25.3 ms / frame, 0 declined, movie 3758 pictures with sound,
  Save Complete, Load into gameplay (`port/vu1pktt/con_3`).
- **Not done (the order's main part)**: no family moved off the 16 KB block / VU register file yet. Where the fight's
  family time goes (x86, vif_f1, 6000 runs): kind 6 (6df5c750 skin28) 2.8 ms, kind 11's clip path ~1.5 ms (typed takes
  696 / 1089), 4 (93febeec) 1.2, 33 (ad23e1a7) 1.2, 5 (39f38df4) 1.0, 8 / 9 / 10 / 13 / 14 ~0.4 each, particle 0.4.
  Next, in order: (1) the clip path of kinds 3 / 11 typed (nmisc::clipPath + the clipper 0x0940 + strip clip 0x16a8 /
  0x2320: the rest of 3 / 11 and kinds 8 / 9 / 10 / 17); (2) the lit / skin entries (runLit: 93febeec, 39f38df4,
  6df5c750, ad23e1a7) as typed batches with their loops writing in place; (3) the set-up's register file: the typed
  decoders still use a run-local VU1State (replace by named locals per decoder once all kinds are typed); (4) the carried
  state: the VIF writes by VU address and runs read what earlier runs left at an address, so a typed form needs per-slot
  typed buffers fed by the parser (the input regions' W lanes / not-resent streams / in-place outputs: vu1.md "Native
  packet path 2"); keep the 16 KB array + families as the oracle behind a flag. Check each step with
  `port/vu1pktt/check.sh rec` (x86) and `armcheck.sh rec` (aarch64); speed with `bench.sh`.
- Coordination: gow2-iopn4 installed update_def6 (gow2-def5 + gow2-iop: no packet path) as default during this session;
  the console had update_def6 before the install (md5 read back); update_pktt3 contains both. `console_pktt.sh` now reads the console's main first and restores that package (by md5), so it never puts
  back a stale default.
- Commits: ext gow2-switch 507f397, c0f5aac, a4a7a6f; branch gow2-pktt3 b83242c (= ad32f8f's tree); repo pkbench.cpp + docs. Scripts (not in git):
  `port/vu1pktt/` (bench.sh, check.sh, armcheck.sh, build_sw.sh [BRANCH, INPUTS], console_pktt.sh, logs con_2 / con_3).

## Native texture store: no GS memory image, new default update_gstex4 (agent gow2-gstex, 2026-11-12) - handoff
Details: [gs.md](gs.md) "Native texture store", [switch.md](switch.md) "Native texture store / default update_gstex4".
- **THE console default now: update_gstex4** (`port/switch/out/update_gstex4/`, **main md5
  b4bfef3504d94829f1f027be92341a39**, npdm f5ea5ffb..., read back) = ext gow2-gstex 5ef0fb3 = gow2-switch ad32f8f
  (= update_pktt3) + the native texture store. Every agent restores update_gstex4 after a test. gow2-gstex is merged
  into gow2-switch (d74f6b5, on top of b720b48).
- **Native now**: the 4 MiB swizzled GS memory image is gone from the shipped path (`PS2Memory` no longer allocates it,
  the renderer never reads it). The texture store keeps the game's uploads as records (the bytes as sent, in their own
  format) and translates reads at use time (same-PSM block cells copied from the record, cross-format cells through the
  upload format's inverse address math); revalidation fingerprints come from the records. The image survives only as
  the oracle: `GOW_GS_MEMIMAGE=1` (image instead of records) / `=2` (both, compared).
- Not changed: textures from render targets were already GPU-only; the CLUT-from-render-target pass still reads its
  1 KB back, but no CLUT came from a render target in any scene checked (safety path).
- PC: oracle over title / movie / combat tutorial + fight / save menu after every change, 0 differences (~36 M blocks
  per round); storecheck 13 seeds 0 differences; title / movie / save-menu shots pixel-identical to a second run of the
  old build; GS thread tex_ms 90 -> 112 per 5 s in gameplay.
- Console (handheld, max clocks): title, movie 3750 pictures / 125.5 s with sound, Save Complete, fight **35.9 fps**
  (update_pktt3 37.4-38.0: ~5 % more GS-thread time, accepted), Load into gameplay.
- Tools: `tools/gs/storecheck.sh` (WSL), `tools/gs/gstex_runs.sh` + `tools/gs/shotdiff.py` (PC A/B),
  `tools/switch/build_private.sh <tag> <branch>` (Switch build in copies of a shared source / build folder pair,
  bind-mounted in a private mount namespace: incremental; copies `/root/src-gstx`, `/root/gstx-switch-build`),
  `port/switch/logs/gstex/console.sh` / `install.sh` (not in git; console.sh restores exactly the update that was
  installed before the test, read back by md5).
- Open: the store's GS-thread cost (upload bookkeeping: a record per upload, its cells in the block lists; a buffer
  pool or batching small uploads would cut it); the CLUT-from-render-target readback could become a GPU palette pass
  if a scene ever uses it; overlapping local->local copies read the whole source first (the GS copies in order; none
  seen). PC worktree `ext/PS2Recomp-gstex` can be removed once nobody needs its build.

## Native packet path 5: every main-program kind on the typed decoders (agent gow2-clip, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 5". Console default unchanged: **update_pktt3** (main md5 e79e36c6...).
- Done (ext gow2-switch b720b48): the typed decoders take the **clip path of kinds 3 / 11** (header bit 13 left after the
  sphere test: tag scan, kCullClip's ADC marks, the callbacks): nmisc::clipPath on the decoder's register file and the
  carried state through the families' undo log; header bit 14 (strip clip test) and a triangle partly outside (the
  clipper 0x0940) decline to the family (the log restores the batch first). Typed runs vif_f1 2409 -> 2958, vif_g1 1518
  -> 2658, vif_g2 2674 -> 3152. Exact: pktcheck on the three streams + `reccheck.sh all`, x86 + aarch64, 0 differ.
  pktcheck's stats line now lists the typed declines per kind.reason (`t3.25:8` = kind 3, the clipper, 8 runs).
- Done (ext 49ac341): kinds 8 / 9 / 10 / 13-17 typed (posAbLoop / unlitAbLoop per vertex, windLoop still the family's
  kernel on the decoder's registers, one tag), 0x0740 and the nmisc entries' negative header covered. Typed runs vif_f1
  3234 / 5999. Exact x86 + aarch64 (pktcheck on the three streams, reccheck all). Every stream kind is typed except 4, 5, 6, 7, 18, 19, 24, 28, 29, 31-35,
  movie, particle.
- Done (ext 692e844): the lit entries 93febeec (kind 4, all runs) and 39f38df4 (kind 5, except its 0x13f8 path):
  the lights 0x0500-0x05f0, texGen, the second matrix, the multi-tag lit set-up per tag (0x1278 -> 0x0e30 -> 0x0f20 ->
  0x0fd8 -> 0x1030), litLoop / skinLoop as the families' kernels on the decoder's register file. Typed runs vif_f1 4695 /
  5999, vif_g2 5412 / 5999. Exact x86 (streams + reccheck all); aarch64 check running.
- Done (ext 9f8d2d1): kind 18 (b12c8560: litLoop through the callbacks) and every other nmisc entry (7, 19-35: their
  loops through `nmisc::loop` by code hash, the callbacks through `moduleCall`, the second matrix for them). Exact x86
  (streams + reccheck all). Still on the families: kind 6 (6df5c750), kinds 33 / 35 with the strip clip test (header
  bits 13 + 14), kind 5's 0x13f8, the clipper runs, movie, particle (vif_f1: 1003 of 5999 runs; vif_g2: 223).
- Console: update_clip1 (= ext 692e844: kinds 2-5, 8-17 typed; `port/switch/out/update_clip1`, main md5
  f26b712986f5e56bb735c013b3aa4ae3) passed the full handheld check: fight 36.8 fps (update_gstex4 35.9 by the same
  count), 0 declined runs, movie 3758 pictures with sound, Save Complete, Load into gameplay (`port/vu1clip/con_1`).
  Not installed: update_clip2 (ext 7caaffd, kind 6 + the strip clip test + every nmisc kind) is being built for the same
  check.
- Done (ext 7caaffd): kind 6 (skin28) and the strip clip test of the lit / generic kinds typed; every main-program kind
  goes through a typed decoder. ext afe1098: 0x13f8 too; families left: movie, particle, the clipper runs (vif_f1 42 /
  5999). update_clip2 (7caaffd, md5 aca05fd7...) built, not console-run (console was locked by gow2-iopn5).
- **update_clip3** (afe1098, main md5 f2230bce46f590fd6aaff5c5efa7d877) passed the full handheld check: fight
  **39.6 fps** (gstex4 35.9), 98.8 % of the runs typed, 0 declined, movie 3758 pictures with sound, Save Complete, Load
  into gameplay (`port/vu1clip/con_3`). Not installed: gow2-iopn5 merged gow2-iop on top (gow2-switch 02ca8f2) and
  installed update_iopn5 (gow2-def10 753ac8d = 49ac341 + gow2-iop e9f21fb) as the default.
- ext gow2-switch **33c036d** = merge of gow2-def10 753ac8d (no content change: its tree equals 02ca8f2's), so the
  default's source commit is an ancestor of HEAD (`git merge-base --is-ancestor 753ac8d 33c036d`).
- **update_clip4** (tree of 33c036d / 02ca8f2: afe1098 + the IOP tick; main md5 51851a43bb0ee9d90c39dbd32f78840a):
  first console run (`port/vu1clip/con_4`) everything works (movie 3758 pictures with sound, Save Complete, Load,
  `interpreted=0`, 0 declined) but the fight averaged **32.4 fps** (vu 11.26 us / run, worker 97 % busy) against
  update_clip3 39.6 and update_iopn5 38.0 (same count) in the runs just before. Fight re-runs: clip4 35.5
  (`con_4b`); paired back to back (`con_5a` / `con_5b`): **update_iopn5 37.7 vs update_clip4 35.5** (vu 10.32 vs
  11.36 us / run). **Not installed** (not clearly faster, ~2 fps below the default in the paired run); the console's
  default stays **update_iopn5** (read back 6ada03ed... after every run; twice the FTP restore after a clip4 run fell
  back to MTP and failed, `port/vu1clip/restore.sh` put update_iopn5 back and removed the test files, read back).
- Suspect for clip4's fight cost: the typed strip-clip path (kinds 6 / 33 / 35, ~10 % of the fight's runs) takes a 16 KB
  snapshot of the VU data block before its loops (runLit logs only the loops' store ranges, `logLoopStores`); on the A57
  that is a few us per run. Next agent: log the ranges as runLit does (lit pattern for unlit11Loop's output pass, skin28
  b + 1 / 3 / 4, snapshot only for generic loops), check the restores (GOW_VU1NAT_FORCE_DECLINE-style forced declines
  of the typed strip path), then paired A/B fights against update_iopn5 (`console_clip.sh <update> <dir> 1`, same
  session) and install if not slower. The x86 pkbench shows typed faster than the families for every kind (vif_f1 11.3
  vs 13.3 ms) but does not model the A57's memcpy cost.
- Steps 3 / 4 of the gow2-pktt order (the register file -> named state per decoder; typed per-slot carried state, the
  16 KB block only as an oracle) are not started: the typed decoders still run on a run-local VU1State and the VU data
  block; the per-vertex forms (kUnlitSt, noDiv, colDiv, posAb, unlitAb) read only constants from it, the lit / skin /
  wind / generic loops are the families' kernels on it.
- Next: kind 6 / 33 / 35 (0x11d0 path, 0x12b0 -> 0x16a8 strip clip test `Op::strip1728`, 0x1bb0 output pass 0x2320 via
  `nlit::unlit11Loop` / the nwind output loops, the clipper 0x1808 declined with the undo log), kind 5's 0x13f8 (stride
  doubled, vi2 per tag from tag.y bit 12); then step 3 (named locals instead of the register file) per decoder. Scripts (not in git): `port/vu1clip/chk.sh [rec]` (x86 build + checks),
  `paths_all.sh` (runLit pc paths of the clip kinds), `build_sw.sh <update>` (private Switch build: build_private.sh tag
  clip, copies /root/src-clip + /root/clip-switch-build), `console_clip.sh <update> <dir> [phases]` (full check, restores
  the console's default by md5, says RESTORE FAILED when FTP dropped), `restore.sh <default> <dir>`, `install.sh`,
  `fps.py <run1 log>` (fight fps: [gs-dk] presents of the last 30 windows).

## IOP: 989snd's whole tick native, new default update_iopn5 (agent gow2-iopn5, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "989snd's tick 0x108c4 as one native call", "Remaining".
- **THE console default now: update_iopn5** (`port/switch/out/update_iopn5/`, **main md5
  6ada03ed0d53822e38ac809979b5a82a**, npdm f5ea5ffbe7ab9945d71c766be288024d, installed 2026-11-12 02:53 and read back)
  = ext gow2-def10 753ac8d = gow2-switch 49ac341 (update_gstex4's GS store + gow2-clip's typed decoders up to
  kinds 8-17) + gow2-iop e9f21fb. Every agent restores **update_iopn5** after a test (`port/iopnat/console_snd3.sh` /
  `console_snd4.sh` default `DEFAULT_UPDATE=update_iopn5`). Before the install the console had update_gstex4.
- Native now (ext gow2-iop 4289103, e9f21fb): 989snd's tick 0x108c4 as one call (voice loop, sound list, stream ticks
  incl. refill SignalSema and stream end, block-sound end / free); cmd 0x5a (wrapper 0x1110 -> 0xb484: the stream
  upload VoiceTrans + VoiceTransStatus with all five arguments); new `IopNativeWrites::signal` +
  `IopNativeServices::signalSemaphore`. Override lines `989nomid_irx 108c4 snd_tick`, `989nomid_irx 1110
  snd_cmd5a_stream_upload` in tools/iop/native_overrides.txt (iopn files regenerated; Switch inputs
  `/root/g2sw/inputs-iopn5` = /root/g2sw/inputs with them).
- PC shadow (u6_shadow, sndgp 190 s, bin19 = e9f21fb): tick 46 113 calls **0 mismatches**, 3 unverifiable (another
  thread ran inside: 76k-92k cycles vs 5-7k), 82 declined (99.8 % served); 5a 904 calls 0 mismatches; every earlier
  piece 0 mismatches.
- PC native (n5_nat, bin18 = 4289103): `interpreted=0` and `missing_audible=0` in all 37 windows; compiled 989NOMID
  instructions per 5 s **1.79 M -> 0.44 M** (t6_nat -> n5_nat); PCM RMS per 10 s vs the oracle run within the
  run-to-run spread (iop-native.md). Trace compare without getter lines (`u5n5_cmp_noget.txt`): 99.61 % equal segments, 4.81 % differing calls (noise).
- Switch: `update_iopn5` (main md5 **6ada03ed0d53822e38ac809979b5a82a**, ELF /root/elf_update_iopn5.elf) = branch
  gow2-def10 753ac8d (= gow2-switch 49ac341 + gow2-iop e9f21fb; `port/iopnat/build_sw5.sh gow2-def10 update_iopn5`,
  own SRC /root/src-gow2-iop, BUILD_DIR /root/gow2-iop-build, INPUTS /root/g2sw/inputs-iopn5).
  **Console check passed** (handheld, max clocks, card copy; `port/iopnat/con_iopn5/`): movie 3758 pictures with
  sound, Save Complete, fight 38.1 fps avg (31.0-42.2; update_gstex4 35.9), Load into gameplay, `interpreted=0`,
  `missing_audible=0` everywhere; console restored to update_gstex4 (read back b4bfef35...).
  Merged into **gow2-switch 02ca8f2**; `/root/g2sw/inputs/iopn` updated (old: `inputs/iopn.pre-gow2-iopn5`): builds
  of gow2-switch HEAD must use INPUTS=/root/g2sw/inputs (inputs-snd2 lacks the 108c4 / 1110 stubs: the tick would
  stay compiled, still correct).
- After e9f21fb (PC only, not on the console): ext fccb164 a child sound's end native (shadow u7: tick 0 mismatches,
  65 declined).
- Scripts (not in git, port/iopnat/): sndgp.sh (PC run), cmp5.sh (native vs oracle), build_sw5.sh, console_snd4.sh,
  status_section.py (edits only this section of status.md), cmp_inputs.sh (WSL input snapshot md5s).
- **Next (task order unchanged)**: merge fccb164 into gow2-switch with the next default; the tick's last declines and
  the RPC side (989snd batch 0x177c as one native call, the remaining commands, SMPD's stream thread / RPC server /
  loaders) until 989NOMID and SMPD are not loaded; then task 4 (IOP kernel HLE / run loop / clock out of the shipped
  path, libmc2-level save store with play.mcd migration, movie / SPR / CSR direct calls). Order and pointers:
  iop-native.md "Remaining".

## IOP: 989snd tick fallbacks + RPC side, new default update_iopn6c (agent gow2-iopn6, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "The tick's last fallbacks", "The batch 0x4d as one native call", "Remaining";
[switch.md](switch.md) "Default update_iopn6c".
- **THE console default now: update_iopn6c** (`port/switch/out/update_iopn6c/`, **main md5
  7194066c3fcef2523680b99096e5c981**, npdm f5ea5ffbe7ab9945d71c766be288024d, installed 2026-11-12 05:18 and read back)
  = **gow2-switch 765992f** (gow2-clip's 7ebed7f + gow2-iop 6095c38; update_iopn5's source 753ac8d is an ancestor).
  Every agent restores **update_iopn6c** after a test (`port/iopnat/console_snd6.sh` takes `DEFAULT_UPDATE=`). Before
  the install the console had update_iopn5.
- Native now (ext gow2-iop 537b3be, da8f4a1, 8827158, d04668a, 6095c38): 989snd's tick with all its former fallbacks
  (grains 5 / 8 / 9 / 24 / 39, 0x3f94 sound start, 0xf1d0 in general, 0x12a78 stream end, 0xf728, the effect change:
  0 tick declines in sndgp), the batch 0x177c as one native call (hand-over to the IRX loop at the first command not
  served), cmds 0x09 / 0x0a (`iopSnd989Command`), SMPD fn 0a (sound start via #114) and fn 13 (descriptor word).
- PC (sndgp 195 s): shadow v1 .. v9 **0 mismatches** in every path (v9 = 6095c38); native w5: batches 90.5 % whole,
  `interpreted=0` / `missing_audible=0` in all windows, compiled 989NOMID per 5 s 0.44 M (gow2-iopn5) -> **0.203 M**.
- Console (handheld, max clocks, test card copy): update_iopn6 (gow2-def11, up to 8827158) and **update_iopn6c** both
  passed (`port/iopnat/con_iopn6/`, `con_iopn6c/`): movie 3758 pictures with sound, Save Complete, fight 38.9 / **39.0
  fps** (update_iopn5 39.0 by the same measure, `port/iopnat/con_sum.py`), Load into gameplay, 0 interpreted, 0
  missing_audible; 6c: batches 93 % whole in the fight, compiled 989NOMID 0.178 M per 5 s there (update_iopn5 0.520).
- Merged gow2-iop 6095c38 into **gow2-switch 765992f** (the merge touches only ps2xIOP). `/root/g2sw/inputs/iopn`
  updated (old: `inputs/iopn.pre-gow2-iopn6`; 989nomid stubs 04ec / 0518 / 177c); `/root/g2sw/inputs-iopn6` holds
  the same content (used to keep the /root/gow2-iop-build VU1 pregen path). update_iopn6 / 6b are superseded.
- **Next (task order)**: the rest of task 3 - grain 7 (0x5b50, a plugin call from a grain) and grain 4 (0x4ef4, LFO
  start 0x22cc), the batch's remaining SMPD functions (0x4c fn 06 / 0c / 07 / 1f / 10 / 03 / 1c / 1d / 22, 0x68 fn 0f /
  0d, cmd 0x4e / 0x0e / 0x0f / 0x64 / 0x0b), boot commands 0x00 / 0x3b / 0x3c / 0x3e, the bank loader (server 0x1964,
  #9 0x80f0), the RPC servers, 989snd's stream loader and SMPD's threads, until 989NOMID and SMPD are not loaded; then
  task 4. List with sizes: iop-native.md "Remaining" item 0.
- Scripts (not in git, port/iopnat/): build_sw6.sh, inputs_iopn6.sh, cmp_inputs6.sh, console_snd6.sh (DEFAULT_UPDATE
  required), install6.sh, con_sum.py (console log summary), iopn6_section.md (this text). PC builds: `cmake --build
  out/build --config RelWithDebInfo --target ps2EntryRunner -- -m:2` in ext/PS2Recomp-iop, copies `port/iopnat/bin21..
  bin30`; regenerate the iopn files into a scratch folder and copy only the changed ones (all objects rebuild otherwise).

## Native packet path 6: strip-clip undo without the snapshot (agent gow2-clip2, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 6". Console default: **update_iopn6c** (gow2-iopn6; main md5 7194066c...,
gow2-switch 765992f = this work's 7ebed7f + gow2-iop): the default already contains everything below.
- Done (ext gow2-switch 035162d): the typed strip-clip path (kinds 6 / 33 / 35) logs the loops' store blocks (lit /
  skin pattern; the generic kernels by `nmisc::loopKind` / `litPatternKind`) instead of the 16 KB snapshot: vif_f1 832
  strip runs / 0 snapshots, vif_g1 1200 / 0.
- Done (ext 7ebed7f): the clip path's generic loops log the same way (vif_g1 744 snapshots -> 0; 20 runs of kind 31 in
  vif_f1 / vif_g2 still snapshot: a kernel outside `litPatternKind`).
- Exact: pktcheck on the three streams + `reccheck.sh all`, x86 + aarch64, 0 differ. Forced declines
  (`GOW_VU1PKT_FORCE_DECLINE=1`, tools only: strip-clip and generic clip-path runs decline after their last store, runKind
  compares the restored block): vif_f1 844, vif_g1 1944, vif_g2 8 forced, **0 not restored**, x86 + aarch64.
- Console (handheld, max clocks, card copy; `port/vu1clip/pair.sh`, logs `port/vu1clip/con_6_*`, `con_7_1`):
  update_clip5 (035162d, md5 db6b4476...) vs update_iopn5 A B B A: 36.9 / 34.3 vs 34.5 / 36.5 fps (vu 10.85 / 11.10 vs
  10.98 / 11.14 us / run): equal (clip4 had been 2 fps below). update_clip6 (7ebed7f, md5 73cf758e...) full check
  passed: movie 3758 pictures with sound, Save Complete, Load into gameplay, fight 33.5 fps (vu **10.50** us / run, the
  lowest measured; a heavier fight: 76 k runs / s), 0 declined, `interpreted=0`. Not installed separately: gow2-iopn6
  installed update_iopn6c (contains 7ebed7f; its check: fight 39.0 fps) meanwhile.
- Incident (05:18-05:40): after a dropped FTP restore my retry put update_iopn5 back over the just-installed
  update_iopn6c (the scripts restored a hard-coded / auto-detected default). Fixed: update_iopn6c put back, read back
  7194066c..., test files removed. `console_clip.sh` / `pair.sh` now require `DEFAULT_UPDATE=` (the default named here)
  and never restore "whatever the console has".
- **Next (steps 3 / 4 of the order, not started)**: named typed state per decoder instead of the run-local VU1State, and
  the family kernels (lit, skin, winding, clipper, particle, movie) as per-vertex typed code; the per-kernel register
  inventory is in vu1.md ("Step 3 starting point"). Then typed per-slot carried state with the 16 KB block and the
  register file only as a reference behind a flag. Checks as above (pktcheck, reccheck all, forced declines, x86 +
  aarch64); console runs: `DEFAULT_UPDATE=update_iopn6c bash port/vu1clip/console_clip.sh <update> <dir> [phases]`
  from the GoW1 repo root; a new default must contain 765992f.

## Native packet path 7: family kernels as typed per-vertex code (agent gow2-nat8, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 7" (incl. "Console cost per kernel"). No default installed by this agent;
the typed kernels reached the defaults through gow2-switch: update_iopn8 / iopn9 have 72c3be0 / ad6111b (buffered
drivers), every build from gow2-switch >= d12fbfa (e.g. gow2-iopn10's 40c1b90) has the current drivers.
- Done (ext gow2-switch 86fffd8 .. d12fbfa, `ps2_vu1_pkt_vtx.inl`, namespace `vu1pkt::tv`): typed per-vertex forms (a
  set-up struct of named values, stage A = a vertex's loads, stage B / C = its stores; prime-pass stores and exit
  registers reproduced) of litLoopT, skinLoopT, skin28LoopT, unlit11Loop (0x2320), loopAd23 (fight bodies), loop0f46,
  texDivLoop, loop3ee4<Div>; d3::vertices* fed by `d3::VtxSetup`. Every call of these in the three streams is typed.
- Exact on every commit: `tools/vu1/pkt/fullcheck.sh` (pktcheck; `GOW_VU1PKT_KCHECK=1` = each typed call against the
  family kernel on copies, all 1024 qw + vf / vi / ACC / Q / I; forced declines; reccheck all): 0 differ, kcheck-bad 0,
  0 not restored, x86 + aarch64.
- Console (handheld, max clocks, card copy; `port/vu1clip/pair.sh` / `nat8_runs.sh`, logs `port/vu1clip/con_n8_*`,
  `ktime.py`): per-kernel cost with `GOW_VU1PKT_KTIME=1` (update_nat8g, session 63, ns per call typed / kernel): lit 2772
  / 2658, skin 1159 / 1289, skin28 2895 / 2925, unlit11 4912 / 4210, ad23 833 / 1174, f46 963 / 1178, texdiv 5341 / 5515,
  3ee4 6215 / 6954: -5.6 % on the fight's call mix. Fights (vu us / run, fps): update_iopn9 10.99 / 10.21 / 9.88 / 9.94
  (38.5 / 37.7 / 37.9 / 37.2), update_nat8g (d12fbfa) 10.91 / 10.47 / 10.33 / 11.00 (37.7 / 33.3 / 36.2 / 37.7),
  nat8g `GOW_VU1PKT_TV=0` (the kernels) 10.93 / 11.20. The session spread of one binary (~+-0.5 us) is as large as the
  differences: nat8g not installed (not shown equal to iopn9 in fps), no verdict yet between the driver variants.
- Incident (11:44-12:00): my queued full check of update_nat8g started right after gow2-iopn10 installed update_iopn10b
  and had read update_iopn9 as the default from status.md; stopped, then update_iopn10b reinstalled with
  `port/vu1pktt/install.sh` (read back main 6d376020..., npdm f5ea5ffb...), test env.txt / pnach / cards deleted, lang/
  kept. Scripts that queue sessions must re-read the default right before each restore (nat8_runs.sh reads it once).
- Tools: `GOW_VU1PKT_TV=<mask>` (bits: 1 lit 2 skin 4 skin28 8 unlit11 16 ad23 32 f46 64 texdiv 128 3ee4; 0 = the
  family kernels), `GOW_VU1PKT_KTIME=1` (per kernel calls / ns in the game's [vu1pkt] line), pair.sh `<update>:A=1,B=2`
  sessions, holds the console lock for the whole sequence, TRANSFER=ftp.
- Still on the register file / kernels: windLoop (8 / 9 / 13 / 14), generic loop7137 / loop66bf / loop541e, the nwind
  output loops (0x2438 / 0x21f8 / 0x2250), kCullClip, the clipper (declines), particle / movie programs (runFamily);
  every decoder's set-up (step 3b) and the carried 16 KB block (step 4) unchanged.
- Next: (1) more A / B sessions (>= 6 per side, or TV masks in one binary) to settle the drivers' A57 cost; lit (+4 %)
  and unlit11 (+17 %) are the typed forms still slower than their kernels; (2) windLoop and the remaining generic
  kernels; (3) step 3b: the decoders' set-up on named variables feeding the set-up structs; (4) step 4.

## IOP: grain 4, SMPD fn 0c / 1c / 1d / 1f, cmds 0x0b / 0x64 / 0x4e (agent gow2-iopn7, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "Grain 4, SMPD fn 0c / 1c / 1d / 1f, cmds 0x0b / 0x64 / 0x4e", "Remaining" item 0
(the new order a-d).
- **THE console default now: update_iopn7** (`port/switch/out/update_iopn7/`, **main md5
  60762070dc65cb73289efc3720872ece**, npdm f5ea5ffbe7ab9945d71c766be288024d, installed 2026-11-12 and read back) =
  **gow2-switch 88a7b01** (765992f = update_iopn6c's source is an ancestor). Every agent restores **update_iopn7**
  after a test (port/iopn7/console_snd7.sh reads it from here at restore time). Before the install: update_iopn6c.
- Native now (ext gow2-iop 25108ac): 989snd grain 4 (LFO set / start), SMPD fn 0c (stop: object stop methods and
  989snd #32 / #29), fn 1c / 1d / 1f through cmd 0x4c, cmds 0x0b / 0x64 / 0x4e (new 989nomid stubs 0544 / 05bc / 05e0
  in tools/iop/native_overrides.txt: regenerate the iopn files). Grain 7 was looked at: it calls SMPD fn 00 (start by
  name) / fn 20, both part of SMPD's stream core, still IRX.
- PC (sndgp 195 s, bin31): shadow x1 **0 mismatches** in every path; native x1 `interpreted=0` / `missing_audible=0`,
  batches 92.5 % whole (w5 90.5 %), compiled 989NOMID per 5 s 0.203 -> 0.191 M, trace compare 99.62 % / 4.06 % (noise
  98.58 % / 7.27 %), PCM RMS -3.2 .. +3.2 %.
- Console (handheld, max clocks, test card copy, `port/iopn7/console_snd7.sh`, logs `port/iopn7/con_iopn7/`): movie 3758
  pictures served and ended with sound, Save Complete (17 -> 19 -> 20 -> 11), Load into gameplay (3 -> 5 -> 6 -> 9 ->
  11), `interpreted=0` / `missing_audible=0` in every window; batches in the fight 93.9 % whole (update_iopn6c 92.8 %),
  iop_ms per 5 s in the fight 534-725 (update_iopn6c 729-902). Fight fps: 36.4 in the first run; an A/B in one session
  (`con_ab_update_iopn6c` / `con_ab_update_iopn7`): update_iopn6c **36.8**, update_iopn7 **39.4** (update_iopn6c's own
  check: 39.0): the fight measure varies by ~3 fps between sessions, no regression. Two restores found no transfer
  at the end (FTP gone right after the game closed): `port/iopn7/cleanup7.sh` (test files deleted, install, read back)
  did it afterwards.
- Merged gow2-iop 25108ac into **gow2-switch 88a7b01** (ps2xIOP only; 765992f is an ancestor). Switch inputs: new
  iopn_989nomid file in `/root/g2sw/inputs/iopn` (old: `inputs/iopn.pre-gow2-iopn7`) and in `/root/g2sw/inputs-iopn6/iopn`
  (old: `inputs-iopn6/iopn.pre-gow2-iopn7`; that folder is what /root/gow2-iop-build is configured with).
- `989 ERROR 55` explained (iop-native.md "Remaining"): 989snd's error 0x37 in the stream channel step 0x1324c (a
  stream out of data during the New Game load / the movie on the console); the native step declines on that path and
  the IRX code reports it, so it is not a native-code difference; PC runs never show it. Not fixed (CD / loader timing).
- **Next**: iop-native.md "Remaining" item 0 a-d: SMPD's streaming core with its threads first (fn 06 459 / grain 7's
  fn 00 116 / fn 07 16 / 0x68 fn 0f 16 per 195 s), then fn 10, the effect commands 0x0e / 0x0f (SPU RAM allocator),
  boot commands, the bank loader and 989snd's servers / stream loader thread; then task 4.
- Scripts (not in git, port/iopn7/): pair.sh (shadow + native sndgp runs of one binary), inputs_iopn7.sh, build_sw7.sh,
  console_snd7.sh (console_snd6.sh that reads the default to restore from this file at restore time), batchstat.py
  (batch sub-commands by fn from a sound trace).

## IOP: SMPD fn 06 / fn 07 native, new default update_iopn8 (agent gow2-iopn8, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "SMPD fn 06 / fn 07: native code with waits", "Remaining" item 0 a (with the
plan for the stream threads).
- **THE console default now: update_iopn8** (`port/switch/out/update_iopn8/`, **main md5
  b1f2997204c28a73486c4d022442e6d4**, npdm f5ea5ffbe7ab9945d71c766be288024d, installed 2026-11-12 and read back) =
  **gow2-switch fef0126** (88a7b01 = update_iopn7's source is an ancestor; includes gow2-nat8's 72c3be0). Every agent
  restores **update_iopn8** after a test. Before the install: update_iopn7.
- Native now (ext gow2-iop ea606b1): SMPD fn 06 (0x7148, the EE reads a stream; waits for the transfer thread) and
  fn 07 (0x71dc, a stream's end: 0x1764 / 0x1710 / 0x1908 / 0x1824), run with their side effects in the 989snd RPC
  server's context (WaitSema outside a thread through the new `waitSemaphoreOutsideThread`, ioman close through
  `callImport`, 989snd #29 through `iopSnd989StopHandle`). No new override stubs (plugin calls arrive by jalr): the
  iopn files are unchanged.
- PC (sndgp 195 s, bin34): shadow 0 mismatches (fn 06 450 calls, fn 07 16, cycles exact), native `interpreted=0` /
  `missing_audible=0` in all windows, compiled SMPD per 5 s 0.214 -> 0.189 M, trace compare 99.55 % / 4.67 % (noise
  98.58 % / 7.27 %).
- Console (handheld, max clocks, test card copy, `port/iopn8/console_snd8.sh`, logs `port/iopn8/con_iopn8/`): movie 3758
  pictures served and ended with sound, Save Complete, Load into gameplay, `interpreted=0` / `missing_audible=0` in every
  window, fn 06 / 07 0 declined; fight 33.8 fps (update_iopn7 36.4 / 39.4 in its sessions; ~3 fps session spread;
  recorded, not chased: native first). No `989 ERROR 55` in these runs (not claimed fixed: it is CD / loader timing).
- **Next** (iop-native.md "Remaining" item 0 a-d): SMPD's stream threads as native threads (transfer thread 0x5cb8
  first, then the reader 0x5900 and the CD thread 0xda4; the design is in "Remaining" a), fn 00 / fn 20 (grain 7),
  0x68 fn 0f / 0d, fn 03 / 1e / 21 / 22 (these use SMPD's allocators 0x430c / 0x4330 / 0x3c5c and 989snd #75 / #79:
  together with item c's SPU RAM allocator), then fn 10, cmds 0x0e / 0x0f, the boot commands, the loaders; then task 4.
- Scripts (not in git): port/iopn8/ (build_sw8.sh, console_snd8.sh, install8.sh, cleanup8.sh; listings smpd.lst / 989.lst
  made by tools/iop/irxlist.py).

## IOP: SMPD's transfer thread as a native IOP thread (agent gow2-iopn9, 2026-11-12)
Details: [iop-native.md](iop-native.md) "SMPD's transfer thread as a native IOP thread", "Remaining" item 0 a.
- **THE console default now: update_iopn9** (`port/switch/out/update_iopn9/`, **main md5
  17fff3e6b928377281896a7f4a79fabe**, npdm f5ea5ffbe7ab9945d71c766be288024d, installed 2026-11-12 and read back) =
  **gow2-switch 91d3241** (fef0126 = update_iopn8's source is an ancestor). Every agent restores **update_iopn9** after a
  test. Before the install: update_iopn8.
- Native now (ext gow2-iop 807b57c, merged into **gow2-switch 91d3241**): SMPD's transfer thread 0x5cb8 (entry 0x6d00)
  runs as native code inside its IOP thread: pieces between its semaphore imports, WaitSema inside the thread through
  the kernel (`waitSemaphoreInThread`; a blocked thread re-enters the entry and continues by its thread id).
  `GOW_NATIVE_SMPD_XFER=0` runs the IRX thread. The iopn files are unchanged.
- PC (sndgp 195 s, bin35, runs `port/iopnat/z1_*`): shadow 0 mismatches (6000+ pieces), native `interpreted=0` /
  `missing_audible=0`, compiled SMPD per 5 s 0.189 -> 0.191 M (noise).
- Console (handheld, max clocks, test card copy, `port/iopn9/console_snd9.sh`, logs `port/iopn9/con_iopn9/`): movie 3758
  pictures served and ended, Save Complete (17 -> 19 -> 20 -> 11), Load into gameplay (3 -> 5 -> 6 -> 9 -> 11),
  `interpreted=0` / `missing_audible=0` in every window of the three runs, the native transfer thread served the whole
  session (0 DMAs refused), fight 36.5 fps avg (27.8-59.0; update_iopn8 33.8, update_iopn7 36.4 / 39.4: session
  spread), no `989 ERROR 55`.
- **Next** (iop-native.md "Remaining" item 0 a, with the reader's survey): SMPD's reader 0x5900 as a native thread (needs
  an in-thread DelayThread, the CD imports through `callImport`, native 989snd #49 / #28 for the audio stream callback
  0x2080 -> 0x1fac), then the CD thread 0xda4 and the stream thread 0x2428 .. 0x24ac; then fn 00 / fn 20, 0x68 fn 0f /
  0d, items b-d, task 4.
- Scripts (not in git): port/iopn9/ (build_sw9.sh, console_snd9.sh, install9.sh, cleanup9.sh).

## IOP: SMPD's reader and CD threads as native IOP threads, new default update_iopn10b (agent gow2-iopn10, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "SMPD's reader thread as a native IOP thread", "SMPD's CD thread as a native IOP
thread", "Remaining" item 0 a.
- **THE console default now: update_iopn10b** (`port/switch/out/update_iopn10b/`, **main md5
  6d3760208f51667e3af70932b1bc6c2a**, npdm f5ea5ffbe7ab9945d71c766be288024d, installed 2026-11-12 ~11:50 and read back) =
  **gow2-switch 40c1b90** (91d3241 = update_iopn9's source is an ancestor; includes gow2-nat8's d12fbfa). Every agent
  restores **update_iopn10b** after a test. Before the install: update_iopn9.
- Native now (ext gow2-iop fcdcdd0 reader, d705ba9 CD thread): SMPD's reader thread 0x5900 (entry 0x6cdc) and CD thread
  0xda4 (= the stream step 0x2428 per stream and tick, the hottest compiled SMPD code) run as native code inside their
  IOP threads: pieces between their imports (CD / ioman / sceCdStatus through `callImport`, DelayThread in the thread,
  989snd #25 native); the IRX code they still call (the stream callback 0x2080 = 989snd #49 / #28, 0x1764, 0x1534,
  0x230, 0x2a10(0)) through `IopNativeCall::jump`. `GOW_NATIVE_SMPD_READ=0` / `GOW_NATIVE_SMPD_CDT=0` run the IRX
  threads. tools/iop/native_overrides.txt has new `smpd_irx 6cdc` / `da4` stubs: the iopn files are regenerated
  (ext/PS2Recomp-iop and /root/g2sw/inputs*/iopn have the new iopn_smpd file, md5 c4af2a7d...; the old one is kept as
  `iopn_smpd_irx_4cd00.cpp.pre-gow2-iopn10`; builds of gow2-switch from 777d7e7 on need it). The IOP kernel's
  GetSystemTimeLow (thbase:43) is handled now (it returned the caller's v0).
- PC (sndgp 195 s; runs `port/iopnat/r1_*`, `r2_shadow`, `r3_*`, `r5_shadow`): shadows **0 mismatches** (reader 22000+
  pieces, CD thread 24000+, transfer thread / fn 06 / fn 07 0; the 989snd shadow's 20 known tick replay lines as before);
  native `interpreted=0`, `missing_audible=0` in every window, no `989 ERROR`, 0 imports missing; compiled SMPD per 5 s
  window 0.152 M (gow2-iopn9) -> 0.114 M (reader) -> **0.017 M** (+ CD thread); trace compare shadow vs native r1 99.65 %
  / 3.44 %, r3 99.16 % / 6.97 % (noise 98.58 % / 7.27 %).
- Console (handheld, max clocks, test card copy, `port/iopn10/console_snd10.sh`, logs `port/iopn10/con_iopn10b/`): movie
  3758 pictures served and ended with sound, Save Complete, Load into gameplay, `interpreted=0` / `missing_audible=0` in
  every window, fight 39.5 fps avg (36.0-44.0; update_iopn9's check by the same fps.py measure 35.0). A stream ran dry in
  the fight and after the load ("STREAMER ERROR OUT OF DATA RH1001C.VPK", `989 ERROR 55` / `125`): the same happened
  with the IRX threads in gow2-clip's console fights (`port/vu1clip/con_1`, `con_5a`): CD / load timing, watch it.
  update_iopn10 (777d7e7, the reader only, md5 26258a6f...) was built, not run.
- **Next** (iop-native.md "Remaining" 0 a-d): 989snd #49 0x115a4 / #28 0xd668 and SMPD 0x1534 native (the stream
  callback and the fade step still run as IRX code from the native threads), 0x1764 as a native stream end inside a
  thread (the fn 07 code with in-thread waits), fn 00 / fn 20 (grain 7), 0x68 fn 0f / 0d, then fn 03 / 1e / 21 / 22 and
  the SPU RAM allocator (item b / c), the boot commands and loaders (item d), task 4 (kernel HLE, run loop, clock; libmc2
  save store; movie / scratchpad DMA / FINISH as direct calls).
- Scripts (not in git): port/iopn10/ (inputs10.sh, build_sw10.sh, console_snd10.sh, install10.sh).

## Native packet path 8: the remaining vertex loops typed, kself (agent gow2-nat10, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 8". No default installed by this agent (no console run); the console
default stays as recorded above (update_iopn10b unless a later section says otherwise). The typed forms are on by
default in every build from gow2-switch >= 2041679.
- Done (ext gow2-switch ced4c92, 7d86262, 2041679; `ps2_vu1_pkt_vtx.inl`): windLoop (kinds 8 / 9 / 13 / 14) as
  `tv::windTag` (three vertices deep, the ADC word from the winding of the last two edges), loop7137 / loop66bf / loop541e
  (nmisc kinds 17 / 27 / 11) as `tv::tagX<L7137 / L66bf / L541e>`, the strip-clip output loops 0x2250 / 0x21f8 / 0x2438
  (Op form) as `tv::outTag<outl::L2250 / L21f8 / L2438>`. Every vertex loop the typed decoders call is typed now: KCHECK's
  `generic` list is empty in all three streams; the kernels / Op forms run only as the oracle and where a typed form
  declines.
- New tool **kself** (`tools/vu1/pkt/kself.cpp`, in fullcheck.sh; `sync.sh pktcheck reccheck kself`): the typed forms
  against their kernels on random register files / VU memory (special values included), everything compared incl. MAC
  flags. It found a real difference the recordings never hit (windTag missed the main call's entry re-normalisation of
  vf2 / vf3 / vf11 / vf27 / vf28: a denormal left by an unchecked ADD), fixed in 2041679. 0x2438 / 0x21f8 are not in
  the VIF recordings: kself is their only check (~12500 random cases each, 0 differing).
- Exact on every commit: fullcheck.sh x86 + aarch64: 0 packets / carried qwords differing, kcheck-bad 0, forced declines
  all restored, reccheck 0 differ, kself 100000 cases 0 differing.
- Not measured: console cost (KTIME ids: `GOW_VU1PKT_TV` bits 256 wind, 512 l7137, 1024 l66bf, 2048 l541e, 4096 o2438,
  8192 o21f8, 16384 o2250). windTag has no chunk path (one FastOps test per pass, as the kernel's step()); tagX / outTag
  use the kernels' exact operations (the Op forms went through the register file per op: likely no slower).
- Still on the register file: kCullClip (vu1hle, cycle-timed MAC / clip flag rings: the clip path's 0x0cd8 loop), the
  rest of the clip path (nmisc::clipPath, strip1728, the clipper: declines), the particle and movie programs (runFamily);
  step 3b (each decoder's set-up into the set-up structs from named values, not the register file) and step 4 (typed
  per-slot carried state instead of the 16 KB block).
- Next: (1) kCullClip typed (needs its flag ring semantics: the FMAND / fcget reads take the writers by issue cycle;
  model them as named per-vertex flag values); (2) step 3b, starting with the decoders whose loops are all typed (lit /
  skin / skin28 / generic kinds): the set-up's register writes as Setup fields; (3) step 4; (4) the particle / movie
  programs. A console check of a build with these typed loops (title, movie, gameplay, fight fps paired vs the default)
  before calling any of it a default.

## IOP: the IRX code SMPD's native threads called, native (agent gow2-iopn11, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "The IRX code SMPD's native threads called, native", "Remaining" item 0 a.
- **The console default is unchanged: update_iopn10b** (main md5 6d3760208f51667e3af70932b1bc6c2a, gow2-switch 40c1b90).
- Native now (ext gow2-iop 0a7dd40 + 707d665, merged into **gow2-switch 22cd1da**): in SMPD's CD thread 0x1534 (the
  Engine's streamApply) and 0x2a10(0); 0x1764 (a stream's end) inside the reader / CD thread as resumable states with
  in-thread waits; the reader's stream callback 0x2080 -> 0x1fac with **989snd #49 0x115a4** (stream start: 0x113a0 /
  0x18140 / 0x18a0c / 0x11ef8 / 0x18af4 / 0x18308) and **#28 0xd668 / 0x125e0** (resume incl. its LIBSD pitch / volume
  path), in two pieces with a time-slice end (`ROp::Yield`) after #49 so that 989snd's stream loader thread runs in
  between as with the IRX code. `GOW_NATIVE_SMPD_CALLS=0` runs them as IRX code. No new override stubs: the iopn files
  are unchanged.
- PC (sndgp 195 s; runs `port/iopnat/a1_*`, `a4_*`, `a5_shadow`): shadows 0 mismatches (CD / reader 22000+ pieces each;
  callback pieces with LIBSD and 989snd data checked; 6 store differences in interrupted callback pieces where the IRX's
  loader thread ran inside the piece, counted as "interleaved"); native `interpreted=0`, `missing_audible=0`, no `989
  ERROR`, callbacks 6 / 6 native; trace compare a1 99.64 % / 3.83 % (noise 98.58 % / 7.27 %); a2 (callback as one
  piece) 98.17 % / 8.15 % (why it is two pieces now); a4 (two pieces) 99.25 % / 6.86 %.
- **Built, not run on the console: update_iopn11** (`port/switch/out/update_iopn11/`, main md5
  fba6c7770455a0ae8cc2bac919b96262, gow2-switch 22cd1da; contains 40c1b90). The console was unreachable at 13:00 (bot and
  FTP time out: off / asleep). It also contains gow2-nat10's typed VU1 loops (on by default since gow2-switch 2041679,
  never console-checked): its full handheld check must pair the fight fps against update_iopn10b (run phase 1 of
  `port/iopn11/console_snd11.sh` with both packages) and look at the graphics (wind / cloth, clipped geometry); on a
  regression bisect with `GOW_VU1PKT_TV` bits 256 .. 16384 (each switches one new form off) and report, do not install.
- **Next**: the console check above; then fn 00 (iop-native.md "Remaining" 0 a: the stream open 0x6a18, run in place),
  fn 20, 0x68 fn 0f / 0d; then task 2 (fn 03 / 1e / 21 / 22 with SMPD's allocators 0x430c / 0x4330 / 0x3c5c and 989snd
  #75 / #79, cmds 0x0e / 0x0f, fn 10 = #67 / #68), task 3, task 4.
- Scripts (not in git): port/iopn11/ (build_sw11.sh, console_snd11.sh, install11.sh, check_default.sh = read back the
  installed main against the recorded default).

## Native packet path 9: the clip path's cull loop and tags typed (agent gow2-nat11, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 9". No default installed by this agent so far; the console default stays
as recorded above (update_iopn10b unless a later section says otherwise).
- Done (ext gow2-switch c837c68, `ps2_vu1_pkt_vtx.inl`): kCullClip as `tv::cull` (Setup / Pipe of named values, clip codes and
  the clip register as plain values, no flag rings or cycle counts) and the clip path's tag part `nmisc::clipTags` as
  `tv::clipTagsT` (tag scan + per-tag set-up from VU memory as named values feeding cull::Setup / Pipe; registers written
  once at the end). `nmisc::clipPath` = `clipTags` + `clipTail`; the typed decoders call `tv::clipTagsChecked` +
  `clipTail` (Op form), the families keep the Op form + kCullClip.
- Exact: fullcheck.sh x86 + aarch64 (0 differing, kcheck-bad 0 incl. ctags, forced declines restored, reccheck 0, kself
  100000 cases 0 differing incl. the new `cull` case).
- KCHECK / KTIME id `ctags` = `GOW_VU1PKT_TV` bit 32768 (off: the Op form + kCullClip as before).
- **Console check of update_nat11a** (`port/switch/out/update_nat11a/`, main md5 263a3b008765feeaad82e9ab98346493, npdm
  f5ea5ffb..., gow2-switch c837c68 = update_iopn12's 2041679 + this commit; handheld, max clocks, card copy; scripts
  `port/nat11/pair.sh`, `console_nat11.sh`; logs `port/nat11/con_a_*`, `con_b_*`, `con_c`): fights (fps.py, 30 windows)
  A B B A vs update_iopn10b: 36.4 / **36.7 / 37.3** / 35.5 (vu 10.70 / 9.98 / 10.01 / 12.08 us / run); A B A vs
  update_iopn12: 36.3 / **38.8** / 36.4 (vu 10.32 / 9.97 / 10.55); full run (con_c): intro movie 3758 pictures served and
  ended, `missing_audible=0` / `interpreted=0` in every window, 0 declined runs, no 989 / STREAMER errors, fight 36.7,
  Save Complete on the card copy, Load from a fresh boot into gameplay; fight / load screenshots normal (clipped geometry
  near the camera included). update_iopn12 restored and read back after every session (47587aab...).
- **Not installed**: correct and not slower, but gow2-switch had moved on to f1e56ce (gow2-iopn12's fn 00 merge, which
  contains c837c68) while the check ran, and a default must be built from HEAD; gow2-iopn12 held the console with its own
  build of that line at 14:46. Any default built from f1e56ce or later carries this work.
- Next: clipTail typed (0x0908-0x0c10: integer bookkeeping + moduleCall, fits step 3b), strip1728 / the strip-clip output
  pass, the clipper (declines: polygon clipper, kind 3's 8 runs in vif_g1, kind 31's 4 in vif_g2); the particle and movie
  programs; step 3b (each decoder's set-up into Setup structs from named values; start with runUnlit<K>'s prologue for the
  kinds whose loops are all typed), step 4 (typed per-slot carried state instead of the 16 KB block).

## IOP: SMPD fn 00 native, new default update_iopn12b (agent gow2-iopn12, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "SMPD fn 00", "Remaining" item 0 a.
- **THE console default now: update_iopn12b** (`port/switch/out/update_iopn12b/`, **main md5
  cb1e001398a7cdb554b940f348ee3de7**, npdm f5ea5ffbe7ab9945d71c766be288024d) = **gow2-switch f1e56ce** (this agent's fn 00
  work merged on top of gow2-nat11's c837c68 kCullClip; contains 2041679). Every agent restores **update_iopn12b** after a
  test. Before: update_iopn12 (main 47587aab41f3fd129d5523bcbe1c31e5, gow2-switch 2041679; installed ~14:10 by
  gow2-nat11's restore, read back 14:46), before that update_iopn10b.
- update_iopn12b console check (`port/iopn12/con_12b/`, paired with update_iopn12 phase 1 just before it,
  `port/iopn12/con_12_base/`): movie 3758 pictures served and ended, Save Complete (17 -> 19 -> 20 -> 11), Load into
  gameplay, `interpreted=0` / `missing_audible=0` everywhere, no `989 ERROR` / OUT OF DATA; fight **39.4 fps** (35.8-43.6)
  vs update_iopn12 **35.8** (29.4-42.2); batches in the fight 95.7 % whole (update_iopn12 run: 94 %); fight / load
  screenshots normal (Kratos' cloth, clipped geometry).
- Console check (handheld, max clocks, test card copy, `port/iopn12/console_snd12.sh`, logs `port/iopn12/con_12/`,
  baseline `port/iopn12/con_10b_a/`): movie 3758 pictures served and ended, Save Complete (17 -> 19 -> 20 -> 11), Load
  into gameplay (3 -> 5 -> 6 -> 9 -> 11), `interpreted=0` / `missing_audible=0` in every window, no `989 ERROR` and no
  "STREAMER ERROR OUT OF DATA" in the three runs; fight **39.0 fps** avg (32.6-43.6) vs update_iopn10b **35.0**
  (27.8-39.4) in the same session (paired, iopn10b first); screenshots of the fight / load (clipped geometry near the
  camera) normal. update_iopn11 (22cd1da) was not run: update_iopn12 replaces it.
- Native now (ext gow2-iop ed55aaf + 620bcb8, merged into **gow2-switch f1e56ce**): **SMPD fn 00** (a sound started by
  name; every call in sndgp comes from SMPD fn 0a's #114 -> grain 7): its sound path 0x7424 (123 of 129 calls) with
  989snd #115 / #25 / #29 / #49 / #38 / #28, computed in the Engine: inside fn 0a's prediction (fn 0a's collected-handle
  tail transcribed; cmd 0x68 declines 146 -> 31 per 195 s) and in place at 0x2b58. The stream path 0x6a18 (6 of 129)
  still declines to the IRX code. Fix found on the way: #49's voice table loop 0x11aec is 7 instructions per
  iteration (the Engine counted 6: 16 cycles short in every #49, incl. the reader's callback piece A).
  `GOW_NATIVE_GRAIN7_FN00=0` = grain 7 declines at fn 00 as before.
- PC (sndgp 195 s, runs `port/iopnat/b10_*` = bin53): shadows **0 mismatches** (fn 00 111 calls, cycles exact; cmd 0x68
  53085 / 0 / 13 interrupted / 31 declined; tick 47537 / 0; CD / reader / transfer threads, fn 06 / 07 / 02 0; the 989snd
  shadow's 20 known tick replay lines as before); native `interpreted=0` and `missing_audible=0` in all 38 windows, no
  `989 ERROR`, batches 93.5 % whole; trace compare shadow vs native (first 150 000 lines without the getters) **99.64 % /
  4.20 %** (noise 98.58 % / 7.27 %).
- Scripts (not in git): port/iopn12/ (build_sw12.sh, console_snd12.sh, install12.sh, check_default.sh); PC binaries
  port/iopnat/bin46 .. bin53.
- Installed update_iopn12b ~15:35, main / npdm read back (cb1e0013... / f5ea5ffb...); switch/gow2 holds only logs,
  users/, lang/.
- **Next** (iop-native.md "SMPD fn 00" "Next" and "Remaining" 0 a-d): fn 00's stream path 0x6a18 (6 calls per 195 s;
  survey in iop-native.md: 0x5e9c, 0x67e4 with 0x65f8 / 0x6684 / 0x5584 / 0x632c (CD TOC 0x504 / 0x46c, 913 entries),
  the SMPD lock "0x8998", 0x20a0, 0x4cdc kind 1; decline when 0x5584 must evict), then fn 20 (0x2d6c), 0x68 fn 0f / 0d,
  task 2 (fn 21 / 22 with 989snd #76 / #77, fn 03, fn 1e, cmds 0x0e / 0x0f, fn 10 = #67 / #68), task 3 (boot commands,
  bank loader, RPC servers until 989NOMID / SMPD need not load). Task 4 for this line of work is now only the IOP kernel
  HLE / run loop / clock: gow2-hw1 owns the save store (play.mcd) and the movie / scratchpad DMA / GS FINISH direct calls.
- Debug technique that found the #49 miscount (not in the code any more): in the fn 00 shadow, log every dispatcher
  step's pc with the cycles since the entry (import stubs and returns are step points in compiled code) and compare with
  Engine-side marks; the gap localises a miscounted block.

## Native save store + direct hardware calls, new default update_hw3 (agent gow2-hw1, 2026-11-12) - handoff
Details: [saves.md](saves.md), [iop-native.md](iop-native.md) "Direct hardware calls".
- **THE console default now: update_hw3** (`port/switch/out/update_hw3/`, **main md5
  710afe5923064333c7e8251edd909e4d**, npdm f5ea5ffbe7ab9945d71c766be288024d) = **gow2-switch 3294847** (contains
  update_iopn14's 127a596 and ea9f73b; also gow2-nat15's 7ca22d0, first console-run here). Every agent restores
  **update_hw3** after a test. Before: update_iopn14 (main a3a8c8bbf602929d31e46552466b8799, gow2-switch 127a596).
- Native now (ext branch gow2-hw, worktree `ext/PS2Recomp-gstex`, merged into gow2-switch d3c4488 / a54fb81 / 3294847):
  - **Saves**: the game's libmc2 calls answered by C++ on a host save store `<card>.saves/` (plain files +
    `entries.txt`), per account on the Switch (`users/<uid>/play.saves/`); an existing card image is migrated once at
    start (read back + compared; the image is never changed). Session backup `<store>.bak` (file by file: fs::copy
    and directory iterators fail on the Switch). `GOW_NATIVE_MC2=0` = libmc2 + MC2_D on the image, `GOW_MC2_TRACE=1`.
  - **Direct hardware calls**: movie DMA helpers 0x2AAE50 / 0x2AAEC8 / 0x2AAE08, movie display 0x2AA880 / 0x2A8C78,
    scratchpad copy 0x1901E8, GS FINISH handler 0x18A278 + install 0x18A328 -> PS2Memory dmaDirect* /
    scratchpadDirect / gsDisplayStore / gsFinish* (`GOW_DIRECT_HW=0` = register path, `GOW_SPR_DIAG=1`).
- PC: save store = oracle (same calls / results, files byte-equal, migrated card loads); movie identical on both paths
  (26 870 scratchpad copies byte-equal), register-path IO 732k -> 200k / 180 s.
- **Console (handheld, max clocks, FTP; logs port/hw/con1..con4, not in git)**: users' folders hold no GoW II saves
  (only user.txt; backed up read only to port/hw/user_saves_backup/2026-11-12). update_hw3: intro movie 3758 pictures
  served + ended, picture correct, `missing_audible=0` in all 37 windows (update_hw1: all 26 870 scratchpad copies
  byte-equal to the PC oracle); migrated test card copy -> save into slot 2 Save Complete, session `.bak` written (all
  14 files); fresh boot -> Load slot 2 (same FNV as written) -> gameplay; a migrated console-written card copy loads
  slot 1 into gameplay (update_hw1). Fight **40.7 fps** avg (35.4-42.6) vs update_iopn14 **38.8** (33.2-58.2) in the
  same session (default first; the default's run uses the bot's clicks, the test's the guest pad script).
- Test tooling: `GOW_DEBUG_SAVE=<s1>,<s2>,...`, pad items `r<k>+<s>:button` (seconds after the k-th save request;
  console saves are driven this way, the bot's timed clicks missed the menu). Scripts (not in git): port/hw/ (run.sh with
  `GOW_AUDIO_OUT=0` + refuses a runner without it, pcbuild.sh, build_sw.sh + prune_elf, console_hw.sh (phase 1b = pad
  script save), ftp_tree.py (one LIST per connection: sys-ftpd), diskcheck.sh).
- Open: one VIF1 CHCR read + store at boot (0x14D130 / 0x14D140) still on the register path; the PC runner in
  ext/PS2Recomp-gstex lacks GOW_AUDIO_OUT (92639e9) until gow2-switch has it.

## Native packet path 10: the polygon clipper on the typed decoders (agent gow2-nat12, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 10". The console default stays as recorded above (update_iopn12b unless a
later section says otherwise).
- Done (ext gow2-switch fbd6d1a, `ps2_vu1_pkt.inl` / `ps2_vu1_pkt_vtx.inl`): **no typed run declines any more**: the clipper runs
  (kind 3's 8 in vif_g1, kind 31's 4 in vif_g2) go through `runUnlit<K>`: clipTail with the copy (copy0940), the copy pass
  (path A or kind 3's 0x1120 -> 0x15d0), the strip clip test with `nclip::polyClip` / restore1540 at its 0x1808 exits,
  `nclip::secondPass` and the second pass as the same decoder on the carried registers (`Cont`). fb1e98cc (loopKind 26,
  reached by kind 31's second pass) typed as `tv::tagX<tv::LFb1e>` (KCHECK / KTIME id `fb1e`, TV bit 65536, kself case).
  The families now run only the movie and particle programs.
- Exact: fullcheck.sh x86 + aarch64 (0 differing, kcheck-bad 0, KCHECK's generic list empty, forced declines all restored
  incl. the clipper runs, reccheck 0, kself 100000 cases 0 differing incl. fb1e; planted fb1e error: kself 3989 of 3997
  fb1e cases differ, KCHECK fb1e bad 4).
- On the console: fbd6d1a is in gow2-switch ea9f73b = **update_iopn13** (the default since gow2-iopn13's check, cc34d62).
  update_nat12a (`port/switch/out/update_nat12a/`, main 24764e7869a7cba608239081506e10f7) was built from the same ea9f73b; its
  own pair run was stopped in its first session (the WSL disk compaction pause), update_iopn13 installed and read back
  (4c6f04bb...).
- Also done (ext gow2-switch 8ffbf7a, fast-forwarded from branch gow2-nat12; not in a console-checked build yet): the **movie program**
  (kind 254) on the typed path: the kick of qword 128, no register file (vif_g1's 82 movie runs; planted kick 129 -> 82
  packets differ). fullcheck x86 + aarch64 0 differing. The families run only the particle program now.
- Console check of the typed movie path: on the coordinator's order gow2-hw1 checks its build of gow2-switch d3c4488
  (contains 8ffbf7a; movie with sound watched closely); my update_nat12b build was stopped. No default installed by this
  agent (the default stays update_iopn13 unless a later section says otherwise).
- **Next** (handoff; order of the brief):
  1. The rest of the clip path typed: clipTail (`nmisc::clipTail`, 0x0908-0x0c10: 928.z / 929.xyzw, the batch tag and
     its matrix rows, vf3 = row0 * row0 with its MAC flags, the two callbacks 0x0be0 / 0x0c00 through moduleCall; KCHECK as
     clipTagsChecked), strip1728 (`Op::strip1728`), the clipper (`nclip::copy0940` / `polyClip` / `restore1540` /
     `secondPass`, Op form on the decoder's register file) and the copy pass's noDivLoop (kernel, `p15d0` in runUnlit).
  2. The particle program (kind 255, the only family left: vif_f1 42 / vif_g1 17 / vif_g2 60 runs): `npart::Run`
     (`ps2_vu1_nat_part.inl` 138-1345, a pc state machine of ~32 blocks on a private register copy; its runs carry
     registers across runs: entry 0x00, then 0x18 runs on what the run before left, `Session::partRegs`). A typed form
     needs that carried state as a named struct next to MainState; check with pktcheck (vif_f1 / g2) and reccheck.
  3. Step 3b: each decoder's set-up into Setup structs from named values (start with runUnlit<K>'s prologue / sphere test /
     batch switch for the kinds whose loops are all typed), no register-file reads on the shipped path.
  4. Step 4: typed per-slot carried state replacing the 16 KB data block (block + register file only as the oracle behind
     an env switch).
  Tools: `tools/vu1/pkt/fullcheck.sh` (x86, then `ARCH=arm HN=pka` after `ARCH=arm HN=pka sync.sh pktcheck reccheck kself`);
  `/root/g2pk` is the one harness source copy: never run two syncs at once. Scripts: `port/nat12/` (build_sw.sh,
  console_nat12.sh, pair.sh, run_all.sh: lock wait + pair + full run; note TaskStop of the Git-bash job does not kill
  its children: stop a running session by TERM to console_clip.sh's PID, its trap restores the default).

## IOP: SMPD fn 00's stream path, fn 20, fn 0f native, new default update_iopn13 (agent gow2-iopn13, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "SMPD fn 00's stream path, fn 20, fn 0f", "Remaining" item 0 a.
- **THE console default now: update_iopn13** (`port/switch/out/update_iopn13/`, **main md5
  4c6f04bb027be0fc5879d8df08953097**, npdm f5ea5ffbe7ab9945d71c766be288024d) = **gow2-switch ea9f73b** (this agent's
  cba2a7f merged on top of gow2-nat12's fbd6d1a; contains f1e56ce). Every agent restores **update_iopn13** after a test.
  Before: update_iopn12b (main cb1e001398a7cdb554b940f348ee3de7, gow2-switch f1e56ce).
- Native in update_iopn13 (ext gow2-iop cba2a7f): fn 00's stream path 0x6a18 (the CD TOC lookup, stream slots, the
  SMPD lock, SignalSema for the reader), fn 20 (0x2d6c, a named marker) and cmd 0x68's fn 0f (0x70d8, a stream / movie
  opened by name), all inside 989snd's Engine; the status block's SIF DMA (0x2a10(1)) as a new `IopNativeWrites::dma`
  entry. `GOW_NATIVE_FN00_STREAM=0` / `GOW_NATIVE_SMPD_FN0F=0` switch them off. No new override stubs (fn 20 is reached
  through the dispatcher): the iopn files are unchanged.
- Console check (handheld, max clocks, test card copy, `port/iopn13/console_snd13.sh`; logs `port/iopn13/con_13/`,
  paired with update_iopn12b phase 1 just before it, `port/iopn13/con_12b_base/`): movie 3758 pictures served and
  ended, Save Complete (17 -> 19 -> 20 -> 11), Load into gameplay (3 -> 5 -> 6 -> 9 -> 11), `interpreted=0` /
  `missing_audible=0` in every window; fight **37.4 fps** (30.4-57.6) vs update_iopn12b **38.4** (29.6-58.4), IOP time
  in the fight 639 vs 764 ms per 5 s. `989 ERROR 55 84000003` / `84010003` once in the fight (t = 145 s; the same pair
  as in update_iopn10b's console runs, `port/iopn10/con_iopn10b/run1`: a known intermittent stream underrun, watch
  item), no OUT OF DATA. The base run's restore hit FTP errors (that phase installed the default itself, nothing to
  undo); the candidate's restore read back cb1e0013... and left switch/gow2 with logs, users/, lang/ only.
- PC (sndgp 195 s, `port/iopnat/c1_*` .. `c3_*`, `port/iopn13/runs/c4_*`): shadows 0 mismatches (fn 00 / fn 20 cycles
  exact, no declines left; cmd 0x68 declines 31 -> 8), native `interpreted=0`, `missing_audible=0`, no `989 ERROR`;
  trace compare c1 99.59 % / 3.64 %, c2 99.38 % / 5.50 %, c3 98.32 % / 8.95 %, c4 98.39 % / 6.87 % (noise 98.58 % /
  7.27 %; in c3 / c4 the IRX oracle run made ~40 more stream uploads than any other run, the native runs' counts equal
  b10's: the oracle's run-to-run spread).
- Installed: update_iopn13 is on the console (put there by gow2-nat12's restore, which reads this file), main read back
  16:51 by `port/iopn13/check_default.sh` (4c6f04bb...).
- After update_iopn13 (ext gow2-iop d66c109, PC only; merged into **gow2-switch 0d1f8e6**, not console-checked): fn 0c's stop of the stream
  class's last user (0x121c -> 0x1f84 / 0x1764 / 0x16ec: `smpdStreamEnd`) and of fn 20's marker class (0x26ec) inside
  the Engine: 989snd's Engine now declines only on a lock held by another thread (L140); c4: shadows 0 mismatches,
  `interpreted=0`, `missing_audible=0`.
- Drive C: ran full at ~16:00 (WSL's root fs went read-only, every WSL build failed). This agent deleted the iopn
  line's old PC binaries port/iopnat/bin4 .. bin55 (bin53 kept) and the old pair runs' audio.pcm / libsd.trace (run.log /
  noget.trace kept); `wsl --shutdown` cleared the read-only state. Disk rules since (coordinator): C: free >= 10 GB
  before every build / run, `tools/switch/prune_elf.sh` after every Switch build (in build_sw13.sh), own binaries /
  traces / PCM deleted when done (sndgp13.sh writes no PCM).
- Next: the next Switch build carries d66c109 (gow2-switch 0d1f8e6); 0x68 fn 0d (0x48e4: needs the allocator 0x430c and 989snd
  #9's bank load), task 2 (allocators, SPU RAM: fn 21 / 22 = 0x430c / 0x4330 -> 0x3fb4 / 0x4190 with 989snd #77 / #76,
  fn 03, fn 1e with #75 / #79 and 0x3c5c, cmds 0x0e / 0x0f, fn 10 = #67 / #68), task 3, task 4.
- Scripts (not in git): port/iopn13/ (pair13.sh + sndgp13.sh + check.sh = PC pair and its checks, build_sw13.sh,
  console_snd13.sh, install13.sh, check_default.sh); PC binaries deleted (rebuild from ext gow2-iop).

## Native packet path 11: the rest of the clip path typed (agent gow2-nat13, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 11". The console default stays as recorded above (update_iopn13 unless a
later section says otherwise); this agent built and installed nothing on the console.
- Done (ext gow2-switch e82708b + b24cd45, new file `ps2_vu1_pkt_clip.inl`, `vu1pkt::tv::tclip`): task 1 of the gow2-nat12
  order, **no register-file Op form left on the typed decoders' clip path**: clipTail with copy0940 and the callback
  trampolines (`tclip::tramp`), the polygon clipper (polyClip with its winding test, planes, intersections and the
  four output loops; restore1540; secondPass), the strip clip test (`tclip::strip`, was `Op::strip1728`) and kind 3's
  copy-pass loop (`tclip::noDiv`, was `nrun::noDivLoop`). Each reads its registers once into named locals and writes
  the ones the code after reads once at the end (the decoders themselves are still on their register file: step 3b).
  The Op forms stay as the oracle only (KCHECK, kself; `GOW_VU1PKT_TV` bits 17-21 switch the typed forms off).
- Exact: fullcheck.sh x86 + aarch64: 0 packets / carried qwords differing, kcheck-bad 0 (new ids ctail 732 / 1924 / 634,
  strip 832 / 1220 / 56, poly - / 12 / 52, pass2 - / 8 / 4, nodiv - / 16 / -), forced declines all restored, reccheck 0
  differ, kself 100000 cases 0 differing (new cases ctail / poly / pass2 / strip / nodiv on random register files,
  memory incl. denormal / Inf / NaN / huge values, and random callback code). Planted errors: KCHECK ctail 732 / 1924 /
  634 bad, poly 16 / 68, pass2 8 / 4, strip 832 / 1220 / 56, nodiv 16; kself 3513 of 20000 cases differ. kself's first
  run found the trampoline decoder declining on a vi12 / vi14 operand where the Op form takes it (fixed: any register
  but vi14 as the target, as the Op form).
- Not console-checked: this agent made no Switch build (the same operations in the same order as the Op forms, so no
  speed change is expected; not measured). The next candidate build carries it.
- **Next** (order of the brief, unchanged):
  1. The particle program (kind 255: vif_f1 42 / vif_g1 17 / vif_g2 60 runs) typed: `npart::Run`
     (`ps2_vu1_nat_part.inl` 138-1345: a pc state machine of ~32 blocks on `rf[32]` / `rvi[16]` locals, its registers
     carried across runs in `Session::partRegs`: entry 0x00, then 0x18 runs on what the run before left). A typed form
     needs that carried state as a named struct (what each register holds between runs) and the blocks on named values;
     checks: pktcheck (vif_f1 / g2), reccheck, a KCHECK id with the Run on copies.
  2. Step 3b: each decoder's set-up from named values (Setup structs; start with runUnlit<K>'s prologue / sphere test /
     batch switch and the 0x1120 / 0x15d0 set-up), no register-file reads on the shipped path; then the tclip pieces
     take their inputs from those structs instead of VU1State.
  3. Step 4: typed per-slot carried state replacing the 16 KB data block (block + register file only as the oracle).
  4. Candidate default: full handheld console check of a gow2-switch HEAD build (title, movie with sound, gameplay incl.
     particles / wind / clipped geometry, fight fps paired vs the default, save / load on a card copy); coordinate so the
     same commit is not checked twice (gow2-hw1 was checking d3c4488).
  Tools: `port/nat13/quick.sh` (sync + pktcheck KCHECK only), `port/nat13/full.sh [x86|arm|both]` (sync + fullcheck.sh
  per arch; never two syncs at once: `/root/g2pk` is the one harness copy). Edit these CRLF files from a Python script
  file (inline Python in the Bash tool mangles backslashes; `sed -i` in Git bash dropped every CR once).

## IOP: SMPD fn 0d, the SPU RAM allocators, fn 21 / 22, fn 10, fn 02's queue native, new default update_iopn14 (agent gow2-iopn14, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "SMPD fn 0d, the SPU RAM allocators, fn 21 / 22, 0x71dc", "Remaining" item 0 a.
- **THE console default now: update_iopn14** (`port/switch/out/update_iopn14/`, **main md5
  a3a8c8bbf602929d31e46552466b8799**, npdm f5ea5ffbe7ab9945d71c766be288024d) = **gow2-switch 127a596** (this agent's
  d1fd902 / c9da31a / 2762a61 merged on top of gow2-nat13's b24cd45; contains ea9f73b). Every agent restores
  **update_iopn14** after a test. Before: update_iopn13 (main 4c6f04bb027be0fc5879d8df08953097, gow2-switch ea9f73b).
- Console check of update_iopn14 (handheld, max clocks, test card copy, `port/iopn14/console_snd14.sh`, logs
  `port/iopn14/con_14/`, paired with update_iopn13 phase 1 just before it, `port/iopn14/con_13_base/`): movie 3758
  pictures served and ended, Save Complete (17 -> 19 -> 20 -> 11), Load into gameplay (3 -> 5 -> 6 -> 9 -> 11),
  `interpreted=0` / `missing_audible=0` in every window; fight **39.2 fps** (32.6-57.6) vs update_iopn13 **38.5**
  (29.6-57.6); fight / load screenshots normal. `989 ERROR 55` once per fight in both (base 8402000d, candidate
  84020003: the watch item, no OUT OF DATA on the console). Restore read back 4c6f04bb..., switch/gow2 = logs,
  users/, lang/. d66c109 (fn 0c's stop paths) is in this build too: console-checked with it.
- Installed update_iopn14 ~19:52 (`port/iopn14/install14.sh`), main / npdm read back (a3a8c8bb... / f5ea5ffb...);
  switch/gow2 holds only logs, users/, lang/.
- Native now (ext gow2-iop d1fd902, PC only, not merged yet): 0x68 fn 0d's loader-thread path (a bank loaded by name),
  SMPD's SPU pool allocator / free and 989snd's SPU block table (#76 / #77), cmd 0x4c's fn 21 / 22 (the movie's SPU
  buffer) and 0x71dc (a stream ended by its slot), all inside 989snd's Engine; then (c9da31a) fn 10 (groups paused /
  resumed: 989snd #67 / #68 with the sound / stream / voice pause and resume). `GOW_NATIVE_SMPD_FN0D=0` /
  `GOW_NATIVE_SMPD_ALLOC=0` / `GOW_NATIVE_SMPD_FN10=0` decline. gow2-iop was fast-forwarded to gow2-switch d3c4488
  first. Then (2762a61) fn 02 with queued calls (0x5200 / 0x506c / 0x5168). All merged into **gow2-switch 127a596**;
  Switch build **update_iopn14** of it (`port/switch/out/update_iopn14/`, main md5 a3a8c8bbf602929d31e46552466b8799,
  npdm f5ea5ffb...).
- PC (sndgp 195 s, `port/iopn14/runs/d1_*` .. `d3_*`): shadows 0 mismatches, cmd 0x68 declines 7 -> 1, native
  `interpreted=0`, `missing_audible=0`; trace compare d1 99.33 % / 6.65 %, d2 99.48 % / 5.19 %, d3 99.38 % / 5.53 %, d4
  99.18 % / 6.48 % (noise 98.58 % / 7.27 %). 0x4c now declines only fn 06 (in place, ~470), fn 1e 3, fn 03 3; 0x68 only
  0x3050 (boot) 1 and 0x33ec 1-3.
- Console base run (update_iopn13, phase 1, `port/iopn14/con_13_base/`): fight **38.5 fps** (29.6-57.6), save states
  as always, `interpreted=0` / `missing_audible=0`, one `989 ERROR 55 8402000d` (watch item). Its restore fell back to
  MTP (the FTP check failed right after the game closed) and did nothing; main was the default anyway, the test files
  were removed afterwards by `port/iopn14/cleanup14.sh` (main read back 4c6f04bb..., switch/gow2 = logs, users/,
  lang/). The iopn14 console scripts now force `TRANSFER=ftp`. d1's native run had the console's watch item once at t = 145 s (989 ERROR 55
  84000003 / 84010003, STREAMER ERROR OUT OF DATA RH1001C.VPK, 989 ERROR 125 3e7): first time on the PC; d2: none.
- Scripts (not in git): port/iopn14/ (pair14.sh + sndgp14.sh + check.sh = PC pair and its checks, build_sw14.sh,
  console_snd14.sh, install14.sh, check_default.sh, cleanup14.sh; smpd.lst / 989.lst = full listings from
  tools/iop/irxlist.py, irxexp.py = an IRX's export table). PC binaries deleted (rebuild from ext gow2-iop 2762a61).
- **Next** (iop-native.md "Remaining" 0 a, "Next here"): fn 06 inside the Engine (0x4c's ~470 declines per 195 s: the
  4c wrapper runs as IRX code each time), 0x68's 0x33ec (an object method through the vtable / #25 + 0x333c, 1-3) and
  0x3050 (boot, printf), fn 1e (AllocSysMemory 0x3c5c, #79, #75: an import with side effects, so in place, not in the
  prediction), fn 03 (sceSifGetOtherData), cmds 0x0e / 0x0f (0xfd7c; LIBSD 23 takes an attribute block: IopNativeWrites
  needs it), then task 3 (SMPD's loader thread 0x4718 with #129, 0x4860 / #9 the bank loader, the boot commands, the
  RPC servers) before task 4 (kernel HLE / run loop / clock) can start. The watch item (989 ERROR 55, a stream running
  out of data) appeared once per console fight in both builds and once on the PC (d1, t = 145 s: RH1001C.VPK).

## IOP: SMPD fn 06 / fn 1e / fn 03 inside the Engine, waits in place, lock waits, GOW_AUDIO_OUT (agent gow2-iopn15, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "SMPD fn 06 / fn 1e / fn 03 inside 989snd's Engine", [play.md](play.md)
(`GOW_AUDIO_OUT=0`). The console default is the `CURRENT_DEFAULT:` line at the top of this file.
- **GOW_AUDIO_OUT=0** (ext gow2-iop 92639e9, merged into gow2-switch ae80e0e): PC test runs silent at the host output
  only (zeros after the SPU2 drain; mixer, pacing, traces, PCM unchanged). Every PC run of this agent from e2 on uses it.
- Native now (ext gow2-iop 0c8e18a, 77766e1; merged into gow2-switch cbed4c4): fn 06 without a wait inside the Engine
  (~460 per 195 s); fn 06 with a wait run in place from cmd 0x4c (no IRX wrapper); fn 1e (pools: arena, 989snd #75 /
  #79) and fn 03 (sceSifGetOtherData as `IopNativeWrites::fromEe`) inside the Engine; lock waits outside a thread
  (`waitLocksFree`). Switches `GOW_NATIVE_SMPD_FN06` / `_FN1E` / `_FN03` / `_INPLACE`, `GOW_NATIVE_LOCKWAIT` (=0 off).
- PC (sndgp 195 s, `port/iopn15/runs/e1_*` .. `e5_*`): shadows 0 mismatches (989snd 4c / 68 / all, smpd), fn 1e 3 /
  fn 03 3 / fn 06 463 served; native `interpreted=0`, `missing_audible=0`; batches whole 9993 / 10000 (e1), 7996 / 8000
  (e4); trace compare e1 99.17 % / 6.85 %, e2 98.38 % / 9.14 % (e2 = e1's code in effect: 0 lock waits; run-to-run
  spread, the baseline itself is 98.58 % / 7.27 %). `989 ERROR 55` (watch item): e1 / e3 shadow, e3 native (three
  streams at once), none in e2 / e4 / e5.
- Remaining in 0x4c / 0x68 (native e5): 0x68 fn 0b 0x33ec declines 2 per run (lock waits 0: a stream-class method
  path, `dMethod m117c` in the smpd shadow; not traced yet), 0x68 0x3050 (SMPD's boot: semaphores, threads, 989snd
  #97; once), batches stopping at commands the batch does not serve at all (2 + 2 per 8000).
- **New console default: update_iopn15b** (`port/switch/out/update_iopn15b/`, main md5 9b66bf8c11331e5b9191a5ebe2a7e814,
  npdm f5ea5ffbe7ab9945d71c766be288024d) = **gow2-switch 7e13e68** (contains update_hw3's 3294847; also gow2-nat15 / 16
  commits up to d923692). Before: update_hw3 (main 710afe59..., 3294847). Console check (handheld, max clocks, test card
  copy, paired in one session, `port/iopn15/con_15b/` vs `con_hw3_base2/`): movie 3758 pictures served and ended, Save
  17 -> 19 -> 20 -> 11, Load 3 -> 5 -> 6 -> 9 -> 11, `interpreted=0` / `missing_audible=0` in every window, fight
  **38.8 fps** (31.8-57.8) vs update_hw3 **37.7** (29.0-58.0), screenshots normal, no `989 ERROR 55` in either; batches
  whole 11996 / 12000 (movie run). First candidate update_iopn15 (cbed4c4: 37.7 vs 36.1) was not installed: it ran an
  Engine-served fn 06 a second time in place (fixed in ext 3ef7261; `tools/iop/effcheck.py` now catches that class).
  PC e6 (the fixed code): shadows 0 mismatches, effect check ok (status DMAs 3349 / 3347), trace compare 98.81 % / 7.91 %.
- Scripts (not in git): port/iopn15/ (pair15.sh / sndgp15.sh with GOW_AUDIO_OUT=0, check.sh, build_sw15.sh,
  console_snd15.sh: restore by `CURRENT_DEFAULT:`, also removes the test card's `.saves` store).
  PC verification of a pair now ends with `tools/iop/effcheck.py` (check.sh): it must print `EFFECT CHECK ok`.
- **Next** (brief order): 0x68 fn 0b 0x33ec's remaining declines (console fight: 18-27 batch stops, PC 2: a stream-class
  method path, `dMethod m117c` in the smpd shadow; find which setter / path declines first), 0x68 0x3050 (SMPD's boot:
  sysclib memset, CreateSema x3, 0x794, 0x4e70, the reader 0x6d24, the CD thread 0xf80, 0x4c1c, 0x79b0, 0x2b24, 989snd
  #97: thread creation through the kernel, once), cmds 0x0e / 0x0f (989snd #21 0xde00 / #22 0xe1a0 -> 0xde60: LIBSD
  11 / 5 / 23 / 31, the effect work area through 0xfd7c / 0xfec4; LIBSD 23's attribute block is on the stack: carry it in
  `IopNativeWrites::Sd`), the batch's unserved commands (run2 stop w13c0 / 4ac8), then task 5 (the loader thread 0x4718
  with #129, #9's bank loader, the boot commands, the RPC servers) and 6 (kernel HLE / run loop / clock).

## Native packet path 12: the particle program typed (agent gow2-nat14, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 12". The console default stays as recorded above (update_iopn13 unless a
later section says otherwise); this agent built and installed nothing on the console.
- Done (ext gow2-switch 5e30b77, new file `ps2_vu1_pkt_part.inl`, `vu1pkt::tv::tpart`): task 1 of the gow2-nat13 order,
  **the particle program (kind 255) typed**: `npart::Run`'s register file (rf[32] / rvi[16] / ACC / I / Q / P / clip,
  carried between runs in a whole VU1State) replaced on the packet path by named values: per run the matrix rows,
  projection, size row, builder constants, seed and element range; per element the age, its EEXP and the key / track
  pointers; everything else locals of the block that uses it. **Carried between runs: only `tpart::Carry`** (the GIF
  double buffer vi13 / vi11 / vi7), in `PartState::carry` (Session / Game); `PartState::regs` is the oracle's only.
  The register-file form stays as the oracle (KCHECK id `part`, `GOW_VU1PKT_TV` bit 22 = 4194304 switches the typed
  form off).
- Exact: fullcheck.sh x86 + aarch64: 0 packets / carried qwords differing, kcheck-bad 0 (part 42 / 17 / 60), forced
  declines all restored, reccheck 0 differ (kind 255: 396 records whose real register files the typed form sees only
  as vi13 / vi11 / vi7), kself 100000 cases 0 differing (new case `part`: 4711 compared, random register files /
  memory incl. denormal / Inf / NaN, the program's header / key lists / tracks / set-ups / snippets). Planted errors:
  KCHECK part bad 42 / 12 / 60 (sprite constant, snippet lane, strip pointer), the Carry plant in every run; kself 885
  of 20000 differ. TV bit 22 clear (the oracle path): pktcheck unchanged.
- Not console-checked (no Switch build; the same operations in the same order, no speed change expected).
- **Next** (order of the brief, unchanged): 2. step 3b (each typed decoder's set-up from named values: runUnlit<K>'s
  prologue / sphere test / batch switch, the 0x1120 / 0x15d0 set-up; then the tclip pieces from those structs);
  3. step 4 (typed per-slot carried state replacing the 16 KB block); 4. candidate default console check (ask the
  coordinator first: gow2-hw1 was checking d3c4488). Tools as gow2-nat13's (`port/nat13/quick.sh`, `full.sh`); kself
  ~5 min x86 for 100000 (the part case keeps key targets off the key lists: a store there can make the next element's
  list endless in both forms).

## Native packet path 13: the decoders' set-up typed (agent gow2-nat15, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 13". The console default stays as recorded above (the coordinator named
update_hw3, gow2-switch 3294847, while this agent worked; it contains 7ca22d0); this agent built and installed nothing on
the console.
- Done (ext gow2-switch 7ca22d0, e5ec676, d923692; new file `ps2_vu1_pkt_setup.inl`, `vu1pkt::tv::tset`): step 3b
  part 1, **the decoders' own set-up on named values**: the prologue + sphere test (`tset::pro`), path A 0x03a0-0x0838
  (`tset::pathA` on `SetA`: flags, colour scale / addend, lights, second matrix, ST rows, texGen, 0x0740, scale rows and
  the scaled matrices, 0x11d0) and 0x1120 (`tset::p1120`). Each piece computes from named inputs and writes the
  registers the code after still reads once at its end (put*). The Op forms stay as the oracle (KCHECK ids pro / seta /
  s1120, `GOW_VU1PKT_TV` bits 23 / 24 / 25). secondMatrix / lightRows3 / scaleRows4 got value forms
  (`nlit::Op::*V`) shared by both.
- Exact: fullcheck.sh x86 + aarch64 on each commit: 0 packets / carried qwords differing, kcheck-bad 0 (pro 5957 / 5908 /
  5943, seta 5063 / 3572 / 4235, s1120 318 / 56 / 800), forced declines all restored, reccheck 0 differ, kself 100000 cases
  0 differing (new cases pro / seta / s1120 on random inputs incl. denormal / Inf / NaN). Planted errors: KCHECK pro bad
  5461 / 5480 / 5261, seta 3048 / 3500 / 2173, s1120 318 / 48 / 800; kself 863 / 605 / 464 of 20000 differ.
- Not console-checked (no Switch build; the same operations in the same order, no speed change expected).
- **Next**: 1. the rest of step 3b: the later tags' set-up (0x0e30 / 0x1030 in the lit / generic tag walk), then hand the
  named values (Pro / SetA / Set1120) to the loops (`vtxSetup` from SetA instead of `r`), the clip path's typed pieces
  (they read the registers putPro / putA wrote) and the second pass (Cont) instead of the register file; 2. step 4 (typed
  per-slot carried state for the 16 KB block); 3. candidate default console check of a gow2-switch HEAD build (ask the
  coordinator first; paired fight vs the current default). Tools: `port/nat13/quick.sh [kself]`, `port/nat13/full.sh
  both` (~45 min; never two syncs at once; a `pgrep -f '<text>'` wait loop matches its own command line).

## Native packet path 14: the later tags' set-up typed (agent gow2-nat16, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 14". The console default is the `CURRENT_DEFAULT:` line at the top; this
agent built and installed nothing on the console.
- Done (ext gow2-switch 5bdfa4f, `ps2_vu1_pkt_setup.inl`, `vu1pkt::tv::tset::tagT`): step 3b part 2, **the later
  tags' set-up on named values** (0x1278 -> 0x0e30 -> 0x0f20 -> 0x0fd8 -> 0x1030 / 0x11d0 per later tag of a multi-tag
  batch, and the decoders' rows + scaleRows4 without the full set-up) on `SetA` from a `TagIn` (tag, slot, merged
  NLOOP, the first tag's 79-85). The Op form `tset::tagOp` stays as the oracle (KCHECK id `stag`, `GOW_VU1PKT_TV` bit
  26 = 67108864); per tag getA / tagT / putA (the hand-off).
- Exact: fullcheck.sh x86 + aarch64: 0 packets / carried qwords differing, kcheck-bad 0 (stag 7707 / 6100 / 8546),
  forced declines all restored, reccheck 0 differ (181 lines), kself 100000 cases 0 differing (new case `stag`: 4939
  compared). Planted errors (scale-row operands swapped without the full set-up, 0x11d0's 83 -> 84, the second matrix's
  last memory row + 1): KCHECK stag bad 7095 / 6044 / 8048, kself 715 of 20000 differ. TV bit 26 clear (the Op form):
  pktcheck unchanged.
- Not console-checked (no Switch build; the same operations in the same order, no speed change expected).
- **Next** (the brief's order): 1. rest of step 3b = the hand-off writes (putPro / putA / put1120 / the per-tag putA)
  can only go when every reader between two set-ups takes named values: the typed loops' `K::setup` / `K::entry` /
  `K::exit` (Lit / Skin / Skin28 in ps2_vu1_pkt_vtx.inl), their exact fallbacks (`nlit::*LoopT` on the register file),
  the generic loops (`nmisc::loop` on an Op) and the family kernels behind `tv::checked`, `vtxSetup(r)`, the clip path's
  typed pieces, the second pass (Cont); list in vu1.md "Native packet path 14". Suggested order: a run-level SetA kept as
  the source of truth through runUnlit, then the typed loops' Setup / Mid from it (their fallbacks rebuilt from the same
  values), then the generic loops one loopKind at a time. 2. step 4 (typed per-slot carried state for the 16 KB block).
  3. candidate default console check of a gow2-switch HEAD build (ask the coordinator first; paired fight vs the
  CURRENT_DEFAULT line). Tools: `port/nat13/quick.sh [kself]`, `port/nat13/full.sh both` (~45 min; never edit the
  worktree while it runs: the aarch64 half syncs again after the x86 half).

## Hardware-model audit + the last register paths direct (agent gow2-hw4, 2026-11-12) - handoff
Details: [native-audit.md](native-audit.md). The console default stays as the `CURRENT_DEFAULT:` line says.
- Audit (PC, `GOW_IO_HIST`, runs A / M / B / C): in my scope (VIF / GIF / DMA registers, SIF, GS registers / memory,
  EE timers / INTC, CDVD, pad / SIO2, SPU2 registers) the shipped path now reaches **no generic register access and no
  DMA register store / load** (`dmaW32` / `dmaR32` 0). Left: the display service (named `GSDisplayState`, entered by the
  recompiler's constant-address GS stores) and the EE timer service (T0 / T1 count reads computed from the guest clock,
  modes 0x82 / 0x83 count only): native services, not register models. INTC / SIF / VIF / GIF / IPU / SIO registers:
  0 accesses. Out of scope, listed only: VIF1 command walker + VU1 programs (gow2-nat*), IOP IRX code / kernel HLE /
  SPU2 SoundEngine (gow2-iopn*).
- Native now (ext gow2-hw 931eaab, merged gow2-switch 9ea2bb0; master overrides 549492f, 1cb76fd; generators
  `port/hw4/patch_hw4a.py` / `b` / `c`, regenerate them if the recompiler changes):
  - VIF1 CHCR TTE set-up at boot (0x14D0D8: the old 0x14D130 / 0x14D140) and the VIF0 boot chain (0x18AE28) ->
    `dmaDirectChannelConfig` / `dmaDirectSetChannelConfig` (named VIF0 / VIF1 / GIF set-up word; the chain sender takes
    TTE from it) + `dmaDirectChain`. `GOW_DIRECT_DMACFG=0` = register path.
  - The engine's scratchpad copies (0x101808 / 0x118FE0 / 0x119960 / 0x12B930 toSPR, 0x167048 / 0x168290 fromSPR
    chain; ~148k register stores + 40k D_STAT clears per 420 s of play) -> one `scratchpadDirectStart` each.
    `GOW_DIRECT_SPR=0` = register path, `GOW_SPR_CHECK=1` = argument check against the latched registers.
  - Movie IPU stop 0x191CA0 / busy test 0x192BA8 -> no access. `GOW_DIRECT_IPU=0` = register path.
- PC checks: `GOW_SPR_CHECK=1` 39 159 copies, 0 mismatches; movie 3758 pictures + ended, 400 picture diagnostics
  identical to the oracle, `missing_audible=0`; 26 870 movie-sound scratchpad copies with equal destinations; gameplay /
  fights 60 fps on both paths; format + save (17 -> 19 -> 20 -> 11) and Load into gameplay on that store.
- Scripts (not in git except the generators and run.sh): `port/hw4/run.sh` (port/hw/run.sh + scenario A, refuses a
  runner without GOW_AUDIO_OUT), logs `port/hw4/`. port/hw/console_hw.sh now takes the default only from the
  `CURRENT_DEFAULT:` line (and checks its main md5) before restoring.
- **New console default update_hw4b** (`port/switch/out/update_hw4b/`, main md5 31d7ceb5bd932028208e749e962bc487,
  npdm f5ea5ffbe7ab9945d71c766be288024d) = **gow2-switch 801a049** (contains update_iopn15b's 7e13e68, my 9ea2bb0,
  gow2-iopn16's 5737cc2 and gow2-nat18's 801a049; master overrides with the acceptance marker). Before: update_iopn15b.
- Console (handheld, max clocks, FTP; logs port/hw4/con1, con2, not in git): users/<uid>/ hold only user.txt (no
  play.mcd, no play.saves: nothing to migrate or lose). **update_iopn15b lacked the master overrides** (no native save
  store, no direct hardware: built from an inputs snapshot with an old gow2_overrides.cpp; acceptance rule added at the
  top). update_hw4a / update_hw4b: `ACCEPT ok` in every run; intro movie 3758 pictures + ended, `missing_audible=0` in
  all 36 windows, all 26 870 movie scratchpad copies byte-equal to the PC oracle (both builds); card copy migrated
  (14 files), save into slot 2 Save Complete (17 -> 19 -> 20 -> 11), session `.bak` 14 files; fresh boot -> Load slot 2
  -> gameplay. Fight **39.5 fps** avg (32.4-45.0, pad script) vs update_iopn15b **37.2** (33.8-42.2, bot clicks) in the
  same session.
- Open: the EE timer and display services are entered through register addresses by the recompiler's constant-address
  calls (native services, low traffic; a typed entry would be cosmetic); IOP / VU1 items belong to gow2-iopn* / gow2-nat*.

## Native packet path 15: the run's named values through the loops (agent gow2-nat17, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 15". The console default is the `CURRENT_DEFAULT:` line at the top; this
agent built and installed nothing on the console.
- Done (ext gow2-switch e9cfb9b): step 3b part 3, **one set of named values for the whole run** where the loops allow
  it: a path-A run whose loop is lit / skin / skin28 or an unlit vertex loop (div / noDiv / colDiv / posAb / unlitAb)
  keeps path A's `SetA` (`ra`) to its end. pathAChecked hands it out without writing the registers; the later tags'
  set-up runs on it (`tagCheckedA`, no getA / putA per tag); the lit / skin / skin28 loops take their inputs from it
  (`tv::tagT<K, SetA>`, `OnA<K>` names which value each input / output is); the unlit loops via `vtxSetupA`; the loop
  driver's integers live in `ra.i`; the strip clip test gets the one putA. The register forms are the oracle and the
  exact fallback on a local register file built from the values (never the run's own). `GOW_VU1PKT_TV` bit 27
  (134217728, "runa") clear: the register-file flow.
- Exact: fullcheck.sh x86 + aarch64: 0 packets / carried qwords differing, kcheck-bad 0 (runa 4561 / 2633 / 3773 named
  runs; lit / skin / skin28 typed = calls), forced declines all restored, reccheck 0 differ (181 lines), kself 100000
  cases 0 differing (new case `runa`: 4604 compared). Planted errors: lit exit vf3 (KCHECK lit bad 1327 / 104 / 1090),
  skin28 entry vf8 (skin28 bad 3089 / 7244), together kself 580 of 20000 differ; vtxSetupA's translation row: pktcheck f1
  2301 packets differ. TV bit 27 clear: pktcheck / KCHECK unchanged.
- Not console-checked (no Switch build: the same operations in the same order, fewer register copies per run; the
  console was assigned to gow2-iopn15).
- **Next**: 1. the rest of step 3b: the 0x1120 path (Set1120 + the prologue's values for its vtxSetup / p15d0), the wind
  loops (windTag on `r`), the generic loops (`nmisc::loop` on an Op) and their family kernels one loopKind at a time, the
  clip path's typed pieces (clipTags / clipTail on `vc`), the strip clip test and the second pass (Cont holds a whole
  VU1State); then putPro / put1120 / the remaining putA can go. 2. step 4 (typed per-slot carried state for the 16 KB
  block). 3. candidate default console check of a gow2-switch HEAD build (ask the coordinator first; paired fight vs
  the CURRENT_DEFAULT line). Tools: `port/nat13/quick.sh [kself]`, `port/nat13/full.sh both` (~50 min),
  `port/nat17/kc.sh [ENV=...]` (KCHECK kernel line per recording); never a `pgrep -f` wait loop on the script's own name.

## IOP: 0x68 fn 0b's stream end, cmds 0x0e / 0x0f, LIBSD 23's attribute block (agent gow2-iopn16, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "0x68 fn 0b's stream end, cmds 0x0e / 0x0f". The console default is the
`CURRENT_DEFAULT:` line at the top of this file.
- Native now (ext gow2-iop 704486e, merged into gow2-switch 5737cc2): 0x68 fn 0b's stream path with the stream's sound
  gone (0x2408 -> 0x1764 through the Engine's `smpdStreamEnd`; the last 0x33ec decline: PC 2 per run, console fight
  18-27), cmd 0x0e (0xde00 / 0xde60: effect mode per core, the work area through 0xfec4 / **0xfd7c**, EEA, LIBSD 23) and
  cmd 0x0f (0xe1a0 / 0xe21c: the depths), both batch-served; LIBSD 23's attribute block carried in
  `IopNativeWrites::Sd` (`attr`, applied below sp, compared as a block); the native sceSdSetEffectAttr reads depth R at
  +0xa. Switches `GOW_NATIVE_SMPD_FN0B_END=0`, `GOW_NATIVE_SND989_FX=0`. The batch stop line also names the Engine's
  decline line.
- PC (sndgp 195 s, `port/iopn16/runs/f1_*`, `f2_*`): **batches 8000 / 8000 whole** (f2; was 7994-7996), shadows 0
  mismatches, `interpreted=0`, `missing_audible=0`, effect check ok (f2), trace compare f1 99.03 % / 7.10 %, f2 98.86 % /
  7.86 %; 0x0e / 0x0f's LIBSD calls equal the IRX run's (the 989snd shadow does not see them: sent at boot). `989 ERROR
  55`: f1 shadow 2x (its effect check then flags fewer reader signals on the shadow side), f2 native 1x.
- Optional item (e3 / e4 aligned only ~4,400 LIBSD calls in sndtrace_cmp): not a native-code effect; check.sh compares
  the first 150 000 non-getter lines, ~125 000 of them rpc / rep lines, and difflib aligned fewer rpc lines in the
  sound-busy stretch there (rpc similarity 0.74 vs 0.81, dma similarity 0.25 vs 0.46), so those LIBSD calls fell into
  unaligned segments. f1 / f2: 33 643 / 32 944.
- Console: not run by this agent. The coordinator's new default **update_hw4b** (gow2-switch 801a049) contains 5737cc2
  and passed gow2-hw4's full console check, so update_iopn16 was not needed (its build was aborted).
- **Build-input bug fixed** (found by gow2-hw4; repo 12a0799): the iopn build scripts used `/root/g2sw/inputs-iopn6`,
  whose `runner/gow2_overrides.cpp` is an old copy (update_iopn15b shipped without gow2-hw1's native save store and
  direct-hardware overrides). Now `tools/switch/build_iop_sw.sh <update>` (in git): inputs `/root/g2sw/inputs-iop` (from
  inputs-hw), refreshed from `port/overrides/gow2_overrides.cpp` and ext/PS2Recomp-iop's `iopn_*.cpp` before each build,
  stops on a differing copy; port/iopn15/build_sw15.sh and port/iopn16/build_sw16.sh just exec it. A candidate's
  console log must show `[mc2] native save store`. docs/switch.md "Build".
- **Next** (brief order): 1. 0x68 0x3050 (SMPD's boot), surveyed in iop-native.md "Survey for the next step: 0x68
  0x3050" (an in-place native function making the kernel calls through `callImport`; check: SMPD's data + arena and the
  kernel's thread / semaphore tables after the call vs an IRX run). 2. SMPD's loader thread 0x4718 (#129), #9's bank
  loader, the boot commands 0x00 / 0x3b / 0x3c / 0x3e, the RPC servers, until 989NOMID / SMPD are not loaded. 3. Then
  the kernel HLE / run loop / clock (the CD thread's hardware timer and cdvdman 37 are HLE imports until then).
- Scripts (not in git): port/iopn16/ (pair16.sh / sndgp16.sh with GOW_AUDIO_OUT=0, check.sh, console_snd16.sh,
  inputs_check.sh). Console scripts: re-read CURRENT_DEFAULT before a session; use tools/switch/build_iop_sw.sh. PC builds: VS BuildTools cmake (`C:/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/
  Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe --build out/build --config RelWithDebInfo --target
  ps2EntryRunner -- -m:2`; not on PATH); an iop_native.h change rebuilds every iopn file (~40 min).

## IOP: module starts + RPC server threads native, entry log (agent gow2-iopn25, 2026-11-13) - handoff
Details: [iop-native.md](iop-native.md) "989snd's and SMPD's module starts, the RPC server threads". The console
default is the `CURRENT_DEFAULT:` line at the top of this file (unchanged: update_iopn24b; no console run this session).
- Native now (ext gow2-iop **54c0737**, not merged): 989snd's module start 0x1ad4 (incl. the 0x1000-byte 0xab fill:
  20 k of the ~50 k boot-only IRX instructions), its RPC server threads 0x18e0 / 0x1a60, SMPD's module start 0x3648
  (+ 989snd exports #100 / #93 / #97 as stores). No new stub (module entries and thread entries reach the dispatcher).
  Switches `GOW_NATIVE_SND_START=0`, `GOW_NATIVE_SND_RPCTHREADS=0`, `GOW_NATIVE_SMPD_START=0`.
- Check (PC): IOP RAM after each module start (`PS2X_IOP_START_DUMP`) native = IRX except dead stack words; import
  trace the same calls / arguments.
- New diagnostic **`PS2X_IOP_ENTRYLOG=<file>`** (+ `PS2X_IOP_NATIVE_STATS=1`): every compiled IRX entry with its `$ra`
  and thread per window = the call graph of the remaining IRX code. The boot list it gave is in iop-native.md (cmd 0x00
  init 0x72a8 with its callees, 0x1410 / 0x250 glue of cmd 0x68, cmds 0x3b / 0x3e / 0x3c, the fill-done thread's 4-5
  declined iterations at boot, the never-called loader server 0x1964).
- ERROR-55 soak (port/iopn25/soak.sh, 5 parallel x 150 s, binary b2 = 54c0737): rounds m1-m9 = **45 runs: 0 ERROR 55 /
  OUT OF DATA, `interpreted=0`, `missing_audible=0`, `preempted_off=0` everywhere; but 3 runs (m2_5, m3_2, m3_4, two
  consecutive rounds) printed `989 ERROR 54 84010003` once at t = 35-40 s (the New Game load, fps 12)**; the last 30
  (m4-m9) clean. Error 0x36 = the stream channel step's starve counter (+0x74 reaching 9, 0x135b4: the stream stops).
  It correlates 1:1 with the fill-done thread taking a 5th declined (IRX) iteration (`[snd989-fill] 5 as IRX code`,
  SMPD reader `CD errors 7` instead of 6): an extra CD-job / drive-error path at the load. Control with the three
  switches off (same binary, 15 runs): 0; iopn24's soak (ceab843): 0 / 30. Not proven caused by the new code (rounds
  clustered, host load); watch it. Fix direction: the fill thread's CD-job / drive-error paths natively, and why the
  load sees an extra drive error on the PC.
- Shadow pair p1 (port/iopn25/pair25.sh, 195 s, shadow = all IRX): shadows 0 mismatches, native `interpreted=0`,
  no 989 ERROR / OUT OF DATA, `missing_audible=0`, `preempted_off=0`, effect check ok, trace 6.50 % differing (range of
  earlier pairs 2.5-7.3 %).
- PC build note: gow2-switch's nat24 code uses `__builtin_expect` (ps2_vu1_native.h:1273), which MSVC lacks; the PC
  build here force-includes a define (port/iopn25/pcbuild.sh: `CL=-FI<scratch>/msvc_builtin.h`,
  `MSYS2_ENV_CONV_EXCL=CL`). Not changed in the branch (VU1 file, not IOP).
- **Next (fresh agent)**, in order: 1. cmd 0x00's init 0x72a8 (surveyed in iop-native.md; the Engine already has
  `groupLevel` (0x1ba6c / 0x1c740) and `spuFree` (0xfec4); the rest are stores, semaphores, LIBSD params, the tick
  thread / alarm set-up 0x74e4, effects 0xe4dc). 2. cmd 0x68's glue 0x1410 -> 0x250 at boot (why the wrapper
  declines there). 3. cmds 0x3b / 0x3e / 0x3c. 4. The fill-done thread's declined boot iterations (+ ERROR 54 above).
  5. The loader server 0x1964 (never called: a native that serves nothing and reports). Then the coverage run proving
  0 compiled IRX instructions, then IRX unload and the HLE / run loop / clock removal.
- Scripts (not in git): port/iopn25/ (pcbuild.sh <dir>, run1.sh, soak.sh (EXTRA= env), sum.sh, pair25.sh, check.sh,
  e1_entry.txt = the entry log of 54c0737's parent); binary port/iopn25/b2 (= 54c0737).

## IOP: fps bisect = fight-content noise, 0x1486c(0) from the fill thread native (agent gow2-iopn24, 2026-11-13) - handoff
Details: [switch.md](switch.md) "Paired fight fps: alternate the order (ABBA)", [iop-native.md](iop-native.md) "0x1486c(0)
from the fill-done thread". The console default is the `CURRENT_DEFAULT:` line at the top of this file.
- **fps regression of update_iopn23: not the IOP code.** Two more pairs (port/iopn24/off1 `Pb 1b`, off2 `1b Pb`) with
  all three new natives off (`GOW_NATIVE_SND_FILLTHREAD=0 GOW_NATIVE_SND_VOICESTART=0 GOW_NATIVE_SMPD_CDCB=0`, so the
  IOP code = nat23b's): iopn23 36.4 / 34.2 vs nat23b 35.4 / 40.4 fps, the same gap and spread as with them on. The
  fight's content differs per run (runs/frame 1791-2082, VU us/run follows the content). Content-matched (profsum's
  gameplay segment t=35-60 s, runs/f 1450-1480; new `tools/switch/gpvu.sh`): VU us per run iopn23 10.30-10.34 vs
  nat23b 10.24-10.40 over all 12 runs, GameThread ee + iop equal. The native IOP code runs inline on GameThread
  (core 1, ThreadNaming.h), starts no host thread, no spin: nothing on GSWorker's core 2. The one-at-a-time bisect was
  not run (the all-off arm already reproduces the gap).
- console_hw.sh: `Pb` after a test phase reinstalls the default (md5-checked), so `1b Pb` works (commit 1dd5306).
- Native now (ext gow2-iop **ceab843**, not merged): 0x1486c(0) from the fill-done thread's header path via the request
  thread's dispatcher (`snd989Dispatch1486c`), declined to IRX code when the plugin read could report an error
  (`readMayFail`); `GOW_NATIVE_SND_FILL1486C=0` = IRX. No new stub. PC pair w1 (195 s): 108 / 108 headers native,
  shadows 0 mismatches, interpreted=0, missing_audible=0, no 989 ERROR, effect check ok, trace 4.83 % differing.
  ERROR-55 soak (soak.sh, 6 rounds x 5 parallel, 150 s): **30 runs, 0 989 ERROR / OUT OF DATA**, interpreted=0,
  missing_audible=0, preempted_off=0.
- Switch build **update_iopn24a** = gow2-iop ceab843 (build_iop_sw.sh BRANCH=gow2-iop), main md5
  db8a13434aa3e8e1f1d22e0d6e8ce719. Console c1 (`M 1 2 3 Pb 1b`): ACCEPT ok in every run, movie 3758 / ended=1, 0 989
  ERROR / OUT OF DATA; but the default had meanwhile become update_nat24b (VU1 optimization 1), which iopn24a lacks
  (gameplay VU 10.25 vs 9.52 us/run), so its pair says nothing about the IOP code; c2 dropped.
- gow2-iop merged gow2-switch dd287f3 (nat24's VU1 work): **8ce6ada**; Switch build **update_iopn24b**, main md5
  0a92ec8e5b119fcea98ebfd4053f885a = the candidate (contains the default's ca6ea3c). Console (handheld, FTP,
  port/iopn24/seq3.sh, logs port/iopn24/d1-d3, not in git): **full check passed**: `ACCEPT ok` in every test run;
  intro movie 3758 pictures, ended=1, missing_audible=0; **0 989 ERROR / OUT OF DATA in all 9 runs**; save into slot 2
  (game state 17 -> 19 -> 20 -> 11), Load slot 2 (run2) and the migrated card's slot 1 (run3) -> gameplay (6 -> 9 ->
  11, screenshot). Paired fights, candidate / default nat24b: d1 (`Pb 1b`) 41.0 / 38.3, d2 (`1b Pb`) 39.8 / 35.8, d3
  (`Pb 1b`) 38.4 / 40.0 fps (mean 39.7 / 38.0); content-matched gameplay VU us/run 9.585 / 9.590, 9.593 / 9.530,
  9.514 / 9.565 (mean 9.564 / 9.562): **not worse**. Default restored after each run (md5 read back), SD clean.
  Not installed as default and not merged: waits for the coordinator (merge gow2-iop 8ce6ada into gow2-switch, IOP
  files only + the merge of dd287f3 that gow2-switch already has; then a default per the rule).
- Coverage (ceab843, `PS2X_IOP_COVER`, 200 s sndgp, port/iopn24/cov1.txt): after the first 60 s (12 windows)
  **0** compiled 989NOMID / SMPD instructions; all that is left runs at boot (windows 0-11): 989NOMID ~50 k
  instructions (0x1ba8-0x1c04 ~20 k, 0x1c7b4 / 0x1c734 / 0x1c874 ~13 k, 0xffa8 / 0xff1c, 0xe490, 0x1b82c ...;
  covboot989.txt), SMPD ~1.2 k (0x3648-0x3cf4, its lock 0x5314 / 0x53d8, 0x1db8 / 0x54d8 / 0x4d3c before the
  native request thread runs; covbootsmpd.txt). Functions: 0x1ba8 is in 989snd's start 0x1ad4 (fills its 0x1000-byte
  block with 0xab, SIF / RPC / thread set-up); 0x1c740 (0x1c68c curve, LIBSD 5: voice volumes, from 0x1ba6c), 0xfec4,
  0xe2c8 (LIBSD 31 / 19 / 5 / 11), 0x1b770.
- **Merged** (coordinator's OK): gow2-switch fast-forwarded dd287f3 -> **8ce6ada** (IOP files only: the two snd989
  files). **New console default update_iopn24b** (CURRENT_DEFAULT line committed first, ef7b3d6; installed with
  port/hw4/install_default.sh, main + npdm read back equal).
- **Next (fresh agent)**: perf check = gpvu.sh gameplay VU cost per run + alternated fight pairs. 1. The boot list (iopn19's: 0x4860, boot commands 0x00 / 0x3b / 0x3c / 0x3e, the loader RPC server 0x1964 + RPC
  threads), starting from covboot989.txt's ranges (map them to functions with port/iopn23/989.lst). 3. IRX unload +
  IOP kernel HLE / run loop / clock removal (interrupts-off invariant).
- Scripts (not in git): port/iopn24/ (runcon.sh, seq1.sh, seq2.sh, seq3.sh, consum.sh, run1.sh, pair24.sh, check.sh, soak.sh, sum.sh,
  winfit.py); binary port/iopn24/b1 (= ceab843).

## IOP: build safety (iopn files), 0x178e8 + SMPD 0x5540 native (agent gow2-iopn23, 2026-11-13) - handoff
Details: [iop-native.md](iop-native.md) "989snd's stream voice set-up 0x178e8 and SMPD's CD callback 0x5540",
[switch.md](switch.md) "Generated IOP code is always regenerated". The console default is the `CURRENT_DEFAULT:` line at
the top of this file.
- **Build safety** (master 2b58bc0 + fd595ae): every Switch build (tools/switch/build_switch.sh, so build_iop_sw.sh,
  port/hw, port/nat* via build_private.sh) now regenerates the gitignored `iopn_*.cpp` with
  `tools/iop/iopn_sync.sh copy <stage>` (iopn_gen.py + native_overrides.txt + port/iop_mods; cache /root/g2sw/iopn-gen).
  It stops the build on any difference, missing file or extra file, and refreshes `$INPUTS/iopn`. Every
  /root/g2sw/inputs*/iopn lacked the 15778 stub. Stubs follow the built branch: a native_overrides.txt line with
  `since=<ext commit>` is generated only when `$BRANCH` contains that commit, so gow2-switch gets the same files as
  before (checked byte-equal against inputs-nat23 / inputs-iop). **Every new stub line needs `since=`.** PC builds run
  `bash tools/iop/iopn_sync.sh copy ext/<worktree>/ps2xIOP/src/native`. In WSL, set `IOPN_GIT=ext/PS2Recomp
  IOPN_REV=<branch>`, because git there cannot read a Windows worktree.
- Native now (ext gow2-iop, not merged into gow2-switch): **623db93**, 0x178e8 the stream voice set-up
  (`Engine::streamVoiceStart`, mono path; the stereo path declines to IRX), new stub `989nomid_irx 178e8
  since=623db93`, shadow `vstart`, `GOW_NATIVE_SND_VOICESTART=0` = IRX. **7f0af12**, SMPD's CD callback 0x5540,
  `GOW_NATIVE_SMPD_CDCB=0` = IRX.
- PC pair v1 (shadow + 3 native, 195 s): shadows 0 mismatches (vstart 107/0, cycles exact), interpreted=0,
  missing_audible=0, no 989 ERROR, preempted_off=0, trace 99.65 % / 4.22 %. Pair v2 (shadow + 1 native): vstart 114/0, effect check ok, trace 99.83 % / 2.50 %.
  Metric (compiled IRX instructions per 5 s): 989NOMID ~0.8-4.8 k -> **~0.3-2.4 k**, SMPD -> **0**.
- ERROR-55 soak: 30 runs (soak.sh, 6 rounds of 5 parallel all-native runs, 150 s each) + v1 / v2's 4 native runs:
  **0** 989 ERROR, 0 OUT OF DATA, interpreted=0, missing_audible=0, preempted_off=0 in every run.
- **Next**: 1. 0x1486c(0) called as IRX code by the fill-done thread's header path (0x15b70, fillthread.cpp:305).
  Serve it with the request thread's native dispatcher (iop_native_snd989_request.cpp); that takes the rest of the
  compiled 989NOMID code (entries 0x1486c / 0x149c0 / 0x151fc / 0x152b8 / 0x15518). 2. iopn19's list: 0x4860 (#9),
  boot commands 0x00 / 0x3b / 0x3c / 0x3e, the loader RPC server 0x1964 + RPC threads (boot only, not in the gameplay
  coverage). 3. Unload 989NOMID / SMPD IRX code, then remove the IOP kernel HLE / run loop / clock (keep the
  interrupts-off invariant). Merge request for gow2-iop 7f0af12 is with main.
- Scripts (not in git): port/iopn23/ (run1.sh, pair23.sh <bin> <tag> [secs] [extra natives], check.sh <tag> (deletes
  the traces at its end; run it once), sum.sh, soak.sh <secs> <rounds..>, cov1.txt + cov989.txt / covsmpd.txt the
  coverage of 938215f, t178e8.txt). Binary port/iopn23/b1 (= 7f0af12 + regenerated iopn; delete when unused).
  iopn22's b1 deleted.
- **Merged** gow2-iop into gow2-switch: fast-forward to **7f0af12** (IOP files only; main's OK). Switch build
  **update_iopn23** (tools/switch/build_iop_sw.sh; iopn regenerated with the 15778 / 178e8 stubs), main md5
  fcc233c7bcb16337a055596c0fc61b29. **Installed as the console default** (CURRENT_DEFAULT line committed first, read back).
- Console check (handheld, FTP, port/iopn23/runcon.sh, logs port/iopn23/con1 / con2 + .log, not in git): `ACCEPT ok` in
  every test run; intro movie 3758 pictures, ended=1, missing_audible=0 in all windows; 989 ERROR / OUT OF DATA: **0**
  in all 8 runs. Save from 1b (data01.bin written), then Load slot 2 (run2) and the migrated card's slot 1 (run3) both
  reach gameplay. SD card clean afterwards, default restored after each sequence (md5 read back).
- Paired fight fps (tools/switch/fightsum.py; default Pb, which always runs first, / candidate 1b): con1 38.9 / 35.0,
  con2 38.8 / 36.6. The candidate's IOP ms per window is lower (665 / 689 vs 699 / 768) and so is its EE ms. Its worker
  is VU-bound: 1962 runs/frame vs 1878-1907, VU 11.1-11.8 vs 10.7-10.9 us per run. nat23's same-order pairs showed the
  same pattern (its 1b 30.1 / 37.1 / 37.9 vs Pb 35.3-40.8). I read this as within the spread / order effect, not as a
  cost of the IOP code. A 1b-before-Pb order is not possible with console_hw.sh (Pb needs the default installed).
- **Reversed-order pairs (coordinator's request):** update_iopn23 was installed as the default, then `Pb 1b` with
  UPD=update_nat23b (con3 / con4). Results: iopn23 first 38.5 / 36.0, nat23b second 40.5 / 36.6. Over all 4 pairs
  iopn23 averages 36.5 fps and nat23b 38.7. VU us per run is 11.19 vs 10.71 (+4.5 %), while iopn23's IOP ms per window
  is lower. That suggests contention on the GSWorker core, not the order. **Rolled back: CURRENT_DEFAULT =
  update_nat23b again** (committed first, installed, md5 read back). **gow2-switch (7f0af12) now carries the IOP
  pieces**, so any default built from it should wait for this check. Investigate first: on the console, which thread
  runs the native IOP code (inline on the EE thread / the audio watchdog thread) and on which core. Then bisect: switch
  off GOW_NATIVE_SND_FILLTHREAD / _VOICESTART / SMPD_CDCB with env.txt EXTRA_ENV on update_iopn23 (1b) vs nat23b.
  docs/switch.md "Paired fight fps: alternate the order".
- **Next (fresh agent)**: the fps bisect above first. Then 0x1486c(0) from the fill-done thread. The request thread's
  `Run::dispatch()` (iop_native_snd989_request.cpp) needs a caller-neutral form: its error paths (0x2018 reports in
  0x15020 / 0x15158, ReportedA / B states) resume into the request thread's loop. Either decline before any store when
  an error is possible, or give the fill thread its own resume state. Then iopn19's boot list, then IRX unload + HLE
  removal.

## IOP: merge e5e488d, fill-done thread 0x1573c native (agent gow2-iopn22, 2026-11-13) - handoff
Details: [iop-native.md](iop-native.md) "989snd's fill-done thread 0x1573c". The console default is the `CURRENT_DEFAULT:`
line at the top of this file.
- Merged gow2-iop (iopn21's 9d4dc60 request thread + c58dca3 interrupts-off fix) into **gow2-switch e5e488d** (IOP files
  only, no conflicts; main told); gow2-iop fast-forwarded to it.
- Native now (ext gow2-iop **938215f**, not merged into gow2-switch): the fill-done thread **0x1573c** from its loop top
  0x15778 (header parse, 0x1805c ADPCM loop flags, 0x1826c transfer queue append, 0x18308 read queue); rare paths run
  one iteration as IRX code; `GOW_NATIVE_SND_FILLTHREAD=0` = IRX. **New override stub `989nomid_irx 15778`
  (tools/iop/native_overrides.txt): any tree that builds this (the Switch tree at merge time) must regenerate its iopn
  files** (`python -I tools/iop/iopn_gen.py port/iop_mods <ext>/ps2xIOP/src/native`; they are gitignored).
- PC pair q2 (shadow + 3 native, 195 s): shadows 0 mismatches, interpreted=0, missing_audible=0, effect check ok, trace
  99.44 % / 6.07 %, no 989 ERROR, preempted_off=0. Metric (compiled 989NOMID per 5 s): ~8-15 k -> **~0.8-4.8 k**.
- **Next**: 1. **0x178e8** (the stream voice set-up / start, 92 calls per 5 windows, called as an IRX call by the native
  voice-transfer thread's 0x174ec at 0x1761c with `$ra` = 0x1d360, and by 0x1573c's rare & 0x40 path): CpuSuspendIntr,
  per stream of the chain (s2, loop at 0x18008), the voice record 0x26028 + 56 * voice (+0x20 / +0x22 volumes, +0x1b,
  +0xc), [0x1f008]++, 0x1bfa0 (the voice volumes), the mono path 0x17d74 .. 0x17f54 (0x1c68c curve, LIBSD 5 / 7 / 8 / 9,
  0x19724 pitch bend), the stereo path 0x17b54 .. 0x17d70 (second voice s5, never on the PC). The Engine in
  iop_native_snd989_set.cpp already has 0x1bfa0 (`voiceVolumes`), 0x1c68c (`curve`) and 0x19724: build 0x178e8 on them
  as an override at its entry (decline = the compiled code). That removes most of the rest (0x1bfa0 .. 0x1c3d4,
  0x1c68c .. 0x1c73c, 0x19724 are all its callees). 2. SMPD's CD callback 0x5540, 3. iopn19's list (0x4860 #9, boot
  cmds 0x00 / 0x3b / 0x3c / 0x3e, loader RPC server 0x1964 + RPC threads), 4. unload + remove HLE / run loop / clock
  (keep the interrupts-off invariant). A fresh coverage run (`PS2X_IOP_COVER=<file>`, port/iopn20/cov.py) first.
- Scripts (not in git): port/iopn22/ (run1.sh, pair22.sh <bin> <tag> [secs] [extra natives], check.sh <tag> (prints
  its top lines before the dma/sema list: use `| head`), sum.sh, 989.lst / smpd.lst, t1573c.txt / t178e8.txt annotated
  listings); binary port/iopn22/b1 (= 938215f, delete when unused); runs q1 (broken mask build, ignore) / q2. iopn21's
  b2 deleted. PC cmake: "C:/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/
  Microsoft/CMake/CMake/bin/cmake.exe" (not on PATH in Git Bash).

## IOP: x1 verdict, merge 8739999, stream request thread 0x13ae8 native, underrun hunt (agent gow2-iopn21, 2026-11-13) - handoff
Details: [iop-native.md](iop-native.md) "989snd's stream request thread", "Stream supply event log". The console default
is the `CURRENT_DEFAULT:` line at the top of this file.
- x1 verdict: the known intermittent underrun, not the native stream threads (same 4-line sequence as iopn14's d1 and
  the console IRX-thread fights; 8 stressed runs r1-r3 (2-3 parallel on 2-3 cores) clean in native / x1 configs, the
  one error in r3_irx = stream threads IRX). Merged gow2-iop 9487861 into **gow2-switch 8739999** (main's OK);
  gow2-iop fast-forwarded.
- Native now (ext gow2-iop **9d4dc60**): the request thread **0x13ae8** with 0x1486c / 0x15158 / 0x15020, 989snd's lock,
  SMPD's read callback **0x1db8** (+ 0x54d8 / 0x4d3c, SMPD's lock); `GOW_NATIVE_SND_REQTHREAD=0` = IRX. Pair p1: shadows
  0 mismatches, interpreted=0, missing_audible=0, effect check ok, trace 99.35 % / 6.04 %. Metric per 5 s: 989NOMID
  ~36 k -> ~8-15 k, SMPD ~6.3 k -> ~0.1-1.1 k.
- **Underrun root cause + fix** (iop-native.md "Stream underruns"): an emulator bug. Our IOP served the transfer-done
  callback 0x7974 / alarms inside CpuSuspendIntr sections and switched threads at slice ends; in 989snd's queue append
  0x1826c the loader took the half-appended record -> queue head 0, tail stale -> refills into a dead list -> every
  stream stopped (ERROR 55, with an EE-fed stream also OUT OF DATA / ERROR 125). Found with `GOW_SND_EVLOG=1` (p6_n3's
  dump: port/iopn21/dump2.txt). Fix ext gow2-iop **c58dca3**: interrupt enable per thread context; while off, no DMA
  interrupt / guest callback / alarm and no preemption (cap 256 slices); `GOW_IOP_INTR_HOLD=0` = old. Old mode:
  `preempted_off` 1-2 per run; fixed: 0. Pair p9 (fix): shadows 0 mismatches, interpreted=0, missing_audible=0, effect
  check ok, trace 99.30 % / 4.75 %. Validation: 40 runs (8 rounds of 5 in parallel: 4 native + 1 IRX shadow) +
  p9's 3: **0 errors**, preempted_off 0, released 0, missing_audible 0 (base rate before: ~3 hits in ~45 runs).
  Applies to the Switch too (inline IOP uses the same runCycles loop). Not merged into gow2-switch yet (main decides
  which console candidate); gow2-iop HEAD c58dca3 (+ 9d4dc60 the request thread).
- **Next** (coverage run with the fix, port/iopn21/cov2.txt, `python -I port/iopn20/cov.py port/iopn21/cov2.txt
  "989NOMID.IRX;1" 12`): 989NOMID left ~22 k / 5 s in coverage mode: 1. the CD / EE fill thread **0x1573c** (0x15778
  .. 0x158ec, 0x15aec .. 0x15cdc, 0x15e1c .. 0x15eb8, 0x16578 .. 0x169f4 incl. 0x16864 .. 0x16924 and its 0x1826c
  append; calls 0x10ca0), 2. 0x178e8 (stream end) with 0x17980 .. 0x17f80 and 0x18008 .. 0x1813c (voice set-up),
  3. 0x1bfa0 .. 0x1c3d4 / 0x1c68c .. 0x1c73c / 0x19724 (callers to identify), 4. SMPD's CD callback 0x5540 (cdvdman:8,
  ~2.8 k), then iopn19's list (0x4860 #9, boot cmds 0x00 / 0x3b / 0x3c / 0x3e, loader RPC server 0x1964 + RPC
  threads), then unload + remove the IOP HLE / run loop / clock (keep the interrupts-off invariant, iop-native.md).
- Scripts (not in git): port/iopn21/ (run1.sh <bin> <name> <secs> <affinity> [ENV..], batch.sh, hunt.sh, pair21.sh
  <bin> <tag> [secs] [extra natives], check.sh <tag>, sum.sh <runs..>); binary port/iopn21/b2 (= c58dca3, delete when
  unused); dumps port/iopn21/dump1.txt (p1_nat) / dump2.txt (p6_n3), runs/p1_nat, p6_n3, r3_irx logs. iopn20's b2
  deleted.

## IOP: 989snd stream system threads 0x170e8 / 0x16c9c + interrupt 0x7974 native (agent gow2-iopn20, 2026-11-13) - handoff
Details: [iop-native.md](iop-native.md) "989snd's stream system threads". The console default is the `CURRENT_DEFAULT:`
line at the top of this file.
- Merged gow2-iop (iopn19's 2a5a21c / 8d0a5de) into gow2-switch: **554bdd3** (IOP files only, no conflicts); gow2-iop
  fast-forwarded to it.
- New diagnostic (ext 46b2720): `PS2X_IOP_COVER=<file>` = compiled IRX code off (interpreter oracle), per-PC counts of
  each stats window appended to the file: the coverage of the IRX code still running (17 gameplay windows: 989NOMID
  ~52 k / 5 s, all of it 989snd's stream system + its lock and 0x178e8's voice set-up; SMPD ~6.2 k = its plugin
  callbacks 0x1db8 / 0x4d3c / 0x5314 .. 0x5580).
- Native now (ext **9487861**, `iop_native_snd989_stream.cpp`): the voice-transfer thread **0x170e8** with 0x174ec /
  0x18308, the stream loader thread **0x16c9c** with 0x16fe4, the transfer interrupt handler **0x7974**. Switches
  `GOW_NATIVE_SND_XFERTHREAD`, `GOW_NATIVE_SND_LOADTHREAD`, `GOW_NATIVE_SND_XFERINTR` (=0: IRX code);
  `GOW_SND_XFER_LOG=1`. Rare paths still call IRX code (0x2018, 0x171c0, 0x178e8, 0x18308-already-queued) with `$ra`
  = 989snd + 0x1d360 / 0x1d364.
- PC: pair x3 (shadow = all IRX): shadows 0 mismatches, `interpreted=0`, `missing_audible=0`, effect check ok, trace
  99.47 % / 4.35 % (baseline 98.58 % / 7.27 %), no 989 ERROR. **Progress metric** (compiled IRX instructions per 5 s
  of gameplay): 989NOMID ~55 k -> **~36 k**, SMPD ~6.3 k (unchanged). Pair x1 (only 0x170e8 native) once had 989
  ERROR 55 x2 + EE-stream error 125 and a dead stream system in the native run; not seen in x2 / x3 (watch it).
- Console: not run (the coordinator's combined check does that). These commits are on gow2-iop only.
- **Next** (by the coverage, per 5 s): 1. the request thread **0x13ae8** (WaitSema [0x1efe0]; 0x16c24, 0x1486c(0) the
  request dispatcher by flags: 0x800 -> 0x14a58 IOP RAM, 0x2000 -> 0x14eec sifcmd, 0x1c000 -> **0x15158** the EE /
  plugin fill (with **0x15020**: jalr to the plugin callbacks = SMPD 0x1db8 / 0x536c, under 989snd's lock 0x105c0 /
  0x10744), else 0x1554c CD; 0x144d4 / cdvdman:10 paths) ~21 k; 2. the CD / EE thread **0x1573c** (1336 words,
  covered: 0x15778 .. 0x158ec, 0x15aec .. 0x15cdc, 0x15e1c .. 0x15eb8, 0x16578 .. 0x169f4) ~6.5 k; 3. 0x178e8 (the
  stream end, 63 calls / 150 s) and 0x171c0; 4. SMPD's plugin callbacks 0x1db8 / 0x536c / 0x4d3c; then (handoff of
  iopn19) 0x4860 (#9), boot commands 0x00 / 0x3b / 0x3c / 0x3e, the loader RPC server 0x1964 and the RPC threads
  0x18e0 / SMPD's; then 989NOMID / SMPD IRX code unloaded and the IOP kernel HLE / run loop / clock removed.
  Coverage tools: port/iopn20/cov.py <cover file> <module> [skip windows] (covered ranges), ann.py <cover> <module>
  <listing> <lo> <hi> (the listing annotated with counts).
- Scripts (not in git): port/iopn20/ (sndgp20.sh, pair20.sh <bin dir> <tag> [secs], check.sh <tag>, boot20.sh,
  cov1.txt the coverage run). Binary port/iopn20/b2 (= 9487861; delete when done). iopn19's b3 deleted.

## IOP: loader thread 0x4718 + 989snd #129, tick thread, timer handlers, RPC function native (agent gow2-iopn19, 2026-11-13) - handoff
Details: [iop-native.md](iop-native.md) "SMPD's loader thread 0x4718 and 989snd #129 natively" and "The tick thread and
the two timer handlers". The console default is the `CURRENT_DEFAULT:` line at the top of this file.
- Merged gow2-iop (iopn17/18: SMPD boot 0x3050 native) into gow2-switch: **4239a4b** (coordinator: gow2-nat19 builds
  and console-checks the combined candidate). gow2-iop then fast-forwarded to it; gow2-switch is merge-only now.
- Native now (ext gow2-iop): **2a5a21c** the loader thread 0x4718 as a native IOP thread with **989snd #129** (0x83bc,
  the incremental bank parser: 0x99fc upload, 0x9e28 link, 0x8208, SMPD 0x381c kind 1; resumable across its channel /
  transfer waits) and 989snd's transfer-done handler 0x789c; then (`iop_native_snd989_tick.cpp`) 989snd's tick thread
  0x7810, its alarm 0x7844, SMPD's timer handler 0xf50 and 989snd's RPC function 0x1878 (the wrapper entered with
  `$ra` = 989snd + 0x1d35c, the end of its text, where the same handler finishes it). Switches `GOW_NATIVE_SMPD_LOADER`,
  `GOW_NATIVE_SND129`, `GOW_NATIVE_SND_XFERDONE`, `GOW_NATIVE_SND_TICKTHREAD`, `GOW_NATIVE_SND_ALARM`,
  `GOW_NATIVE_SMPD_ALARM`, `GOW_NATIVE_SND_RPC` (=0: IRX code); `GOW_SMPD_LOADER_LOG=1` per-bank hashes.
- PC: the 6 banks of sndgp load with equal header / SPU RAM hashes native vs IRX #129; pairs (shadow = all IRX):
  2a5a21c pair p1 99.56 % / 4.22 %, 8d0a5de pairs p2 99.93 % / 3.26 %, p3 99.32 % / 5.76 % (baseline 98.58 % / 7.27 %);
  shadows 0 mismatches, `interpreted=0`, `missing_audible=0`, effect check ok, no native 989 ERROR. Per 5 s of gameplay compiled IRX code entered: 989NOMID ~97 k -> ~55 k instructions, SMPD ~10 k -> ~6.4 k.
- Console: not run (nat19 does the combined candidate; these commits are not in gow2-switch yet: merge when the
  coordinator says the worktree is free).
- **Next** (the compiled IRX code that still runs, by entries per 130 s): 989snd's stream system threads from #48:
  0x1573c (0x15784 / 0x152b8), 0x13ae8 (0x13ce4 / 0x13bf8 / 0x13b58), 0x170e8 (0x17144 / 0x17640 / 0x176ec), the stream
  loader 0x16c9c (0x16d44 / 0x16d9c / 0x16e98), 989snd 0x10810; SMPD 0x536c and 0x1db8; then 0x4860 (#9's bank load
  from a file: not seen in sndgp), boot commands 0x00 / 0x3b / 0x3c / 0x3e, the loader RPC server 0x1964 (0x123457)
  and the RPC threads 0x18e0 / SMPD's; then 989NOMID / SMPD IRX code unloaded and the IOP kernel HLE / run loop /
  clock removed.
- Scripts (not in git): port/iopn19/ (sndgp19.sh, pair19.sh <bin dir> <tag> [secs], check.sh <tag>, boot19.sh;
  989.lst / smpd.lst full listings by tools/iop/irxlist.py). Binary port/iopn19/b3 (= 8d0a5de, delete when done).

## IOP: SMPD boot 0x794 (TOC) + 989snd #48 native (agent gow2-iopn18, 2026-11-13) - handoff
Details: [iop-native.md](iop-native.md) "SMPD's boot 0x3050 natively". The console default is the `CURRENT_DEFAULT:`
line at the top of this file.
- Native now (ext gow2-iop 13ead0a, 76ef951, `iop_native_smpd_boot.cpp`): **0x794** (the TOC: ISO 9660 walk through
  cdvdman sceCdRead / Sync / GetError via `callImport`, the date string 0x9bb0, GODOFWAR.TOC via ioman into 0x3c5c's
  buffer) and **989snd #48** (0x10cbc: 4 threads incl. the stream loader 0x16c9c, 5 semaphores, records / buffers /
  streams through SMPD 0x381c kinds 4 / 5 natively, SPU RAM through the Engine's spuAllocBlock = `iopSnd989SpuAlloc`).
  The whole boot 0x3050 runs without IRX code. Switches: `GOW_NATIVE_SMPD_BOOT_IRX=1` (0x794 as IRX), `GOW_NATIVE_SND48=0`.
- PC: boot dumps native = IRX (now incl. the 0x8c8c allocations and 989snd's data / bss), kernel traces equal (leftover
  registers aside). sndgp 195 s pair h1: shadows 0 mismatches, `interpreted=0`, `missing_audible=0`, 989 ERROR 0 / 0,
  trace compare 99.41 % / 7.13 % (baseline 98.58 % / 7.27 %), effect check ok.
- Console: not run yet. Coordinator (2026-11-13): wait until gow2-nat19 has committed in ext/PS2Recomp-switch, then
  merge gow2-iop (IOP files only, the worktree must hold no one else's uncommitted changes), `tools/switch/build_iop_sw.sh
  update_iopn18` and one handheld check (ACCEPT ok, paired fight, movie with sound, save/load on a card copy, restore).
- **Next**: the loader thread 0x4718 (survey: loop { WaitSema [0xa670]; slot 0x2730([0x8cb8] & 0xf); repeat
  sceSifGetOtherData(EE [0x8cbc] - (ee & 0xf), 0x2010 into [0x8cc0] + ..), DelayThread(1000), v = 989snd #129 (0x83bc:
  ~1180 instructions with callees 0x99fc / 0x9dd8 / 0x9e28 / 0x8208 / 0x7fbc, the incremental bank parser)(buf + 0x10,
  0x2000), [0x8cbc] += 0x2000, DelayThread(1000) while v == 1; v == 0: #129(0); slot +0xc: 0x4330 (SPU free); #15;
  slot[0] = v, +0x20 |= 0x2000, 0x2a10(1) } - a native thread like the reader's, #129 inside the Engine), 0x4860 (#9's
  bank loader), boot commands 0x00 / 0x3b / 0x3c / 0x3e, the
  RPC servers; then 989NOMID / SMPD IRX code unloaded, the IOP kernel HLE / run loop / clock removed.
- Scripts (not in git): port/iopn18/ (boot18.sh <bin> <tag> <secs> [ENV..] = boot dump run, pair18.sh / sndgp18.sh /
  check.sh as iopn17's). Binary port/iopn18/b2 (delete when done).

## IOP: SMPD's boot 0x3050 native (agent gow2-iopn17, 2026-11-13) - handoff
Details: [iop-native.md](iop-native.md) "SMPD's boot 0x3050 natively". The console default is the `CURRENT_DEFAULT:`
line at the top of this file.
- Native now (ext gow2-iop dc22b56 + e15a75e, `ps2xIOP/src/native/iop_native_smpd_boot.cpp`): 0x3050 as resumable
  steps: its own part (argument block, EE addresses, memsets, 989snd #97, 3 semaphores), 0x4e70 (pools + constructors),
  0x6d24 (after 989snd #48), 0xf80 (CD thread + hardware timer), 0x4c1c (loader thread 0x4718), 0x79b0 (vag slots),
  0x2b24(1) / 0x2a10(1). Still IRX code, entered with `$ra` = SMPD + 0x7f00 (an override there resumes the handler; no
  stub, any iopn_smpd works): **0x794** (the TOC) and **989snd #48** (0x10cbc). Switches `GOW_NATIVE_SMPD_BOOT=0`,
  `GOW_NATIVE_SMPD_BOOT_IRX=<hex>` (bit 0 0x794 .. 5 0x79b0); check `GOW_SMPD_BOOT_DUMP=<file>`.
- PC: boot dumps (SMPD data / bss 0x8b10-0xb5b0, the arena, 989snd's #97 words) native = IRX, also with every step as
  IRX code (mask 3f); `PS2X_IOP_TRACE` kernel calls equal (only ignored leftover registers, #97 / the DMAs' form differ).
  sndgp 195 s pairs (`port/iopn17/g1_*` without the 0x6d24 step, `g2_*`, `g3_*` = the committed code):
  shadows 0 mismatches, `interpreted=0` (native), `missing_audible=0` everywhere, the boot `[smpd-boot] native v0=0`;
  trace compare g1 99.41 % / 5.10 %, g2 98.77 % / 8.82 %, g3 98.43 % / 8.67 % (baseline 98.58 % / 7.27 %; the boot
  runs once, the rest is run-to-run timing); effect check g1 / g3 ok, g2 FAILED only because its shadow (all-IRX) run
  had `989 ERROR 55` twice (fewer reader signals, semaphores 11-14, as iopn16's f1). `989 ERROR 55`: shadow 0 / 2 / 0,
  native 0 / 0 / 0.
- Console: not run. The coordinator asked to wait (gow2-nat19's full.sh copies the gow2-switch worktree): when it
  says the worktree is free, merge gow2-iop into gow2-switch (ext/PS2Recomp-switch), `tools/switch/build_iop_sw.sh
  update_iopn17` and one handheld check (ACCEPT ok, restore the default).
- **Next**: 1. 0x794 natively: `[a1bc+0x14]` != 0 -> [0x8b14] = 2, [0x8b1c] = [a1bc+0x18] + 0x10b; memset(0x8f70, 0xed,
  0x808); 0x1bc([0x8b18] + 0x10, 0x8f70) = a CD sector read (cdvdman 6 / 11 / 8: sceCdRead / sceCdSync / ...; non-zero
  -> -2); 0x94 = a both-endian ISO 9660 word (root extent +0x9e, size +0xa6; 0xedededed -> -0xb); a directory walk
  (records by length byte, 0x78 / 0x3d8 name compares, flags & 2 = subdirectories pushed on a 16-byte stack at sp+0x20),
  then sprintf (sysclib 19) of the TOC path 0x8074 with the found extents, ioman 4 / 8 / 8 / 6 / 5 (open, lseek end,
  lseek 0, read into 0x3c5c(size), close) -> [0x8b20] buffer, [0x8b24] count, [0x8b28] / [0x8b2c] tables. The CD reads
  go through `callImport` (HLE cdvdman until CDVD is native). 2. 989snd #48 (0x10cbc: 989snd's stream system, its
  CreateThread of 0x16c9c = the stream loader thread of task 2). 3. Then the brief's task 2 (0x4718 #129, #9's bank
  loader, boot commands 0x00 / 0x3b / 0x3c / 0x3e, the RPC servers) and task 3.
- Scripts (not in git): port/iopn17/ (pair17.sh <bin dir> <tag> / sndgp17.sh with GOW_AUDIO_OUT=0, check.sh <tag>);
  binaries deleted (rebuild: VS cmake in ext/PS2Recomp-iop, copy the exe to port/iopn17/<dir>/).

## Native packet path 16: wind / 0x1120 / 0x15d0 / generic loops on the run's named values (agent gow2-nat18, 2026-11-12) - handoff
Details: [vu1.md](vu1.md) "Native packet path 16". The console default is the `CURRENT_DEFAULT:` line at the top.
- Done (ext gow2-switch 53c0256, 801a049, a514e49): step 3b part 4. **Every path-A run and every 0x1120 run now keeps one
  set of named values (`SetA`) to its end** (KCHECK runa = seta 5063 / 3572 / 4235; r1120 = s1120 318 / 56 / 800):
  - the wind / wind-swap loops: `windTag<Swap, SetA>` (`WindIO<SetA>`), MAC state in SetA (`macOf` / `setMacOf`);
  - 0x1120: the run's values straight from the prologue's (`tset::proA`, no register read; 294 / 25 / 780 runs) or,
    after the clip path / a second pass, from the registers they leave; `p1120A`; its div / noDiv loops via vtxSetupA;
    the copy pass 0x15d0 (`p15d0A`, `tclip::noDiv<SetA>` via `NoDivIO<SetA>`);
  - the generic loops: the loop driver on `ra.i`; ad23 / f46 / 3ee4 / 3ee4-div as `tagT<K, SetA>` (`OnA<Ad23T>`,
    `OnA<Ee4T>`, `tset::checkedA`) texDiv (`texDivTag<SetA>`, TexDivIO), 7137 / 66bf / fb1e / 541e (`tagX<K, SetA>`,
    XIO); only the plain nmisc::loop calls (none in the recordings) still run their register form on a register file
    built from the values (`onRegs`).
  - `GOW_VU1PKT_TV` bits 28 (r1120), 29 (rwind), 30 (rgen); clear = the register flow (the oracle).
- Exact: fullcheck.sh x86 + aarch64 after each commit: 0 packets / carried qwords differing, kcheck-bad 0, forced
  declines restored, reccheck 0 differ (181 lines), kself 100000 cases 0 differing (new cases rwind / rnodiv / r1120 /
  rgen). Planted errors caught by KCHECK (wind, nodiv, r1120, s1120, ad23, f46, 3ee4, texdiv, l7137, l66bf, l541e, fb1e), pktcheck and kself (list in
  vu1.md). TV bits 28-30 clear: pktcheck / KCHECK unchanged.
- Console: no own session. The coordinator's new default update_hw4b (gow2-switch 801a049) contains this agent's first
  two commits and passed the full handheld console check (gow2-hw4), so the update_nat18 build was aborted. a514e49
  (texDiv / tagX on SetA) is not console-checked yet: build it with `port/nat18/build_sw.sh <update>` (gow2-switch
  HEAD, nat copies /root/src-clip + /root/clip-switch-build, inputs /root/g2sw/inputs-nat18 with the overrides
  diffed in) together with the next chunk, then ask the coordinator for a slot.
- **Next**: 1. a named form for any plain nmisc::loop kind that shows up (none in the recordings); 2. the clip path's typed pieces (clipTags /
  clipTail on `vc`) on named values, then proA can seed path A too (pathAChecked's getA goes) and putPro can go; the
  second pass (Cont: a SetA instead of a VU1State); the strip clip test + output pass (`vm` on `r`: the last putA);
  3. step 4 (typed per-slot carried state for the 16 KB block). Tools: `port/nat13/quick.sh [kself]`,
  `port/nat13/full.sh both` (~50 min; never edit the worktree while it runs), `port/nat17/kc.sh`, `port/nat18/build_sw.sh
  <update>` (Switch build, overrides diffed into the inputs).

## Native packet path 17: the run's state in its named values from the prologue on, the clip path on them (agent gow2-nat19, 2026-11-13) - handoff
Details: [vu1.md](vu1.md) "Native packet path 17". The console default is the `CURRENT_DEFAULT:` line at the top.
Scope (coordinator, 2026-11-13): step 3b + the console check only; step 4 (the 16 KB carried block) is gow2-nat20's
(ext/PS2Recomp-nat20, HN pkx20 / pka20, /root/g2pk20).
- Done (ext gow2-switch 56e49df, 5a8c1ad): step 3b part 5. Every first pass now keeps its state in `SetA` from the
  prologue on (KCHECK rpro 5957 / 5900 / 5939 = every first pass): no putPro outside KCHECK (TV bit 31), path A / 0x1120
  start from the values (r1120 from values 318 / 48 / 800 of 318 / 56 / 800), the clip path's tags + cull loop
  (`clipTagsT<SetA>`), its tail (`tclip::clipTailS<SetA>`) and the second pair's module callbacks (`tset::pairCallsA`:
  tclip::tramp) run on the values (TV bit 32 "rclip", 1476 / 4043 / 1268 calls). Typed pieces reach "register K" through
  `rv<K>` / `wv<K>` / `tvi` ... (`vfA<K>`: compile-time register number -> SetA field). SetA carries CLIP now.
  GOW_VU1PKT_TV / KStats widened to 64 bits / 48 ids.
- Exact: fullcheck.sh x86 + aarch64 after each commit (0 packets / carried qwords, kcheck-bad 0, forced declines restored,
  reccheck 181 lines 0 differ, kself 100000 cases 0 differing incl. the new cases rpro / rclip); plain pktcheck (no
  KCHECK: the shipped flow) 0; TV bits 31 / 32 clear: unchanged. Planted errors caught (list in vu1.md).
- Console (handheld, max clocks, FTP; logs port/nat19/con1-con4, not in git): **new console default update_nat19b**
  (`port/switch/out/update_nat19b/`, main md5 6cfcde59bed16aafdcb9ec409c314519) = **gow2-switch 51cbd17** (contains
  update_hw4b's 801a049, nat19's 56e49df / 5a8c1ad, the IOP merge 4239a4b with the native SMPD boot, gow2-nat20's
  carried-block / HdrBuf commits; built with port/nat19/build_sw.sh, overrides diffed in). Before: update_hw4b.
  `ACCEPT ok` in every test run (M, 1, 1b x3, 2, 3); intro movie 3758 pictures, ended=1, `missing_audible=0` and
  `interpreted=0` in all 36 windows, no OUT OF DATA; save into slot 2 of the card copy Save Complete (17 -> 19 -> 20 ->
  11); fresh boot -> Load slot 2 -> gameplay; migrated card copy -> Load slot 1 -> gameplay. Paired fight fps (pad
  script, default Pb then candidate 1b): con2 38.3 / 38.2, con4 41.2 / 41.2 (VU 10.3-10.7 vs 10.6-11.1 us per run);
  unpaired con1 1b 32.3 (an outlier), con3 Pb 41.2. Installed with md5 read-back; switch/gow2 left with logs, users,
  lang (+ gow2-prof1's prof_test.saves.bak / .tmp, not this agent's).
  port/hw/console_hw.sh fixes (not in git): Pb starts from a clean store (cleanup_tests), the store cleanup retries
  until the folder is gone (an FTP 451 had left the previous run's store: the save menu then asks more and the pad
  script toggles it, no fight), EXTRA_ENV for 1b (e.g. GOW_VU1PKT_TV bits for an A/B run).
- **Next** (what still reads the register file in the shipped path): 1. the strip clip test + output pass (putA, then the
  0x12b0 / 0x16a8 / 0x1bb0 / 0x1570 Op code on `vm`, stripChecked / polyClipChecked / outTag / unlit11Tag on VU1State):
  template them over the state like clipTagsT<St> (rv / wv / tvi), the inline Op code as typed code on SetA; 2. the second
  pass (Cont: a SetA instead of a VU1State + MAC state; secondPassChecked); 3. a named form for any plain nmisc::loop kind
  (onRegs; none in the recordings). Work in the own worktree ext/PS2Recomp-nat19 (branch gow2-nat19, at gow2-switch
  554bdd3; gow2-switch is merge-only): `WT=/mnt/c/.../ext/PS2Recomp-nat19 CP=/root/g2pk19 bash tools/vu1/pkt/sync.sh ...`
  (the nat13 / nat17 / nat19 scripts call sync.sh without WT: pass it through the env). Tools: `port/nat13/quick.sh [kself]`, `port/nat13/full.sh both` (~50 min; announce to
  main, nobody edits the worktree meanwhile), `port/nat17/kc.sh`, `port/nat19/counts.sh` (KCHECK named counts + plain
  pktcheck + kself), `port/nat19/plain.sh [env]`, `port/nat19/plant.sh <id>` (planted-error run), `port/nat19/build_sw.sh
  <update>` (Switch build, overrides diffed into /root/g2sw/inputs-nat19).

## Native packet path 18: step 4, the carried state typed (agent gow2-nat20, 2026-11-13) - handoff
Details: [vu1.md](vu1.md) "Native packet path 18". The console default is the `CURRENT_DEFAULT:` line at the top.
- Worktree: **own ext worktree `ext/PS2Recomp-nat20`, branch `gow2-nat20`**, rebased on gow2-switch 4239a4b (contains
  gow2-nat19's 5a8c1ad); harness copy `/root/g2pk20`, harness names pkx20 / pka20 (`port/nat20/sync.sh`). **Merged: gow2-switch
  fast-forwarded to 51cbd17** (2026-11-13, coordinator's OK).
- Done (ext gow2-nat20 fe7f3c6, 5b538cb, 8fc90a1, 51cbd17; repo 8469a4e, 13abda7, a1d2fcd + the docs / plant2.sh commit): measured what crosses
  runs (`tools/vu1/pkt/carrymap.cpp`): each run's input slot +0..245 and ITOP header buffer +0..78, the particle
  program's own layout over 0..927, the movie packet at 128, 930.w / 967.w (kinds 3 / 31; pktcheck had taken 930 as dead:
  fixed, 8469a4e). That is qw [0, 928) = three input regions + two header buffers: `Carry` / `InBuf` / `HdrBuf` (named
  header fields) / `CarryK` / `RunScratch` in `ps2_vu1_pkt_carry.inl`, static_asserted at their VU addresses; 928..1023
  is run scratch, proven by poisoning it after every run (`GOW_VU1PKT_CARRYPOISON=1`). **Every header-buffer access of
  the typed path is on HdrBuf's named fields** (51cbd17: runUnlit, the set-up functions take `const HdrBuf &`, kself,
  kickHeader; no raw `H[n]` left); the movie kick on `Carry::moviePacket`, the particle run on `tpart::Layout`.
  `GOW_VU1PKT_TV2` = second mask (bit 0 carry); TV bits 31 / 32 are gow2-nat19's.
- Exact: fullcheck.sh x86 + aarch64 on 51cbd17 (rebased) with the scratch poisoned (GOW_VU1PKT_CARRYPOISON=1, 6001 poisonings per stream): 0 packets / carried qwords differing (pktcheck, KCHECK, forced declines), kcheck-bad 0 on every id (both arches), reccheck 181 lines 0 differ, kself 100000 cases 0 differing; plain (no poison) the same. Planted errors: CarryK not put back -> pktcheck g1 8 packets differ (kind 3's clipper runs) + 930 / 967 carried differ in every run; carried qw 100.y / 300.w poisoned with the scratch -> ~4000 runs per stream carried state differs; pathA's lcm[1] read from lcm[2] -> KCHECK seta bad 2555 / 1248 / 2248 (f1 / g1 / g2). No new kself case: the layout is compile-time (static_asserts), no new kernel.
- Next: 1. the console check comes with the coordinator's next common
  candidate build from gow2-switch HEAD (no own console run). The shipped path's cost: two word loads per run.
  What step 4 leaves: the input slots stay address-indexed vertex buffers (the game reuses streams by VU address); the
  decoders still address the run's memory flat (RunMem) - typed batch inputs instead of flat addresses would be the next
  step. Tools: `port/nat20/` (sync.sh [SRC=head], chk.sh / chk2.sh / pk.sh + kb.sh / full.sh / cmap.sh / plant.sh,
  build_sw.sh [tag nat20, BRANCH]); full.sh through Bash run_in_background (a detached setsid job dies with its wsl.exe).

## Profiling (agent gow2-prof1, 2026-11-13) - handoff, finished
Details: [profile.md](profile.md). Profiling only, no code changed, nothing installed (the default was profiled as
installed, env.txt switches only). Logs `port/prof1/con1/` (update_hw4b) and `con2/` (update_nat19b), not in git.
- Critical path in fights: GSWorker (VU1 + VIF) 26-29 ms/f (96 %); GameThread 21 ms/f (EE 17.3 + IOP 3.8); GSThread
  (deko3d) 19.5; GPU 15.2 ms/f at the default 307 MHz (10.2 at 460). Max EMC / GPU clocks: no fps gain (CPU-bound).
- EE game code is flat: top function sub_00170DB8 0.65 ms/f, top 10 2.6, top 50 5.9 of 11.5 ms/f; ~30 % of hot
  functions' time is guest-RAM loads. The EE's whole memmove (1.45 ms/f) is the VIF1 chain copy (appendGuestBytes).
- KTIME does not see the typed run-a kernels any more (99 % of runs): needs timers in the run-a loops if per-call ns
  are wanted. SD free space cannot be read over sys-ftpd (sdspace.py: LIST timeout / 451).
- Console after session 2: update_nat19b restored (md5 read back), switch/gow2 = users/ + lang/ only, lock released.
- Tools: port/prof1/prof.sh (session), tools/switch/profsum.py, eeprof.py, eeinline.py, port/prof1/sdspace.py.
  WSL ELF copies `/root/prof1_hw4b.elf`, `/root/prof1_nat19b.elf` (1.2 GB each) can be deleted when no longer needed.

## Native packet path 19: typed batch inputs, stream views (agent gow2-nat21, 2026-11-13) - handoff
Details: [vu1.md](vu1.md) "Native packet path 19". The console default is the `CURRENT_DEFAULT:` line at the top.
- Worktree: **own ext worktree `ext/PS2Recomp-nat21`, branch `gow2-nat21`** (from gow2-switch 51cbd17); harness copy
  `/root/g2pk21`, harness pkx21 / pka21 (`port/nat21/sync.sh`). **Merged: gow2-switch fast-forwarded to cf19781**
  (2026-11-13, coordinator's OK; no rebase needed, the base was 51cbd17). No console runs.
- Done (ext gow2-nat21 7cd4df0 step 1, 0fa560d step 2, cf19781 per-loop layouts): `ps2_vu1_pkt_stream.inl` (vertex stream views: sv::Layout per family, sv::Vtx, sv::VtxView bound once per tag)
  and `ps2_vu1_pkt_batch.inl` (sv::BatchIn resolved once per run: tags, vertices, sphere, kick; sv::StreamDesc /
  describe; the stream table + reuse measurement with GOW_VU1PKT_SVSTATS=1). Every tagT-form kernel (lit, skin, skin28,
  ad23, f46, 3ee4, unlit11, texdiv) and the XIO loops (7137, 66bf, fb1e, 541e: K::pass(k, p, in, out)) read / write
  their vertices through the views (K::a / K::store take sv::Vtx); the batch kick through BatchIn. GOW_VU1PKT_TV2 bit 1 (2) "stream" (clear: flat addressing). KCHECK id sview (33), kself
  case sview (27). Hunks in nat19's files kept small (ps2_vu1_pkt.inl: include + BatchIn + 3 svCheck lines + kick + kself
  case; ps2_vu1_pkt_vtx.inl: the kernels' a / store signatures and loads, tagT / unlit11Tag / texDivTag binds, KId sview;
  ps2_vu1_pkt_carry.inl: tv2Mask / tv2On moved to the stream file).
- **API for a GPU consumer (gow2-gpu1)**: per tag, `sv::describe(bi, layout, b3, V, n, StreamDesc out[4])` -> per stream
  {byteOff into the run's VU1 data block, stride bytes (V * 16), count n, kind ST / normal / RGBA / XYZ, lanes read, fixq =
  ITOF fraction bits (ST 12, normal 15, RGBA 0, XYZ 4)}; element j = 4 x 32-bit lanes at byteOff + j * stride, as the
  UNPACK left them (V2-16 / V4-16: int16 sign-extended per lane; V3-8: int8 sign-extended, w the earlier contents;
  V4-8u: 0..255). b3 = the
  tag's vertex base (the loop's vi2 before the prime pass: vertex j's base qword b3 + j * V), V = vi4 (S, or 2 S for
  0x13f8's interleaved tags), n = the tag's NLOOP. Whole batch: `bi.vtxLo()` .. `bi.vtxHi()` (qw), `bi.nTags`, `bi.S`,
  `bi.nVerts`, `bi.sphere()`, `bi.kick()` / `kickBytes()` (the GIF packet as the loops leave it). The data are where the
  UNPACKs left them in the VU1 data block: upload / map that range, no repacking. Carried by VU address (must come from
  the block, not from this run's UNPACKs): the sphere (~38 % of batches), V3 normals' W lane (kicked), the pipelined
  loads one vertex past a tag.
- Exact: step 1: full.sh both with CARRYPOISON (x86 + aarch64): 0 packets / carried qwords differing (plain, KCHECK,
  forced declines), kcheck-bad 0, reccheck 181 / 0, kself 100000 / 0. Step 2: x86 full on 0fa560d the same; x86 full on cf19781
  (plain, KCHECK, forced declines, reccheck, kself; CARRYPOISON): all 0, sview 0 bad; aarch64 full on cf19781: 0 / 0 everywhere, kcheck-bad 0 (sview 10013 / 7348 / 10566 tags), reccheck 181 / 0, kself 0. Planted errors a-d caught (vu1.md).
  Measured: every vertex qword of every typed batch is resent by the run's UNPACKs; carried by address: the sphere
  (~38 %), V3 normals' W lane, the loads past a tag. x86 views on vs off: not slower (vu1.md). No per-run copies.
- Next: the remaining loops on views (wind, XIO 7137 / 66bf / 541e / fb1e, the vertices* loops of the unlit kinds, the
  clip path's cull / strip / output loops, 0x1120 copy); typed output buffers beyond the in-place kick (the outputs are in
  place by the program's design: the kick reads the slot). Tools: `port/nat21/` (quick.sh, full.sh, svstats.sh,
  svdbg.sh, plant.sh a|b|c / plantall.sh, bench.sh, all.sh).

## Vertex work on the GPU (agent gow2-gpu1, 2026-11-13) - handoff
Details: [gpu-vertex.md](gpu-vertex.md) (design, VU1 / GS interface for gow2-gpu2's bulk path, step 1 results). The
console default is the `CURRENT_DEFAULT:` line at the top. No console session was run.
- Worktree: **ext/PS2Recomp-gpu, branch gow2-gpu** (from gow2-switch 51cbd17), commit 6729ada. Not merged.
  `GOW_GPU_VTX=1` (default off; 0 = the CPU path), `GOW_GPU_VTX_AB=1` alternates per 5 s window, `GOW_GPU_VU1_CHECK=1`
  check mode; `[gpu-vtx]` line every 5 s (calls, GPU / CPU vertices, blocks, materialized, dead, skip reasons).
- Done: gpu4's GS side ported cleanly (frontend raw lanes, backend addPosVertex + exact vertex stage, ring mirror;
  deko3d table regenerated, 92 shaders); Skin (39f38df4) on `tv::tagT<Skin>`: vertices 0..n-2 raw + marked, last
  vertex and exit registers on the CPU, markers undone at the end of runKind; **deferred outputs** (a later pc 0x18 run
  on the same buffer and the particle program read the in-place outputs): tracked per output lane through UNPACKs,
  materialized on the CPU before a run that can read them.
- Checked (PC x86 harness pkxgpu): 0 of 67 k GPU vertices differ from the oracle (pktcheck resolve with the model);
  0 differing x / y / z lanes in any packet; only NOP-qword w lanes differ (69 f1 / 410 g2; GS ignores NOP data).
  Not done: aarch64 harness run, Switch build, console check / A/B.
- Finding: ~37 % of the GPU vertices get materialized later (pc 0x18 second pass), so the estimated worker gain of
  Skin alone is **~0.4-0.6 ms per frame** (as gpu4). Next: (1) make the pc 0x18 run's vertices GPU vertices too (re-mark
  the deferred block instead of materializing), (2) Switch build (`port/nat20/build_sw.sh` pattern with own copies)
  + console A/B, (3) Lit / Skin28 / Ad23 the same way (their Setup -> block layouts, model functions), (4) the
  missed NOP w lanes. After nat21's merge `skinGpu` / `materializeOne` must use `sv::Vtx` (K::a / store signatures).
- Disk: WSL /root/g2pkgpu + /root/vu1h/{rt,obj}_pkxgpu + pktcheck_pkxgpu (harness, kept for the next agent); no
  Switch ELFs made.

## Texts, languages, controls (agent gow2-ui1, 2026-11-13) - handoff
Details: [texts.md](texts.md).
- **Languages**: the USA disc is English only, no other GoW II disc exists here; the runtime already follows the
  console language and falls back to `en_en_nx` (English) for every language. Italian etc. need a PAL GoW II dump
  (SCES-54206) from the user; then per-language overlays the same way (texts.md).
- **Texts**: all on-screen text is one UTF-8 table (R_PERMA `MSGS_TXT`). `tools/texts/gow2_texts.py` rewords 30 save /
  controller messages + 6 control lines (no memory card / slot / DUALSHOCK / port 1 / Start-Select: "save data",
  + / - Button), same line counts, same record size; `make_overlay.py` applies it to `R_PERMA_nx.WAD`.
  `check`: 0 PS2 lines left (59 before). New overlay: `port/switch/out/lang_nx_texts1/` (R_PERMA_nx.WAD md5
  5edcf418...; the other 3 files byte-equal to `lang_nx/`).
- **PC verified** (`tools/texts/run_pc.sh`, shots `port/texts/shots/`, not in git): Load empty, Load slot 1,
  overwrite save, create save data on a new store, Options / Controller Display.
- **Console** (2026-11-13, default update_nat19b untouched, both runs ACCEPT ok): language fallback logged (system it
  -> en_en_nx), overlay read, Load + loading + save prompt + Options / Controller Display seen; new lang files kept
  (LANG_OVERLAY line at the top). Save screens after the prompt seen on the PC only (shots ran out; script now 60).
- **Open** (agent stopped 2026-11-13 by the coordinator): (1) console re-run of phase "1" only
  (`CARD_SRC=port/hw/card_console.mcd KEEP_LANG=1 port/texts/console_texts.sh port/switch/out/lang_nx_texts1 <out> 1`,
  from the GoW1 repo root, ~10 min, ask main) to see the save screens up to Save Complete on the console; (2) the
  Options "Controller Display" picture is still the PS2 pad (FLP meshes: new artwork + moved leader lines);
  (3) translations need a PAL GoW II dump (SCES-54206) from the user (texts.md); (4) the + / - tutorial lines were
  checked as text only. Note: console_texts.sh's FTP error lines can print the console address: filter them.

## Vertex work on the GPU, step 1b + console A/B (agent gow2-gpu2, 2026-11-13) - handoff, STOPPED
Details: [gpu-vertex.md](gpu-vertex.md) sections 6-7. The console default is the `CURRENT_DEFAULT:` line at the top.
- Worktree **ext/PS2Recomp-gpu, branch gow2-gpu**, rebased on gow2-switch cf19781 (nat21's stream views: the Skin GPU
  code uses `sv::Vtx::flat`): 5655a0b (gpu1's step 1), 4c6cb5d (slot window + `Skin::alphaW`), 73b02f6 (Track +
  bitmap bookkeeping, GOW_GPU_VTX_TIME). Not merged; default off (GOW_GPU_VTX=0 is the CPU path).
- Exact: pktcheck x86 0 GPU vertices mismatching, 0 x / y / z lanes, w-only NOP lanes 3 / 28 (was 69 / 410); console
  check run 0 mismatching. Materialized 37 % -> 26 % (86 % of those RGBA.w only, full 4 %).
- **Console A/B (update_gpu2a = 4c6cb5d, fight, handheld, default clocks): VTX=1 loses 6 fps** (38.1 -> 32.1 avg of two
  pairs), GSWorker +5.0 ms/f (vu +3.8, vif +1.2), GPU +2.3 ms/f, GSThread +0.5. Cause: the deferred-output
  bookkeeping costs more than Skin's arithmetic. 73b02f6 cuts the bookkeeping (bitmap) but the x86 bench
  (tools/vu1/pkt/gpubench.cpp) is still net negative (14.3 -> 15.9 ms per 6000 runs). Stopped per the coordinator rule;
  73b02f6 not measured on the console. Lit / Skin28 / Ad23 / colDiv not started.
- Running table (fight, ms/f): GSWorker saved -5.0 (i.e. +5.0 cost), GPU added +2.3.
- Tools: port/gpu2/ (build_sw.sh, bench.sh, gb.sh, dbg.sh / t.sh / w.sh harness probes). Console logs port/gpu2/con1
  (not in git). WSL: /root/src-gpu2 + /root/gpu2-switch-build (5.5 GB, private build copy), /root/g2sw/inputs-gpu2,
  harness /root/g2pkgpu + /root/vu1h/*_pkxgpu (ELF deleted; update in port/switch/out/update_gpu2a).

## Native packet path 20: strip clip test + second pass on the run's values, output loops on views (agent gow2-nat22, 2026-11-13) - handoff
Details: [vu1.md](vu1.md) "Native packet path 20". The console default is the `CURRENT_DEFAULT:` line at the top.
- Worktree: **ext/PS2Recomp-nat19, branch `gow2-nat22`** (from gow2-switch 554bdd3; branch gow2-nat19 left at 554bdd3);
  harness copy `/root/g2pk22`, harness pkx22 / pka22 (`port/nat22/sync.sh`). **Not merged** into gow2-switch (merge-only:
  ask main). No console runs.
- Done (ext gow2-nat22 e7459a9, 9c6679b, 39da392, a8c7e56, dfdb115): step 3b finished. The strip clip test (0x12b0 .. 0x12f8: stripHead, the
  0x1728 loop, the polygon clipper + 0x1540, stripOutSet, the output pass unlit11Tag / outTag) runs on the run's SetA
  (TV bit 34 "rstrip", KCHECK oracle = the Op flow before on registers built from the values); the clipper's second pass
  on SetA (TV bit 35 "rpass2"; Cont carries a SetA: no putPro for the second pass). Shipped flow on vif_f1 / g1 / g2: 0
  putA / getA / putPro / put1120 calls (temporary counter; TV 34 / 35 clear: putA = the strip runs). The register forms
  stay as oracles, the A / B form and the exact fallbacks of declined forms (none in the recordings). Views: outTag (0x2250 /
  0x21f8 / 0x2438) on sv::VtxView (per-loop kLayout; sv::Vtx::isw); windTag on views measured slower (+30 % on kinds 13 /
  14), back on VU addresses. The run-local register file's itop = the run's ITOP (the first pass's polygon clipper read
  0 before; same packets on the recordings).
- Exact: full.sh both (CARRYPOISON) on ext 39da392 and dfdb115: 0 packets / carried qwords differing (plain, KCHECK,
  forced declines), reccheck 181 / 0, kself 100000 / 0 (new case rstrip, sview + wind kinds), kcheck-bad 0 on every id
  both arches. Planted errors: 4 caught (KCHECK rstrip / rpass2, plain pktcheck), 2 dead ones replaced (vu1.md).
- Speed (x86 only; host load drifted, time A / B in the noise): user instructions +1.1 / +0.2 / +1.3 % (f1 / g1 / g2,
  whole pkbench process) vs 554bdd3, but the new named strip flow is cheaper than the register flow in the same build
  (TV 34 / 35 off) and the extra stays with views off: decoder code generation. Needs the console A / B (TV 34 / 35).
- Next: the cull loop, the strip test loop / polygon clipper (VU-memory vertex list / output buffer), the 0x15d0 copy pass,
  the particle program on views where it fits; merge
  gow2-nat22 into gow2-switch (coordinator) and a console A / B with TV bits 34 / 35. Tools: `port/nat22/` (chk.sh, full.sh,
  plant*.sh, ab.sh / tvab.sh / kinds.sh / kinds2.sh (time), icount.sh / icount2.sh (perf instruction counts),
  syms.sh, itop.sh).

## Merge gow2-nat22, new default update_nat23b, TV 34 / 35 console A/B (agent gow2-nat23, 2026-11-13) - handoff
Details: [vu1.md](vu1.md) "Native packet path 20" (console A/B added). The console default is the `CURRENT_DEFAULT:` line at the top.
- Merge: gow2-nat22 (e7459a9..dfdb115) into **gow2-switch c748157** (no conflicts: VU1 files vs iopn21's IOP files). main then
  merged iopn21's stall fix: **e5e488d**. Worktree ext/PS2Recomp-nat19 now on branch `gow2-nat23` (= c748157, nothing new
  committed; rebase on gow2-switch, now 7f0af12 from iopn23, before more work).
- **New console default update_nat23b** (`port/switch/out/update_nat23b/`, main md5 4f7af361e56fd6888bd68728208f37ab) =
  gow2-switch e5e488d (contains 51cbd17), built with `port/nat23/build_sw.sh` (overrides diffed into /root/g2sw/inputs-nat23).
  Installed with md5 read-back (main + npdm); switch/gow2 left with logs, users, lang. update_nat23 (c748157, md5 cd13f03b...)
  only ran in con1.
- Check (handheld, FTP, logs port/nat23/con1-con8, not in git): `ACCEPT ok` in every test run; intro movie 3758 pictures,
  ended=1, missing_audible=0 in all windows; **989 ERROR 55 / OUT OF DATA: 0 in all 17 runs** (con1-con8); 1b's save into
  slot 2 Save Complete (17 -> 19 -> 20 -> 11, con2 / con3); Load slot 2 (run2) and the migrated card's slot 1 (run3) ->
  gameplay. (con2's phase "1" ran after 1b: slot 2 was taken, Overwrite defaults to No: no save there; run phase 1 before 1b.)
- Paired fight fps (fightsum.py, default Pb / candidate 1b): con2 38.9 / 30.1 (1b: 2277 runs per frame, VU 11.85 us per run: the
  outlier kind nat19 also saw), con3 35.3 / 37.1, con8 40.8 / 37.9. VU us per run Pb 10.13 / 10.53 / 10.53, 1b 11.85 / 10.36 /
  10.37 (A/B runs 10.12-10.96): no build-dependent difference beyond the spread.
- **TV 34 / 35 A/B** (1b, EXTRA_ENV `GOW_VU1PKT_TV=0xFFFFFFF3FFFFFFFF` = register strip flow): cleared con4 36.1 / con6 37.7 fps
  (VU 10.96 / 10.76 us per run), set con5 35.9 / con7 39.0 (10.53 / 10.12). The named strip / second-pass forms are not slower on
  the A57 (VU ~0.5 us per run faster): shipped as they are (bits set = default).
- Harness fixes (port/hw/console_hw.sh, now in git): restore() exits (a TERM used to restore and then go on with the next phases
  without the lock: two scripts drove the console once, recovered: default read back, SD clean); a test store counts as removed
  only on a listing that worked (`STORE NOT VERIFIED GONE` otherwise). `port/nat23/runcon.sh` forces TRANSFER=ftp (a flaky FTP
  check had picked MTP) and uses the card copy `port/hw/con1/hw_test.mcd` (`port/hw/card_console.mcd` has slot 2 taken: the pad
  script stops at "Overwrite?" No, ~57 fps menu, no fight). Sequence: `port/nat23/seq.sh`; summary `port/nat23/sum.sh`.
- Step 4 (loops onto stream views), first look: the 0x15d0 copy pass (tclip::noDiv) runs 0 / 16 / 0 times in vif_f1 / g1 / g2
  (KCHECK nodiv): not worth a view form (written, exact, reverted). The cull loop has 2 VU-address loads + the ISW per vertex
  against ~40 arithmetic ops: little to win. Not done: strip test loop / polygon clipper, 0x1120, particle program.
- Tools: port/nat23/ (build_sw.sh, runcon.sh, seq.sh, sum.sh; harness copies of nat22's scripts on /root/g2pk23, pkx23 / pka23:
  sync.sh, chk.sh, full.sh, quick.sh, icount*.sh, tvab.sh, ...). pkbench_pkx23base = c748157.

## VU1 optimization 1: exact redos removed (agent gow2-nat24, 2026-11-13) - handoff
Details: [vu1.md](vu1.md) "Optimization 1". The console default is the `CURRENT_DEFAULT:` line at the top.
- Worktree: **ext/PS2Recomp-nat24, branch `gow2-nat24`**, rebased onto **e5e488d** (the default's source; coordinator: 7f0af12's
  IOP pieces cost ~2.2 fps, a separate agent bisects them). The 7f0af12-based state is kept as branch `gow2-nat24-on7f0`.
  Harness copy `/root/g2pk24`, harness pkx24 / pka24 (`port/nat24/sync.sh`). Not merged yet.
- Done (ext f40c3a0, ca6ea3c on e5e488d; VU1 files identical to 645f6a4 / 69c95d1): skin28's p7 w lane exact in scalar
  (vu1n::madd1), masked fast ops (maddM / msubM / mulM) in unlit11Tag, verticesColDiv on FastOpsF / FastOps per vertex.
  x86 typed time -8 % (f1), -13.5 % (g1), -3 % (g2).
- Exact: full.sh both (CARRYPOISON): pktcheck / KCHECK / FORCE_DECLINE 0 packets / carried qwords differing on f1 / g1 / g2,
  x86 + aarch64; reccheck 181 lines; kself 100000 / 0; kcheck-bad 0. Planted error in the verticesColDiv fast path caught (116
  packets); planted errors in the skin28 w lane (madd1 / maddExact1) are NOT caught: vf2.w is dead (registers carry nothing
  across runs; no store reads it), so its exactness is unobservable.
- Switch build **update_nat24b** (gow2-nat24 ca6ea3c, main md5 3ff0158bef70a3ba10331be9a659275a, port/nat24/build_sw.sh with
  BRANCH=gow2-nat24). update_nat24a (on 7f0af12) deleted unrun (its first console run was stopped in Pb's set-up after the
  coordinator's note; restore ran, switch/gow2 left with logs, users, lang).
- Console (handheld, FTP; logs port/nat24/con1-con4, not in git): **new console default update_nat24b** (see the
  CURRENT_DEFAULT line). ACCEPT ok in every test run; intro movie 3758 pictures, ended=1, missing_audible=0; 989 ERROR 55 /
  OUT OF DATA 0 in all runs; 1b's debug save written into the card copy's store (data01.bin), run2 Load slot 2 and run3 (migrated
  card) Load slot 1 -> gameplay (shots). Paired fights Pb / 1b (alternated): 39.8 / 38.8, 39.5 / 38.7, 35.7 / 40.5, 40.0 / 41.5
  (avg 38.75 / 39.9), VU us per run avg 10.72 / 10.31. Merged into **gow2-switch dd287f3** (on 7f0af12: gow2-switch still carries
  iopn23's IOP regression; the default is built from gow2-nat24, not from gow2-switch).
- Installed update_nat24b (console_hw.sh restore, md5 read back 3ff0158b...; switch/gow2 = logs, users, lang). Coordinator
  (2026-11-13): 7f0af12's IOP "regression" was fight-content noise (iopn24); iopn24 fast-forwards gow2-switch to 8ce6ada (contains
  dd287f3) and installs update_iopn24b as the default. Next VU1 work: rebase on 8ce6ada; primary perf metric
  tools/switch/gpvu.sh (gameplay VU us per run, t 35-60 s) with alternated fight pairs.
- Next: the remaining VU1 cost is real compute (Lit / Skin / cull strip FastOpsF already); per-run set-up (pro / pathA /
  tset::tagT ~9 % x86) and the particle program (tpart: per-op maddcM / clampv, ~1.3 ms/f on the console) are the next levers,
  then the VIF unpack path (b) / chains by reference (c).
- Tools: port/nat24/ (abk.sh, qa.sh, hot3.sh, kinds.sh, run1.sh, mx.sh, callers.sh (dwarf call graphs: did not work here),
  sync / quick / full / chk / build_sw / runcon copies of nat23's, seq.sh).

## VIF walker, CL > WL = 1 unpack, direct MSCAL; new default update_nat25d (agent gow2-nat25, 2026-11-13) - handoff
Details: [vu1.md](vu1.md) "Optimization 2". The console default is the `CURRENT_DEFAULT:` line at the top of this file.
- Worktree **ext/PS2Recomp-nat25, branch `gow2-nat25`** on gow2-switch 8ce6ada (iopn24b's source) + lang2's 1fdfbdb (RU
  line, cherry-picked as 75041f8). Harness copy `/root/g2pk25`, harness pkx25 / pka25 (`port/nat25/sync.sh`). **Not merged
  into gow2-switch** (merge-only branch: waits for the coordinator; VU1 / VIF files: ps2_vu1_pkt.inl,
  ps2_vif1_interpreter.cpp, ps2_memory.cpp (stream wait), ps2_perf.h, ps2_vu1_native.h (PS2_LIKELY)).
- ext 2577ffc VIF walker (`vu1pkt::walk`, `GOW_VIF_WALK=0` off) + `[gsw-split] stream_wait_ms`; 15dbacf unpackFastT CL > WL = 1
  form; e89324c MSCAL on the worker straight to vu1pktGameRun (`GOW_VIF_DIRECTRUN=0` off); 9fd525a `__builtin_expect` ->
  PS2_LIKELY in ps2_vu1_native.h (MSVC PC builds).
- Exact: full.sh both CARRYPOISON on 2577ffc, 15dbacf and 75041f8, x86 + aarch64 (0 packets / carried qwords differing in plain /
  KCHECK / FORCE_DECLINE, reccheck 181 lines, kself 100000 / 0). Planted errors caught (walker USN, CL > WL = 1 stride).
- Console (handheld, FTP, logs port/nat25/b1, d1-d3, not in git): update_nat25b pair b1; **update_nat25d** (75041f8, main md5
  f05d67e307eaf7215ad53129ac54ee7e) full check passed: ACCEPT ok in every test run, intro movie 3758 / ended=1, missing_audible
  0, 0 989 ERROR 55 / OUT OF DATA in all 10 runs, save 17 -> 19 -> 20 -> 11, Load slot 2 (run2) and the migrated card (run3) ->
  gameplay 11, Italian console language with the new LANG_OVERLAY files. vs update_iopn24b (3 pairs, ABBA): VIF 1.66 / 2.39 us
  per run, gameplay worker 16.85 / 17.72 ms/f (-5 %), fight worker per run -8 %, fight fps 38.6 / 38.9 avg (heavier content
  for the candidate in 2 of 3). **Installed as default** (CURRENT_DEFAULT committed first; md5 read back; switch/gow2 = logs,
  users, lang; lock released).
- (c) chains by reference and (d) a second core: analysed, not built (vu1.md "Optimization 2": no worker gain / runs depend on
  earlier runs' VU memory; core 3 holds GSStage + ChainCopy).
- **Next**: the worker is now ~90 % VU1 (vu ~9.5 us per run in gameplay); the levers are the kernels and the per-tag set-up
  (tset::tagT / pathA / pro ~3 ms/f in fights), the Lit prime pass, then the particle program (per-op exact: a FastOps form
  needs an undo per element). Merge gow2-nat25 into gow2-switch after the coordinator's OK.
- Tools: tools/switch/gpvu.sh (VIF us / run, worker ms/f, stream wait; gameplay + fight segments); port/nat25/ (sync, quick,
  full, step1 / step2, build_sw (BRANCH default gow2-nat25), runcon (UPD required), seqa.sh "<name>:<phases>[:<env>]" ...).

## PAL movie pictures with text (agent gow2-lang4, 2026-11-15) - handoff
Details: [lang-audio.md](lang-audio.md) "Movie pictures with text". User asked to play the PAL video where the
picture has translated text. Result: **no movie has translated text** on the PAL disc (one picture stream per movie,
no subtitle stream; all 43 movies compared frame by frame with tools/lang_audio/movie_frames.py, port/lang4/scan.tsv,
frames port/lang4/frames/ gitignored). The only text is BONUSCREDITS, English on both. Nothing to change: no runtime
change, no build, no console run, overlay untouched (LANG_OVERLAY as gow2-lang3).

## Dubbed voices and movies from the PAL disc (agent gow2-lang3, 2026-11-15) - handoff
Details: [lang-audio.md](lang-audio.md).
- PAL disc: per language VA1-VA5 / VP1-VP5 next to 167 VAG + 3 VPK (Italian = 3), and six sound tracks in 31 of the 43
  PSS (same length and alignment as the USA track; USA video kept, 30 fps pacing unchanged). Nothing else is
  localized on the PAL disc (level WADs / other VPKs language-free), so all dubbed speech is covered; 12 movies have no
  speech; the PSW (16:9) files are not played by the game.
- Overlay (`make_overlay.py --eu disc_eu --movie-langs it,fr,de,es`, port/switch/out/lang_eu3/, 659 MB): per language
  `VOICE_<l>_nx.bin` + TOC repoint (no runtime change), `<l>_mov/*.dub` GOWDUB2 movie dubs (it fr de es; Russian keeps
  English movies). **Installed** (LANG_OVERLAY line, 9bbdfb2), md5 read-back port/lang3/con2.
- Runtime: ext **gow2-lang3 3c113e2** (disc_source.cpp GOWDUB2), merged into **gow2-switch 3c113e2** (fast-forward,
  coordinator's OK); update_lang3a (main 6bbbf901...) = that head with the default's inputs. Console check con1:
  Italian intro movie + voices, English via GOW_TEXT=en, 0 989 ERROR / OUT OF DATA, missing_audible 0.
- **New default update_lang3b** (gow2-switch 336e648 = iopn38 + 3c113e2, inputs-iop, main 25f8b175...): full handheld
  check chk2 `U P M 1 2 3 1b Pb` vs update_iopn38a: ACCEPT ok x5, irx_reached=0, 0 989 ERROR / OUT OF DATA / MISSING
  FILE, missing_audible 0, Italian intro movie ended=1, fight 1b 43.6 vs Pb 44.5 fps; CURRENT_DEFAULT committed
  (e9cbb4d), installed, md5 read-back ok. SD switch/gow2: users, lang, logs. update_lang3a (lang3 on 71ed310) dropped.
- Scripts: port/lang3/ (build_sw.sh private build lang3, console_lang3.sh, lang_verify.sh); tools/lang_audio/.
  WSL private copies /root/src-lang3 + /root/lang3-switch-build (15 GB) can go once nobody needs them.

## European languages from the PAL disc (agent gow2-lang2, 2026-11-13) - handoff
Details: [texts.md](texts.md) "Languages" and "European languages: checks", [disc.md](disc.md) SCES-54206.
- PAL disc: zip CRC verified, ISO in `iso/` (SHA1 26d7bdfb...), files in `disc_eu/` (gitignored); the zip moved to
  `D:\Claude Archive\GoW-Archive\gamedata\gow2-regions\` (byte compare before deleting).
- `tools/texts/gow2_langs.py` + `make_overlay.py --eu disc_eu`: fr de it es ru overlays on the USA R_PERMA (European
  message table by id, Switch wording in each language, `check`: 0 PS2 words, no missing glyph) and, for Russian, the
  European Cyrillic font + glyph meshes + atlas transplanted into R_PERMA / R_SHELLA. English files byte-identical.
- Verified on PC (all five) and on the console (Italian by system language, French / Russian by GOW_TEXT); full
  handheld check passed with the overlay installed (fight 40.7 fps). **Installed**: LANG_OVERLAY line (dc8fe54).
- Russian consoles still get English: the runtime needs `case SetLanguage_RU` -> "ru" (ext branch **gow2-lang2
  1fdfbdb** on ca6ea3c, worktree ext/PS2Recomp-lang2, not built, not merged; one line). Merge it into the next default
  build (coordinator: gow2-switch is merge-only). Until then GOW_TEXT=ru in env.txt shows Russian.
- Not done / open: dubbed voices (`.VA1`-`.VA5`) and European movies (voices stay English); the Controller Display
  PS2 pad artwork (not cheap: new FLP meshes); "* Not A Save Point *" / dates come from the executable (English).
  console_hw.sh's run1 / run2 pad scripts assume an empty slot 2 on hw_test.mcd (it has slots 1-2 used).
- Scripts: `port/texts/console_langs.sh` (lang overlay console check; phases L / 1 / 2 / 2<l>; run from the GoW1 repo
  root, pipe the output through an IP filter), `tools/texts/run_pc.sh` NXLANG=<l>.

## Merge gow2-nat25, per-thread re-profile, next limiter (agent gow2-nat26, 2026-11-13) - handoff
- Merge (coordinator's OK): gow2-nat25 (2577ffc, 15dbacf, e89324c, 9fd525a, 75041f8) into **gow2-switch acb000b** (was
  8ce6ada, nothing else since; no conflicts; tree = 75041f8 = update_nat25d's source). Worktree **ext/PS2Recomp-nat26,
  branch `gow2-nat26`** from acb000b.
- Re-profile (profile.md section 8, logs port/nat26/p1, not in git): fights are still **GSWorker-bound** (95 % busy, 12.2 us
  per VU run; GameThread 21.2 ms/f next, GSThread 18.7, GPU 15.1 at 307 MHz); nat24 / nat25's -5..8 % per run hid in the
  fight's content spread. Set-up groups (scaleRows4V / lightRows3V / secondMatrixV) = ~70 % of tset::tagT and ~45 % of pathA.
- ext gow2-na- Set-up group memo (ext gow2-nat26 0ca167b, vu1.md "Optimization 3"): exact (full.sh both, planted error caught) but
  **slower on the console** (update_nat26a, pair a1 `1b Pb`: gameplay VU 10.17 vs 9.46 us per run, fight 11.52 vs 10.18; on
  the Switch `thread_local` is an out-of-line `__aarch64_read_tp` call, spilling the NEON registers). **Reverted** (dc4057e):
  branch gow2-nat26 = acb000b's tree; nothing to merge, no new default (CURRENT_DEFAULT unchanged: update_nat25d).
- Console: two sessions (p1 profiling, a1 pair; a2 dropped after a1's numbers), default read back (md5 f05d67e3...) after
  each, SD switch/gow2 left with users / lang only (p1's restore had left a log.txt: deleted), lock released.
  update_nat26a and its ELF deleted. `/root/prof26_nat25d.elf` (1.2 GB, the default's ELF for symlines.py) can go when the
  default changes.
- **Next** (fresh agent): the worker's cost is spread over well-formed kernels (profile.md section 8); no single cheap lever
  left there. Candidates: (1) the kernels' per-FMAC overflow tracking (FastOpsF: mul + add + and + max per FMAC; a bound on
  whole chains instead of per op would halve the NEON ops of Skin / Lit / cull, needs a proof per kernel); (2) the 1.4 ms/f
  memmove on the worker (kick copies of the batch from VU memory into the stage's buffer: write the outputs straight into
  the packet where the carried state allows); (3) GameThread (next limiter at ~47 fps: memmove 1.6, dispatch 1.1, allocator
  ~1.3 incl. lock waits) and, for gameplay, the EE <-> worker dependency chain (no thread is saturated there).
- Tools: port/nat26/ (prof.sh / runprof.sh (profiling session, card copy hw_test.mcd), symlines.py / sl.sh (samples of one
  function by source line), dis.sh / tp.sh (disassembly summary, TLS calls), bench.sh / ab.sh / ab3.sh (pkbench A/B),
  sync / quick / full / chk / build_sw / runcon / seqa / sum copies of nat25's).

## IOP: 989 ERROR 54 / 55 at the New Game load explained and fixed (agent gow2-iopn26, 2026-11-13) - handoff
Details: [iop-native.md](iop-native.md) "`989 ERROR 54` / `55` at the New Game load". The console default is the
`CURRENT_DEFAULT:` line at the top of this file (unchanged; no console run this session).
- **Cause: a native-code ordering bug in 989snd's Engine, older than iopn25** (not its module starts / RPC threads, not
  the CD path; iopn25's "CD errors 7" was a misread label: the `[smpd] reader` line prints each value before its name,
  that number is the stream callbacks). The Engine queues its LIBSD writes (`out.sd`, applied after the call) but reads
  NAX / ENVX at once. A tick running two sub-ticks (the tick before found 989snd's lock busy) just as a new stream's
  voices are keyed on: sub-tick 1 queues the KON, sub-tick 2's channel step reads the old voice position -> stale half /
  position -> error 0x36 (`989 ERROR 54`) or 0x37 (`55`), the stream stops and restarts (the extra IRX iteration).
- **Fix (ext gow2-iop f07efef .. 0f390a8, not merged)**: `Engine::keyedOnHere` (iop_native_snd989_set.cpp): NAX / ENVX of a
  voice keyed on by a KON queued in the same call = the sound engine's values right after key-on (NAX (SSA & ~7) | 1,
  ENVX 0), what the IRX code reads. `GOW_SND_KON_OVERLAY=0` = old (diagnostic). Test switch `GOW_SND_TEST_SUBTICK2=1`
  forces the double sub-tick: overlay off 4 / 4 runs with `54 84010003` + `55 84000003` .., overlay on 0 / 4.
- Soak (port/iopn26/final.sh, binary b10 = 0f390a8, 3 parallel x 150 s): **30 runs, 0 989 ERROR / OUT OF DATA,
  interpreted=0, missing_audible=0, preempted_off=0**; q8_3 hit the double sub-tick naturally (detector fired) and played
  on. Earlier soaks of this session: b6 (54c0737 + timer catch-up) 4 / 73 runs with errors, all with this signature.
- Also found, not changed: the EE's synchronous 989snd RPC calls (0x1878, outside the IOP scheduler) make timrman
  drop 4-6 ticks 7 times at the load; `GOW_IOP_TIMER_CATCHUP=1` (opt-in) catches the periods up. New diagnostics
  (`PS2X_IOP_NATIVE_STATS` / `GOW_SND_EVLOG`): fill-thread IRX iteration reasons, refill suppressions, tick gaps, long
  native calls, K / k / V / D / A events, `GOW_SND_EVDUMP_AT`.
- **Waits for the coordinator**: merge gow2-iop (IOP files only: ps2xIOP/src, i.e. iopn25's 54c0737/79f79e9 + these)
  into gow2-switch, then a Switch build containing nat25d's 75041f8 and the console check (handheld; full check per the
  rule) before any new default.
- **Next (fresh agent)**, the boot list unchanged from iopn25: cmd 0x00 init 0x72a8; 989snd glue 0x1410 -> 0x250 around
  SMPD's boot call; cmds 0x3b / 0x3e / 0x3c; the fill-done thread's boot IRX iterations (now known: 2 at boot + 2 at
  the New Game load = VPK headers (word 0x56504b20 "VPK "), the native header path serves only "VAGp"); loader server
  0x1964; then the coverage run, IRX unload, HLE / run loop / clock removal (keep the interrupts-off invariant and
  either serve the EE's RPC calls in the server thread or keep timer periods).
- Scripts / logs (not in git): port/iopn26/ (pcbuild.sh, run1.sh, soak.sh (3 parallel, BIN / EXTRA / AFF), sum.sh,
  final.sh, keep/ = the error dumps e2_2 / e5_1 / e6_2, a reference dump, the forced-test logs, q8_3's natural hit);
  binary port/iopn26/b10 (= 0f390a8).

## IOP: merge of iopn25/26 into gow2-switch, update_iopn27, cmd 0x00 native (agent gow2-iopn27, 2026-11-13) - handoff
The console default is the `CURRENT_DEFAULT:` line at the top of this file.
- **Merged** (coordinator-approved): gow2-iop 0f390a8 (iopn25's 54c0737 / 79f79e9 + iopn26's ERROR 54 fix) into
  gow2-switch = **ddc5ccd** (on acb000b, which has nat25's 75041f8). Only ps2xIOP files changed (CMakeLists + src, 12
  files); gow2-iop fast-forwarded to ddc5ccd.
- **update_iopn27** (ddc5ccd, tools/switch/build_iop_sw.sh, inputs-iop = inputs-nat25 incl. overrides md5; main md5
  a5a82102142f481690eb4d0b7390bfa8). Console, handheld, FTP (logs port/iopn27/r1, p1, p2, not in git): r1 "U M 1 2 3":
  ACCEPT ok in all, movie served 3758 / ended=1, missing_audible 0, save in run1, Load slot 2 (run2) and the migrated
  card (run3) -> gameplay; 0 989 ERROR 54 / 55 / OUT OF DATA in every kept run (r1 4, p1 2, p2 2; console_hw.sh
  reuses the run dir per phase, so "Pb 1b 1b Pb" keeps only the last two). Pairs vs update_nat25d: p1 (1b, Pb) fight
  36.2 / 39.4 fps (runs/f 2106 / 1913), p2 (Pb, 1b) 41.5 / 37.3 (1878 / 1972); content-matched gameplay VU us/run
  9.42 / 9.51 vs 9.46 / 9.47, worker 16.89 / 16.65 vs 16.51 / 16.76 ms/f: equal (the IOP code is not on the worker).
  **Installed as default**: CURRENT_DEFAULT committed first (afb15a9); the console was then held by gow2-nat27, whose
  restore installed it (port/nat27/a2.log: readback md5 a5a82102... = default). nat27's pairs after 20:50 ran against it.
- **cmd 0x00 (the init 0x72a8) native** (ext gow2-iop 86ea6d7 .. c6b611c, NOT merged; stub line since=86ea6d7):
  [iop-native.md](iop-native.md) "989snd's cmd 0x00 init". Check (PC, b2 = c6b611c): `PS2X_IOP_CMD0_DUMP` native vs
  IRX: IOP RAM equal except 35 dead stack bytes, IOP cycles 20627 = 20627; effcheck.py (e1n / e1i, 90 s) ok; soak
  (port/iopn27/soak.sh, b1 = 3d4ecfe, which differs from c6b611c only by 2 cycles of the init) 30 runs x 150 s:
  0 989 ERROR / OUT OF DATA, interpreted=0, preempted_off 0; s7_2 / s7_3 missing_audible 12 / 780 at t=105-110 s with
  fps 36-40 (a host stall in that round: other agents' builds; not boot code). **Waits for the user's OK to merge.**
- **Next (fresh agent)**, the boot list: 989snd glue 0x1410 -> 0x250 around SMPD's boot call; cmds 0x3b / 0x3e / 0x3c;
  the fill-done thread's boot IRX iterations (VPK headers); loader server 0x1964; the coverage run (0 compiled IRX);
  IRX unload, HLE / run loop / clock removal (interrupts-off invariant; GOW_IOP_TIMER_CATCHUP note in iopn26).
  The cmd 0x00 pattern (direct imports + Engine pieces applied at once, LIBSD cycles added) fits 0x3b / 0x3e / 0x3c.
- Scripts (not in git): port/iopn27/ (pcbuild.sh, run1.sh, soak.sh, sum.sh = iopn26's; runcon.sh / csum.sh = nat25's
  console wrappers), binaries b1 / b2.

## VU1 worker: bound proofs instead of per-result tracking, Q four at a time (agent gow2-nat27, 2026-11-13) - handoff
Details: [vu1.md](vu1.md) "Optimization 4". Worktree **ext/PS2Recomp-nat27, branch `gow2-nat27`** from gow2-switch
**ddc5ccd** (= update_iopn27's source; the coordinator switched CURRENT_DEFAULT to update_iopn27 at ~20:50, during
this session). Commits 2fa190c, 4e31be3, c20327b, 2e70ef4, 22cfe81, 0708b45 (= update_nat27c); b2987aa (split Q) and 6d1d214 (zva
  batch kick) reverted by 648ea16 (branch head, tree = 0708b45). **Not merged into gow2-switch** (merge-only: needs the
  coordinator's OK; my files: ps2xRuntime/src/lib/vu/ps2_vu1_{nat_lit,pkt,pkt_vtx,pkt_setup,hle}.inl).
- **TLS (brief step 1): not a cost.** `thread_local` on the Switch is a `bl __aarch64_read_tp` (3 instructions) that GCC
  treats as clobbering x0 / x30 only (no NEON spills; nat26's diagnosis was wrong); the shipped kernels have none and
  `__aarch64_read_tp` is 0.18 % of GSWorker's fight samples. Nothing changed for it.
- **Worker changes** (all exact; full.sh both CARRYPOISON 22 / 22 ok on every commit, reccheck 181, kself 100000 / 0,
  `kself <n> <seed> bound` 0 on x86 + aarch64, planted errors caught): x::BoundOps (FastOpsF without the per-result
  overflow tracking where a written bound proof holds: Lit / Skin / ad23 / f46 tags, verticesColDiv, the set-up groups);
  cull strip's pass-invariant / redundant bound tests out of the loop; per-tag set-up tests as one reduction
  (bigOrZeroAll / withinAll); Q of four vertices in one vector division (d3::vertices, ColDiv, Lit / Skin split around
  Q in d3::vertices / ColDiv; the Lit / Skin split was reverted: twice the code, 2.5x the NEON spills, slower).
- Console (handheld, FTP, gpvu.sh; logs port/nat27/a1 a2 e1 e2 f1, not in git): update_nat27c (0708b45) vs the default of the moment,
  gameplay VU us per run (content-matched): a1 `1b Pb` 8.861 / 9.480 (Pb = update_nat25d), a2 `Pb 1b` 8.874 / 9.520, f1
  `Pb 1b` 8.849 / 9.507 (Pb = update_iopn27): **-6.5 .. -6.9 %**; fight fps 38.7 / 36.7, 39.5 / 38.3, 40.3 / 42.4 (runs per
  frame 2208 / 2189, 2303 / 2106, 1841 / 1907); worker per run in a2's fight segment 10.30 us (was 12.19, profile.md
  section 8). update_nat27e (+ split Q + zva) e1: 9.103 / 9.443: slower than nat27c (reverted, ELF / package deleted).
  **Full check f1 `M 1 2 3 Pb 1b`: passed** (ACCEPT ok every run, movie 3758 / ended=1, 0 989 ERROR / OUT OF DATA /
  missing_audible). **New default update_nat27c** (CURRENT_DEFAULT committed first, b199b4f; installed by a restore-only
  session `inst`, readback md5 09ddfba9... = default). SD switch/gow2 left with users / lang only (log.txt / log_prev.txt
  deleted, port/nat27/sdclean.sh); lock released. /root/prof26_nat25d.elf deleted; WSL keeps /root/elf_update_nat27c.elf
  (the default's ELF, for symlines.py).
- Tools: port/nat27/ (sync / quick / full / chk / build_sw (BRANCH gow2-nat27 by default) / runcon / seqa
  ("<name>:<phases>") / sdclean.sh (deletes only switch/gow2/log.txt + log_prev.txt, under the lock) / tp.sh / symlines.py
  copies of nat26's); kself `bound` mode (tools/vu1/pkt/kself.cpp, vu1pktBoundTest).
- **Next**: in fights the worker (94 %), GameThread (88 %, 21.2 ms/f) and GSThread (84 %, 20.3 ms/f) are now close, so 50 fps
  needs all three. Worker: tpart::run (1.25 ms/f, per-op exact particle program), cull strip (clipFast / per-vertex
  view bound), tset::pathA / pro, unpackFastT, the Lit / Skin Q in one vector division only without the code growth
  (e.g. Q via a small per-tag w array computed in a(), not a split b()), the zva batch kick tested alone. GameThread:
  VIF1 chain copy (memmove 1.6 ms/f), dispatch 1.5, malloc / free 1.0 + 0.8 lock waits (contention with GSThread's
  operator new). GSThread: submitKicks / addVertexC / memmove / CLUT. Re-profile first (port/nat27/prof.sh on the new
  default; profile.md section 8's numbers are update_nat25d's).

## Merge gow2-nat27, re-profile on update_nat27c, three-thread fight work (agent gow2-nat28, 2026-11-13) - handoff
- Merge (coordinator's OK): gow2-nat27 (648ea16; files ps2xRuntime/src/lib/vu/ps2_vu1_{nat_lit,pkt,pkt_vtx,pkt_setup,hle}.inl
  only) into **gow2-switch b1a9550** (was a5b99e4 = gow2-iop's iopn27 merge; no conflicts). Worktree **ext/PS2Recomp-nat28,
  branch `gow2-nat28`** from b1a9550. Tools port/nat28/ (copies of nat27's, names nat28; syms_nat27c.txt.gz = the
  default's symbols for eeprof.py).

## IOP: cmd 0x00 merged, cmd 0x68 glue + cmd 0x3c native (agent gow2-iopn28, 2026-11-13) - handoff
The console default is the `CURRENT_DEFAULT:` line at the top of this file.
- **cmd 0x00 soak + merge**: PC soak of c6b611c (port/iopn28/soakab.sh: alternating rounds, 15 runs native + 15 runs
  `GOW_NATIVE_SND_INIT=0`, 150 s, 3 parallel, silent, minimized, no other load): 0 989 ERROR / OUT OF DATA,
  missing_audible 0, interpreted 0, preempted_off 0 in all 30, fps 50-56 in both arms. iopn27's two gaps did not come
  back: host load, not the init. **Merged** gow2-iop c6b611c into gow2-switch = a5b99e4 (IOP files only).
- **cmd 0x68's glue around SMPD's boot + cmd 0x3c native** (ext gow2-iop 196dd91; stub line `989nomid_irx 1044
  snd_cmd3c_stop since=196dd91`): [iop-native.md](iop-native.md) "cmd 0x68's glue around SMPD's boot, cmd 0x3c".
  Checks (PC, b3): IOP cycles native = IRX (0x68 boot 10028, 0x3c 1721), RAM equal except dead stack (0x3c: also
  run-to-run tick variance, same as between two IRX runs), effcheck.py ok (e3i / e3n), soak 30 runs x 150 s (g1..g10):
  0 989 ERROR, missing_audible 0, interpreted 0, preempted_off 0, fps 51-56. New diagnostic `PS2X_IOP_CMD_DUMP`.
  **Merged** into gow2-switch = 29c4089 (on b1a9550 = nat27's merge; IOP files only); gow2-iop fast-forwarded to it.
- port/hw/console_hw.sh: a repeated phase gets its own run dir (runPb, runPb_2, ...) (61cedd9).
- Switch package **update_iopn28** (gow2-switch 29c4089 = nat27's b1a9550 (contains the default's 0708b45) + iopn27/28's
  IOP work; tools/switch/build_iop_sw.sh JOBS=1, all stubs generated; main md5 19c90f112e1d56fd606d65aee329f99e), **built,
  console check NOT run**: the console was held by gow2-nat28 (lock 22:31, still at 22:58). Next agent: when the lock is
  free, port/iopn28/runcon.sh (UPD=update_iopn28) r1 "U M 1 2 3" and p1 "1b Pb Pb 1b" (per-run dirs now), csum.sh /
  fightsum.py / gpvu.sh vs update_nat27c; if clean, new default per rule (CURRENT_DEFAULT committed first).
- **Next** (boot list): cmd 0x3b (0xffc -> 0xafb8: SMPD 0x381c kind 6 alloc, voice allocation 0x19abc..0x19ea4, the
  SPU allocation 0xfbb4..0xfc74, 0xae34 / 0xb3dc..0xb404) and cmd 0x3e (0x1084 -> 0xb878, mode 3: 0xba2c..0xbdf0, pan /
  volume 0x1c3d8 / 0x1c68c, 0x1b930); the fill-done thread's boot IRX iterations (t7: 0x157a0 -> 0x150c4 ..); loader
  server 0x1964 (never called by GoW II: a decline-free stub may suffice); coverage run; IRX unload, HLE / run loop /
  clock removal. The cmd 0x3c pattern (Stop : Init in iop_native_snd989_boot.cpp, Engine piece computed first,
  PS2X_IOP_CMD_DUMP=<cmd>:<prefix> + port/iopn28/ramcmp.py for the check) fits 0x3b / 0x3e.
- Scripts (not in git): port/iopn28/ (pcbuild.sh, run1.sh, soak.sh, soakab.sh, sum.sh, ramcmp.py, runcon.sh, csum.sh).
- Re-profile (profile.md section 9, logs port/nat28/p1 p2, not in git): fight b1 42.6 fps, GSWorker 21.9 ms/f (94 %),
  GameThread 21.0 (90 %), GSThread 18.0 (77 %). p2 (sampler with GOW_PC_SAMPLE_LR on memmove / malloc / mutexLock,
  SKIP=3): GameThread's memmove = the VIF1 chain copy only (1.55 ms/f); malloc() is `b _memalign_r` in this newlib (the
  "_memalign_r" samples are plain mallocs); lock waits from the IOP's per-call `std::unordered_map<uint32_t, uint8_t>`
  (iopSnd989Tick / Setters / SmpdStreamParams, gow2-iop files: not mine, reported), EeScheduler::processPendingEvents'
  std::deque per call; GSThread's waits = GSTextureStore BeginTransfer (newRecord) / completeRecord allocations.
- ext gow2-nat28: 09da22d (completeRecord / pruneBlock scratch vectors), ee5995c (processPendingEvents' deque only when
  events are queued), 5028afb (sendDmaChain: physical RAM tags / data appended inline, same bytes), ccbd58b (free
  records keep their buffers up to 16 MB, best fit). Gate for the store: tools/gs/storecheck.sh (records vs the memory
  image) 8 seeds x 3000 ops, 0 blocks differ.

## IOP: update_iopn28 console check, cmds 0x3b / 0x3e native (agent gow2-iopn29, 2026-11-13/14) - handoff
The console default is the `CURRENT_DEFAULT:` line at the top of this file.
- **update_iopn28 console check** (gow2-switch 29c4089, contains the default's 0708b45; handheld, FTP; logs
  port/iopn29/r1, m1, m2, p1, not in git): r1 "U M 1 2 3": ACCEPT ok in all, 0 989 ERROR 54 / 55 / OUT OF DATA, save
  in run1, Load slot 2 (run2) and the migrated card (run3) -> gameplay, movie served 3758 / ended=1; runM had two
  audio gaps (missing_audible 4171 / 4178 at movie frames ~188 / ~399; never seen in any earlier runM). Repeats:
  m1 "M M" (update_iopn28) 0 / 0, m2 "M" (update_nat27c) 0: a one-off (the U phase had FTP timeouts in the same
  session), not reproduced. Pairs p1 "1b Pb Pb 1b" (Pb = update_nat27c): fight 38.2 / 36.9 fps (runs/f 2194 / 2132), 40.4 / 39.9 (2252 / 1919, 1 / 3
  fight windows); gameplay VU us/run 8.790 / 8.831, 8.853 / 8.854, worker 16.04 / 16.89, 16.12 / 16.42 ms/f: equal; 0
  ERROR / OUT OF DATA. **Passed: new default update_iopn28** (CURRENT_DEFAULT committed first, then installed).
- **cmds 0x3b / 0x3e native** (ext gow2-iop b5fa691 (0x3b), 95d544f (0x3e), 178ac3c (0x3e cycles, logging)): [iop-native.md](iop-native.md) "cmds 0x3b / 0x3e". New Engine entries iopSnd989ExtVoices / PanSimple /
  Curve; 0x1bfa0's end shared with 0x1c3d8 as Engine::panTail (same cycles for 0x1bfa0). Checks (PC, b4 = 178ac3c):
  RAM after each command = IRX except dead stack and run-to-run noise; cycles 0x3e 485 = 485, 0x3b 892 vs 891 (+1,
  once at the boot, documented); effcheck.py ok (e4i / e4n); soak (port/iopn29/soak1.sh, sequential: 1 instance, the
  PC limit) 30 runs x 150 s: 0 989 ERROR / OUT OF DATA, missing_audible 0, interpreted 0, preempted_off 0, fps 40.8-46.5
  (PC timing unreliable under the user's load). **Merged** gow2-iop 178ac3c into gow2-switch = **8d0943a** (on 29c4089;
  IOP files only: iop_native.h, iop_native_snd989{,_boot,_set}.cpp); gow2-iop fast-forwarded. Switch package
  update_iopn29 (8d0943a, build_iop_sw.sh JOBS=1, all stubs generated; main md5 cd8dcb92932ae27675b532825c18bbad):
  built, console check NOT run (gow2-nat28 held the lock from 00:40, still at 01:45).
- **Install of update_iopn28**: CURRENT_DEFAULT was committed (a33e9b6) before the install; my restore-only session
  (port/iopn29/runcon.sh inst " ") found the console locked by gow2-nat28, whose restore (console_hw.sh / prof.sh read
  the CURRENT_DEFAULT line) installs or checks it. Next agent: confirm the installed main md5 = 19c90f11... (a
  restore-only session `UPD=update_iopn28 port/iopn29/runcon.sh inst " "` prints the readback).
- **Next (fresh agent)**: console check of update_iopn29 (`UPD=update_iopn29 port/iopn29/runcon.sh r2 "U M 1 2 3"`, then
  p2 "1b Pb Pb 1b" vs update_iopn28; csum.sh, fightsum.py / gpvu.sh); if clean, new default per rule. Then the fill-done
  thread's VPK header iterations (below), coverage run, IRX unload, HLE / run loop / clock removal.
- Not done (next agent): the fill-done thread's boot iterations (4 per 110 s, IRX from 0x157a0: request +0 0x10 header
  reads whose header word is "VPK " 0x56504b20, not "VAGp": a second stream header format; entry log t7: 0x105e0 /
  0x14888 / 0x150c4 / 0x15518 / 0x14a48 / 0x16268 / 0x16050 / 0x1932c / 0x163d4 / 0x18320 / 0x16998 / 0x10758, SMPD
  0x1db8 / 0x532c .. 0x5458), then the coverage run, IRX unload, HLE / run loop / clock removal.
- Scripts (not in git): port/iopn29/ (iopn28's renamed; pcbuild.sh -m:1; soak1.sh = sequential soak; runcon.sh with
  AGENT=gow2-iopn29), binaries b2 (b5fa691 + 95d544f), b4 (178ac3c).
- Console A/B (handheld, FTP, profsum per-run of the fight t=105-330 s; logs port/nat28/a1 a2, not in git): update_nat28a
  (43d85c41, gow2-nat28 ccbd58b = b1a9550 + the four commits) vs the default of the moment (update_iopn28: the coordinator
  switched CURRENT_DEFAULT during this session), us per VU1 run: a1 `1b Pb` GameThread 8.87 / 10.09, GSThread 8.30 / 8.94,
  worker 11.21 / 11.38; a2 `Pb 1b` GameThread 10.26 / 9.21, GSThread 9.15 / 8.41, worker 10.82 / 11.36. **GameThread
  -10..12 %, GSThread -7..8 %, worker unchanged** (noise); fight fps 39.9 / 41.6, 42.2 / 42.9 (runs/f 2137 / 2003, 1923 /
  1987): the fights are now clearly GSWorker-bound (95-96 % busy, GameThread 76-80 %).
- update_nat28b (8c52c6a6) = gow2-nat28 22b1e38 = the above merged with gow2-switch 29c4089 (update_iopn28's source; merge
  into my branch only, gow2-switch untouched).
- **Full check f1 `M 1 2 3 Pb 1b` of update_nat28b: passed** (ACCEPT ok every run, movie served 3758 / ended=1, 0 989
  ERROR / OUT OF DATA, save run1 / load run2 / migrated card run3 to gameplay). runM had two tiny audio gaps
  (missing_audible 45 / 68 samples); repeats m1 `M M`: 0 / 0 (a one-off, as gow2-iopn29's 4171 / 4178). Pair f1 `Pb 1b`
  (Pb = update_iopn28): GameThread 9.55 / 8.95 us per run (-6 %), GSThread 9.07 / 8.35 (-8 %), worker 10.62 / 10.73; fight
  fps 39.9 / 42.7 (fightsum 36.8 / 40.4, runs/f 2171 / 2230). **New default update_nat28b** (CURRENT_DEFAULT committed
  first, d09d5fc; installed by a restore-only session).
- **Merge needed**: gow2-nat28 (22b1e38) is not in gow2-switch (merge-only, coordinator's OK). gow2-iopn29 built
  update_iopn29 from gow2-switch 8d0943a without it: a later default from gow2-switch must merge gow2-nat28 first.
- **Next** (fresh agent): the fights are GSWorker-bound alone now (95-96 %; GameThread 76-84 %, GSThread 71-77 %); the
  worker needs ~-15 % per run for 50 fps: tpart::run (1.28 ms/f, per-op exact: a BoundOps form with a proof), clipTagsT
  (1.65), Skin / Lit tagT, the stage push of non-direct PATH1 / DIRECT (0.4). GameThread: the IOP's per-call
  unordered_maps (gow2-iop), the chain copy (1.55, by-reference needs DMA completion tied to the worker), dispatch (1.1,
  direct calls in the generated code: full rebuild).

## IOP: "VPK " headers native, update_iopn30a (agent gow2-iopn30, 2026-11-14) - handoff
The console default is the `CURRENT_DEFAULT:` line at the top of this file (since d09d5fc: update_nat28b, gow2-nat28 22b1e38).
- **Step 1**: the console's main was installed and read back by my restore-only session u1 (`U`): readback = the
  default of that moment, update_nat28b 8c52c6a6 (gow2-nat28 had switched CURRENT_DEFAULT; update_iopn28 is history).
  User-save backup U (read only): port/hw/user_saves_backup/2026-11-14/ = 2 files (users/<uid>/user.txt, 7 + 10 bytes),
  the same list / sizes as 2026-11-12's complete tree.txt; only the final `tree` listing hit an FTP timeout (the files
  themselves came down). Complete.
- **update_iopn29 superseded**: built from gow2-switch 8d0943a, it lacks the new default's gow2-nat28 22b1e38. Local
  ext branch **gow2-iopn30-sw a6fcd97** = merge of gow2-switch 8d0943a and gow2-nat28 22b1e38 (clean, git merge-tree;
  gow2-switch untouched, merge-only rule) -> **update_iopn30a** (build_iop_sw.sh BRANCH=gow2-iopn30-sw JOBS=1; main md5
  6b0eed8721187409bfafaeae359cb7bc). Console check r1 `M M 1 2 3 1b Pb Pb 1b` (handheld, FTP; port/iopn30/r1, not in
  git; the coordinator switched CURRENT_DEFAULT back to update_iopn28 (73f680c: update_nat28b's lower movie audio level)
  during it, so Pb = update_iopn28): ACCEPT ok in all 6 test runs, 0 989 ERROR 54 / 55 / OUT OF DATA, movie served 3758 /
  ended=1 twice, missing_audible 0 / 0 (buffer level avg 5732 / 5741, update_iopn28's iopn29 m1 5597), save run1, Load
  slot 2 run2 and the migrated card run3 -> gameplay; pairs (gpvu.sh) gameplay VU 8.840 / 8.843 / 8.867 / 8.848 us/run,
  worker 15.67 / 16.26 / 16.30 / 15.62 ms/f, fight fps 38.9 / 40.5 / - / 41.2. Clean, but **not a default candidate**:
  it contains gow2-nat28's update_nat28b changes, which the coordinator took back. Restore: update_iopn28 read back
  19c90f11; SD left with log.txt / log_prev.txt only.
- **update_iopn29** (gow2-switch 8d0943a = update_iopn28's 29c4089 + cmds 0x3b / 0x3e): the default candidate; console
  check r2 `M M 1 2 3 1b Pb Pb 1b` (Pb = update_iopn28; port/iopn30/r2, not in git): ACCEPT ok in all 7 test runs, 0 989
  ERROR 54 / 55 / OUT OF DATA in all 9, movie served 3758 / ended=1 twice, missing_audible 0 / 0 (level min 4015 / 4050
  after the start, in update_iopn28's range), save store run1, Load slot 2 run2 / migrated card run3 -> gameplay; pairs
  gameplay VU 8.874 / 8.870 / 8.875 / 8.811 us/run, worker 16.12 / 16.05 / 16.18 / 16.34 ms/f, fight fps 37.9 / 38.0 /
  36.6 / 38.1 (1b / Pb / Pb / 1b): equal. **Passed: new default update_iopn29** (CURRENT_DEFAULT committed first,
  2111587); **installed and read back** by my restore-only session after gow2-nat29's (port/iopn30/inst.log: main md5
  cd8dcb92932ae27675b532825c18bbad = the package's).
- **Step 3: the fill-done thread's "VPK " header iterations native** (ext gow2-iop 7c9b75d, not merged yet):
  [iop-native.md](iop-native.md) "The fill-done thread's "VPK " header". PC: RAM after the header = IRX except dead stack
  and timer words; effcheck.py e1i / e1n ok; IRX coverage of the modelled path equal; **cycles +35 per header (1634 vs
  1599, 1801 vs 1766): open** (suspect: the Engine's voiceAlloc steal path). Soak port/iopn30/soak.log (30 x 150 s,
  sequential, the PC limit): 0 989 ERROR / OUT OF DATA, interpreted 0, missing_audible 0, preempted_off 0, 4 native VPK
  headers and **0 IRX fill-done iterations in every run**, fps 55.4-57.3 (PC timing unreliable). **Merged** gow2-iop
  7c9b75d into gow2-switch = **14f190c** (IOP files only: iop_native.h, iop_native_snd989_fillthread.cpp,
  iop_native_snd989_set.cpp; no new override stub); gow2-iop fast-forwarded. Package **update_iopn30b** (gow2-switch
  14f190c, JOBS=1; main md5 ac807b80fa43dffdbceb9d7807e158a0): built, console check not run yet.
- **Step 4, coverage**: the fill-done thread's entry 0x1573c native (ext gow2-iop 51c9710; tools/iop/native_overrides.txt
  line since=51c9710, 8757176): PC coverage run cov2 (195 s boot + gameplay) = **0 compiled and 0 interpreted IRX
  instructions** (iop-native.md). Soak port/iopn30/soak2.log (b2, 30 x 150 s): 0 989 ERROR / OUT OF DATA, interpreted 0,
  missing_audible 0, 4 native VPK headers per run, fps 55.5-58.2; **but 15 of 30 runs ran 542 compiled IRX instructions
  (once or twice) in the first 5 s**: the request thread (t5) calling 0x15518 / 0x15158 / 0x15020 / 0x1486c as IRX code
  when 989snd's lock 0x105c0 is held by another thread (its WaitSema path 0x105f4 / 0x106b4) and SMPD's read callback
  0x1db8 under SMPD's lock 0x5314 (entry log port/iopn30/runs/entry3.txt). Not caused by this batch (timing at the
  boot; cov1 / cov2 did not hit it). **Merged** gow2-iop 51c9710 into gow2-switch = **c15d7d2** (IOP files:
  iop_native_snd989.cpp, iop_native_snd989_fillthread.cpp); package **update_iopn30c** (gow2-switch c15d7d2 = the
  default's 8d0943a + both batches, entry stub present; main md5 faa48539829dbf0820cd0a2b3156430d): console check r3
  `M M 1 2 3 1b Pb Pb 1b` (Pb = update_iopn29; port/iopn30/r3, not in git): ACCEPT ok in all 7 test runs, 0 989 ERROR
  54 / 55 / OUT OF DATA in all 9, movie 3758 / ended=1 twice, missing_audible 0 / 0 (level min 4812 / 4038), save store
  run1, Load slot 2 / migrated card -> gameplay; pairs gameplay VU 8.870 / 8.871 / 8.877 / 8.877 us/run, worker 16.05 /
  16.14 / 16.29 / 15.98 ms/f, fight fps - / 37.2 / 39.6 / 40.1 (run1b's fight not found by fightsum). **Passed: new
  default update_iopn30c** (CURRENT_DEFAULT committed first, 03dc369; installed by my restore-only session inst2, main
  md5 read back faa48539...). update_iopn30a / 30b packages and ELFs deleted (superseded).
- **Handoff (fresh agent)**: CURRENT_DEFAULT = update_iopn30c (gow2-switch c15d7d2), installed. gow2-iop = gow2-switch
  c15d7d2. Local ext branch gow2-iopn30-sw (a6fcd97, the nat28 merge) is only history. Next: the request thread's
  contended-lock IRX path (542 instructions in half the boots, above), then a 30-boot coverage of `instructions native=`,
  then the IRX unload / HLE / run loop / clock removal; the VPK +35 cycles; the SPU-allocation helper 13-vs-8 question.
- **Not done (next agent)**: IRX unload + IOP kernel HLE / run loop / clock removal (step 4's second half: a design
  task, GoW1 docs/native-port.md "Plan: the IOP OS HLE and the guest IOP clock"; keep the interrupts-off invariant and
  the sound ticks, GOW_IOP_TIMER_CATCHUP); first the request thread's contended-lock path above (an in-thread wait for
  0x105c0 / SMPD 0x5314 with a resume state, as the transfer / reader threads do), then a coverage run that also counts
  `instructions native=` over 30 boots; the SPU-allocation helper 13-vs-8 cycle question; the VPK +35 cycles.
- Scripts (not in git): port/iopn30/ (runcon.sh AGENT=gow2-iopn30, soak1.sh with the "VPK native" count, chain30.sh),
  binary b1 (7c9b75d + the diagnostic counters).

- **Default reverted to update_iopn28** (CURRENT_DEFAULT restored before reinstalling): the install session `inst` ran
  the full phase list on update_nat28b again (ACCEPT ok, 0 989 ERROR, saves fine) but its runM had audio gaps again
  (missing_audible 57 / 61 / 64). The movie's audio buffer level runs lower with nat28b in **every** movie run: minimum
  level 957 / 961 / 1996 / 2013 (f1, inst, m1 x2) against 4034-4830 for update_iopn28 / update_nat27c (iopn29 m1 / m2,
  nat27 f1); fights and gameplay unchanged (4160-4990 in all pairs, 0 gaps). Cause not found: the four commits are
  output-identical (storecheck; the chain bytes and event order unchanged), so it is timing (the faster EE thread during
  the movie). Bisect next (one of 09da22d / ee5995c / 5028afb / ccbd58b, movie runs `M M` each, compare the minimum
  `[audio-stats] level`), or find why the movie's audio producer falls behind when GameThread does less work.
- Console state at handoff (03:25): gow2-iopn30 holds the lock (update_iopn30a); its exit restore re-reads CURRENT_DEFAULT
  (update_iopn28) and installs it. My restore-only session `inst2` (port/nat28/inst2.log, phase "none", then
  port/nat28/sdclean.sh) is queued behind the lock to read back md5 19c90f11...; next agent: confirm the installed main =
  19c90f11... if inst2.log has no `readback` line. (Done 03:40: inst2 read back 19c90f11... = update_iopn28; SD switch/gow2
  users / lang only.) SD switch/gow2 was left with users / lang only after `inst`.
  update_nat28b's package stays in port/switch/out/ (bisect base), its ELF WSL /root/elf_update_nat28b.elf;
  update_nat28a package / ELF deleted.

## Movie audio dip root cause + fix, merge on gow2-switch c15d7d2 (agent gow2-nat29, 2026-11-14) - handoff
The console default is the `CURRENT_DEFAULT:` line at the top of this file.
- **Root cause** (diagnostic builds update_nat29d/e/f, `GOW_IOP_SLOW_MS=15`, console "M M" x3, logs port/nat29/d1 e1 f1, not
  in git): every dip is one 989snd batch RPC (cmd 0x4d) holding the EE's IOP lock for 45-130 ms. Inside it the RPC's thread
  settle (`runReadyThreads`) runs SMPD's stream reader, whose 16-sector refill reads the SD card synchronously
  (`[disc-slow] total=50.5 ms lsn=18569 count=16`); while the lock is held the audio watchdog cannot run, so no samples
  are mixed and the buffer drains by the read time (`[audio-low]` 1996 -> 972 at the same time stamps). It is not
  ee5995c / 5028afb (both output- and order-identical): every build has these reads, gow2-nat28's faster EE only made
  them coincide more often / longer (e1: 127 ms = two reads). docs/iop-native.md "Disc read-ahead".
- **Fix** (ext gow2-nat29 ce85a1f + 68d6353, disc_source.cpp; diagnostics 447156d .. 19cbbe2 + 8976459, env-gated): read-ahead in
  `ExtractedDisc` (sequential reads <= 64 sectors queue the next 64 sectors of the file on a host thread with its own
  handles, 6 x 128 KiB slots; every file opened at construction). Same bytes: `GOW_DISC_PREFETCH_CHECK=1` run g1 2500+
  hits, 0 mismatches. Console (handheld, FTP): g2 "M M M M" (update_nat29g) movie min level 4916 / 5005 / 4979 / -,
  runM_4 had one cold 198 ms first read at the title music (boot window, missing_audible 3269; fixed by opening the
  files at construction); h1 "M M M M" (update_nat29h): **min level 4983 / 4954 / 4937 / 4942, missing_audible 0 in all**;
  the slow reads (26-133 ms) now show only on the read-ahead thread. **Gate passed.**
- **Merge**: local ext branch **gow2-nat29-sw 129c64e** = gow2-switch c15d7d2 (update_iopn30c's source) + gow2-nat29 (clean
  merge; gow2-switch untouched) -> **update_nat29i** (main md5 d3ee4990..., JOBS=1). **Full check c1** `M M 1 2 3 1b Pb Pb 1b`
  (Pb = update_iopn30c; handheld, FTP; port/nat29/c1, not in git; some FTP timeouts while pulling card stores, not fatal):
  ACCEPT ok in all 9 runs, 0 989 ERROR / OUT OF DATA / interpreted, missing_audible 0 everywhere, movie served 3758 /
  ended=1 twice with min level 4874 / 4895; save run1, Load slot 2 run2 and the migrated card run3 -> gameplay (shots).
  Pairs (gpvu.sh): gameplay VU 8.747 / 8.873 (1b) vs 8.885 / 8.858 (Pb) us/run, worker 15.62 / 15.62 vs 16.20 / 16.21 ms/f,
  fight fps 42.7 / 41.8 vs 37.5 / 40.7: not worse. **New default update_nat29i** (CURRENT_DEFAULT committed first, e04b0ed;
  installed by restore-only session `inst`, read back d3ee4990...; SD switch/gow2: log.txt / log_prev.txt / users / lang).
- **Merge request**: gow2-nat29-sw 129c64e into gow2-switch (my files: ps2xIOP/src/disc_source.cpp, the env-gated
  diagnostics in ps2_iop_thread.{h,cpp}, ps2_runtime.cpp, EeScheduler.cpp, sound_engine.cpp, iop_emulator.cpp,
  iop_rpc.cpp, iop_native_snd989.cpp, plus gow2-nat28's four commits). **Merged** (coordinator's OK): gow2-switch
  fast-forwarded c15d7d2 -> **129c64e** (no other commits on it meanwhile, no conflicts); this exact tree was built as
  update_nat29i (JOBS=1, BUILD_DONE) = the default.
- **Next** (fresh agent, step 3 not started): GSWorker -15 % per run for 50 fps (tpart::run 1.28 ms/f, clipTagsT 1.65,
  Skin / Lit tagT; profile.md section 9), worktree ext/PS2Recomp-nat29 (branch gow2-nat29-sw = the default's source);
  VU1 gates KCHECK / kself (incl. bound mode) / fullcheck x86 + aarch64 with CARRYPOISON, reccheck, planted errors.
- **Note for the IOP agent**: GameThread lock waits from the IOP's per-call `std::unordered_map<uint32_t, uint8_t>`
  (iopSnd989Tick / Setters / SmpdStreamParams, ~0.25 ms/f + malloc / hash, docs/profile.md section 9) are yours to remove;
  also any other host I/O on the IOP under the EE's lock (a stream's first read is still synchronous).
- Scripts (not in git): port/nat29/ (build_sw.sh = nat28's on inputs-nat29; runcon.sh / waitrun.sh (waits for the lock);
  console_hw.sh = port/hw's with EXTRA_ENV also in phase M).

## IOP: zero IRX on every boot, exact VPK / 0x3b cycles (agent gow2-iopn31, 2026-11-14) - handoff
The console default is the `CURRENT_DEFAULT:` line at the top of this file (update_nat29i, gow2-switch 129c64e, when
this section was started).
- **Step 1, the request thread's contended lock** (ext gow2-iop 20a88f9): in-thread waits for 989snd's lock 0x105c0
  and SMPD's lock 0x5314 ([iop-native.md](iop-native.md) "Zero IRX code on every boot"). PC soak port/iopn31/soak.log
  (b1, 30 x 150 s sequential): **0 compiled / 0 interpreted IRX instructions in all 30 runs** (iopn30's soak2: 15 of
  30 ran 542), the wait blocked in 10 runs, 0 989 ERROR / OUT OF DATA, missing_audible 0; oracle pair pa / pb:
  effcheck ok, IOP RAM at the VPK headers = IRX except timing words and dead stack.
- **Override stubs** (tools/iop/native_overrides.txt, main 6255afd): 989snd's tick thread 0x7810 and SMPD's loader
  thread 0x4718 had native handlers but no stub, so an IRX call returning to the entry continued the thread as IRX
  code: on the console the tick thread loop ran as compiled IRX code after the first tick decline (update_iopn30c
  run1b from ~255 s on, 11-86 k compiled instructions per 5 s window).
- **Step 2, cycles** (ext 1c9e7e5): the "VPK " +35 was the IRX side's incomplete counter (no import stubs / LIBSD);
  with a complete counter native was -10, now **exact (1644 / 1811)**; **cmd 0x3b exact (891)** after the 13 -> 8
  wrapper fix and the LIBSD double count; the request thread's fills were 12 cycles under each (fixed).
- **Console IRX inventory** (port/iopn30/r3 logs): save / Load runs 100-114 k in one window (0x68 fn 0b 0x33ec / method
  0x771c declines, 30 partial batches per save run), fights 36-86 k per window (batch loop with key-on paths), tick
  declines (stream replacement path 0x12e84 / 0x16a0c), a Load boot 2.9 k (SPU table 0xfec4 / 0x10044). Not reached
  by the PC pad scripts. Step 3 (IRX unload, IOP HLE / run loop / clock removal) waits for these.
- Merged gow2-iop into gow2-switch = **a90b067** (IOP files only; gow2-iop fast-forwarded). PC check of the merged
  tree (b8, 6 x 150 s): 0 IRX in every window.
- **update_iopn31a** (gow2-switch a90b067, main md5 b15f0a3749c46e92751525452567cb60): console check r1 `M M 1 2 3 1b
  Pb Pb 1b` (handheld, FTP; port/iopn31/r1, not in git; Pb = update_nat29i): ACCEPT ok in all 7 test runs, 0 989
  ERROR / OUT OF DATA, missing_audible 0, interpreted 0 everywhere; movie 3758 / ended=1 twice with **0 IRX windows**;
  IRX per run (windows / instructions): run1 3 / 112 k (was 7, the tick-thread loop and the 542 gone), run2 / run3 1 /
  2.9 k, run1b 11 / 556 k, run1b_2 10 / 464 k (Pb: 16 / 637 k, 17 / 1.78 M); pairs gameplay VU 8.747 / 8.903 / 8.806 /
  8.835 us/run, worker 15.70 / 15.59 / 15.66 / 15.69 ms/f, fight fps 40.5 / - / 39.7 / - (1b / Pb / Pb / 1b). Restored
  update_nat29i, read back d3ee4990.... Not a default candidate (the decline fixes below came after it). One FTP
  timeout in the run1 store copy-back (diagnostic only).
- From r1's decline lines (ext db28249, 10c0b49; gow2-switch 078c818, **05cfcef**): fn 0b with handle 0 / pools 4..7,
  grain 44, the looping stream restart 0x16a0c ([iop-native.md](iop-native.md)). **update_iopn31c** (gow2-switch
  05cfcef, main md5 530252bfe912c5a95cd60330a327269e): **console check r2 `M M 1 2 3 1b Pb Pb 1b` passed** (handheld,
  FTP, 11:38-13:30; port/iopn31/r2, not in git; Pb = update_nat29i): ACCEPT ok in all 7 test runs, 0 989 ERROR / OUT
  OF DATA, missing_audible 0, interpreted 0, native save store in every run; movie 3758 / ended=1 twice; save run1
  (save menu 11 -> 17 -> 19 -> 20 -> 11), Load slot 2 run2 and the migrated card run3 -> gameplay; **IRX windows /
  instructions: movies 0, save run 0 (31a: 3 / 112 k), Load 1 / 2.9 k (SMPD 0x4ac8), fights 1 / 121 k and 1 / 98 k
  (SMPD fn 0b group method 0x4454; Pb: 15 / 586 k, 16 / 846 k)**; pairs gameplay VU 8.875 / 8.811 / 8.832 / 8.853
  us/run, worker 15.91 / 15.53 / 15.79 / 15.82 ms/f, fight fps 42.3 / 45.0 / 38.1 / 39.2 (1b / Pb / Pb / 1b; the
  fight scene differs run to run). Restored update_nat29i, read back d3ee4990.... SD switch/gow2 after: logs, users,
  lang, pcs_GSWorker.txt. update_iopn31b (fn 0b only, e2905dc3...) superseded, deleted.
- **New default update_iopn31c**: CURRENT_DEFAULT committed first (b27bb17, 13:31, right after gow2-nat30's session
  update_nat30d ended, so their pairs kept one baseline), then **installed** by my restore-only session `inst`
  (port/iopn31/inst.log): main md5 read back 530252bfe912c5a95cd60330a327269e = the package's. SD switch/gow2: logs,
  users, lang, pcs_GSWorker.txt. Lock removed.
- PC (b10 = the final IOP code): 20 x 150 s soak port/iopn31/soak_z.log, 0 IRX in every window (with b1 and b8: 56
  boots, 0 compiled / 0 interpreted IRX).
- **Handoff / open**: (1) SMPD fn 0b method 0x4454 (group objects, fights; analysis and cycle counts in iop-native.md);
  (2) SMPD 0x4ac8 (bank unload, once per Load boot); (3) then step 3 (IRX unload, IOP HLE / run loop / clock: the
  work list in iop-native.md "Remaining" item 2). The PC runner cannot replay the console 1b phase (no native libmc2
  on the PC build: the save menu stays at state 17), so these fight / Load paths need console runs (SMPD shadow for
  0x4454). Scripts (not in git): port/iopn31/ (runcon.sh AGENT=gow2-iopn31, soak1.sh, waitrun.sh, runfight.sh,
  instdefault.sh). PC binaries b1 (20a88f9), b10 (10c0b49).
- The PC cannot replay the console's 1b phase yet (port/iopn31/runfight.sh: the debug save menu, game state 17, never
  closes on the PC), so the fight-only paths are verified on the console only.

## VU1 worker per-run cost: profile on update_nat29i, cull strip lean pass, unpacks, two-loop tags measured slower (agent gow2-nat30, 2026-11-14) - handoff
Details: [vu1.md](vu1.md) "Optimization 5", [profile.md](profile.md) section 10. Worktree **ext/PS2Recomp-nat30**, branch
`gow2-nat30` (from gow2-switch 129c64e; head 74896cf, tree = 3e93379) and **`gow2-nat30-sw` 33d852b** = gow2-switch 05cfcef
(update_iopn31c's source) + gow2-nat30 (clean merge; my files only: ps2_vu1_native.h, ps2_vu1_pkt.inl, ps2_vu1_pkt_vtx.inl,
ps2_vu1_pkt_clip.inl, ps2_vu1_pkt_part.inl). Tools port/nat30/ (not in git): nat28's / nat29's scripts renamed (build_sw.sh
JOBS 2, sync / quick / full on /root/g2pk30, runcon / waitrun / console_hw.sh with a `1x` phase = 1b with EXTRA_ENV2 and
pcs pulls when env.txt has GOW_PC_SAMPLE), annot.py (samples per instruction of one function), cmpprof.py (two sampler
runs per symbol in ns per VU run), eol.py (restores a file's mixed CRLF / LF endings after an edit), symlines.py OUTER /
MIDFILE / MIDMIN. Lesson: never edit console_hw.sh while a session runs it (bash reads it as it goes; a1 ran a stray
phase 3, harmless).
- **Profile p1** (installed update_nat29i, sampler): fight GSWorker 20.97 ms/f, 11.31 us per run; Skin 1.90, clipTagsT 1.61,
  memmove 1.35, tpart 1.20, tset::tagT 1.11, Lit 1.05 ms/f. On the instructions: Skin's loop 133 instructions per vertex,
  ~22 spill reloads, 8 % of its samples behind Q's FDIV; the cull strip computed a whole MAC value for one sign bit.
- **Tried, slower, taken out**: buffered Lit / Skin / Ad23 tags as two loops + Q after the loop (rcpw4). a1 (update_nat30a,
  gpvu gameplay VU us per run): 1b 9.094 / 9.083, 1x (switches off) 8.992 / 8.907, Pb 8.744 / 8.774; a2 (update_nat30b,
  sampler, same binary): Skin 994 / 1107, Lit 487 / 581, Ad23 190 / 234 ns per run (off / on), cull strip 870 / 768. Skin
  tags average 7-9 vertices; ~44 % of Skin's samples are per tag. Also found: with the lean pass cull::strip<true> was no
  longer inlined, and the switches' guarded statics were calls inside the kernels (fixed: VU1N_INLINE, plain globals).
  The wind loops' macValX (MAC of lane x / x, y in general registers): aarch64 kself 17 / 100000 differing (lane y's U
  flag), x86 0: reverted (74896cf), not understood.
- **Kept** (update_nat30d = 3e93379): cull strip lean pass + clipFast2 (`GOW_VU1_CULL30=0` = old), macSignW16 (cull /
  tclip / particle age test), four-vector V2-16 / V4-8 / V4-16 unpacks. Exact: full.sh both CARRYPOISON (x86 + aarch64)
  0 differing, reccheck 181, kself 100000 / 0; planted errors caught (lean posB2, unpack lane, tail / split ones before).
- **Full check c1** (update_nat30d vs update_nat29i, handheld, FTP; port/nat30/c1, not in git) `M M 1 2 3 1b Pb Pb 1b`:
  ACCEPT ok in all 9 runs, 0 989 ERROR / OUT OF DATA, missing_audible 0, movie served 3758 / ended=1 twice (level min
  4922 / 4886), save run1, Load slot 2 (run2) and the migrated card (run3) -> gameplay (shots). Pairs (gpvu, gameplay
  segment, us per run): **vu + vif 8.638 + 1.585 = 10.22 / 8.667 + 1.556 = 10.22 (1b) vs 8.835 + 1.643 = 10.48 / 8.845 +
  1.649 = 10.49 (Pb): -2.5 %** (VU -2 %, VIF -5 %); fight segment per run 11.36 / 11.21 vs 11.28 / 11.22 (content
  2125 / 2004 vs 1917 / 2065 runs per frame), fight fps 38.6 / 40.0 vs 40.8 / 39.7: not worse, within the fight spread.
- During c1 the coordinator switched CURRENT_DEFAULT to **update_iopn31c** (gow2-switch 05cfcef). update_nat30d lacks
  iopn31's IOP work, so it is not installed; **update_nat30f** = gow2-nat30-sw 33d852b (built, JOBS 2) needs its check vs
  update_iopn31c before it can become the default.
- **Check c2** (update_nat30f = gow2-nat30-sw 33d852b, main md5 068dd525..., vs update_iopn31c; port/nat30/c2, not in
  git) `M 1 2 3 1b Pb Pb 1b`: ACCEPT ok in all 8 runs, 0 989 ERROR / OUT OF DATA, missing_audible 0, movie served 3758 /
  ended=1 (level min 4973), save run1, Load slot 2 (run2) and the migrated card (run3) -> gameplay. Pairs (gameplay
  segment, vu + vif us per run): **8.689 + 1.579 = 10.27 / 8.726 + 1.556 = 10.28 (1b) vs 8.881 + 1.649 = 10.53 / 8.847 +
  1.641 = 10.49 (Pb): -2.2 %**; fight segment 10.81 / 10.48 vs 10.65 / 11.15 us per run, fight fps 39.0 / 40.0 vs 41.5 /
  45.2 at 2174 / 2261 vs 2200 / 1704 runs per frame (the second default fight was a light one).
- **Next** (fresh agent): the goal (-15 % worker per run) is not reached; this is -2 %. Per tag overhead is the big
  item now (~44 % of Skin: set-up row spills, prime pass, store loop; tset::tagT / pathA / pro ~1.2 us per run); the
  kernels' per-vertex loops are near their instruction floor in AoS form (a 4-vertex SoA form would drop the broadcasts
  and blends but needs transposes and a rewrite of each kernel); macValX's aarch64 difference (lane y U flag) to be
  understood before retrying; V3-8 unpacks (W from the destination) not done; tpart (1.2 ms/f) is per-op exact.
- **New default update_nat30f** (CURRENT_DEFAULT committed first, 148afc0; installed by the restore-only session `inst`,
  read back 068dd525...). **Merge request**: gow2-nat30-sw 33d852b into gow2-switch (fast-forward from 05cfcef; my files
  only: ps2_vu1_native.h, ps2_vu1_pkt.inl, ps2_vu1_pkt_vtx.inl, ps2_vu1_pkt_clip.inl, ps2_vu1_pkt_part.inl). WSL keeps
  /root/elf_update_nat30f.elf (the default's ELF); my other packages / ELFs deleted.
- **Merged** (coordinator's OK): gow2-switch fast-forwarded 05cfcef -> **33d852b** (= update_nat30f, the default). The stray
  `pcs_GSWorker.txt` on the SD deleted under the lock (port/nat30/sdclean_pcs.sh); switch/gow2 now: log.txt, log_prev.txt,
  users, lang.


## VU1 worker: Skin / Lit / Ad23 four vertices per vector (SoA), BoundOps prime: both measured not faster (agent gow2-nat31, 2026-11-14) - handoff
CURRENT_DEFAULT when this section was started: update_nat30f; then update_iopn32b, update_iopn33b (other agents' installs).
Details: [vu1.md](vu1.md) "Optimization 6", [profile.md](profile.md) section 11. Worktree **ext/PS2Recomp-nat31**, branch
`gow2-nat31` (from gow2-switch bc4213b; head 75f1d84); my files: ps2_vu1_pkt_vtx.inl, ps2_vu1_pkt_soa.inl (new),
ps2_vu1_pkt_stream.inl. `gow2-nat31-sw` 2d43519 = gow2-switch 59304cf + gow2-nat31 up to e866aec (clean merge, my files
only; built as update_nat31f, never run, deleted). Tools port/nat31/ (not in git): nat30's scripts renamed, + cmpdis.sh /
soaloops.sh / loops.py / loopdis.py (loop sizes of the kernels' tagT), fcm.sh, rep31.py (CRLF-safe replacements).
- **SoA forms** (Skin, Lit, Ad23 / F46 BoundOps passes, four vertices per vector; per-group test with in-place stores,
  per-vertex exact redo; tails; `K::kQuad`): exact (full.sh both CARRYPOISON 0 differing on 6972ca3 / df8682d / 468db39;
  KCHECK 0; planted errors caught incl. the redo path and the prime), but **not faster on the console**: a1 gameplay VU
  -0.3 % (update_nat31b), a2 / a3 per kernel Skin +5..9 % slower, Lit -12 % / 0 %, Ad23 +2..7 %; a3 (nat31d) gameplay
  +1.5 %. Now off (`kQuad = false`).
- **BoundOps prime pass** (`K::primeOk`): exact (full.sh both on 468db39 / e866aec), a4 (update_nat31e, `1b 1x 1x 1b`, no
  sampler) gameplay VU 8.742 / 8.810 vs 8.701 / 8.753 us per run: not faster. Default off since 75f1d84 (`GOW_VU1_SOA31=1`
  enables it): with it off the code path is the AoS one as before.
- **No default change, no merge request** (nothing faster). ACCEPT ok in every test run (a1-a4); every session restored the
  CURRENT_DEFAULT of the moment with md5 read-back (update_iopn32b, update_iopn33b). My packages update_nat31a-f and their
  ELFs deleted; note: prune_elf.sh (keep 4) removed /root/elf_update_nat30f.elf during my builds.
- **macValX** (wind loops, Optimization 5): on aarch64 (qemu kself) it and the inlined NEON MAC formula disagree exactly on
  denormal lanes (macValX Z + U, NEON Z only; x86 Z + U); the out-of-line macValRt computes U; cause open (vu1.md).
- Lesson: TaskStop on a background `waitrun.sh` leaves its lock-wait loop running; it started a stray nat31d session at
  20:14 when the lock freed (stopped by TERM to its console_hw.sh at 20:20: trap restore, update_iopn33b read back).
  Kill the loop's PID too.
- **Next** (fresh agent): the per-vertex AoS loops are at their floor on the A57 and wider vectors do not help; what is left
  is per tag / per run work (Skin's set-up + prime ~18 % of its samples, tags without bounded() ~10 %, tset::tagT 0.5 us
  per run, pathA / pro 0.7) and the non-kernel worker time (memmove 0.7 us per run: the XGKICK copy into the stage
  buffer, unpackFastT); V3-8 unpack and the particle program (op by op) still open; 50 fps in fights needs ~-20 % of
  the worker per run.

## IOP: SMPD fn 0b group 0x4454 and the bank unload 0x4ac8 native, 0 IRX on the console (agent gow2-iopn32, 2026-11-14) - handoff
CURRENT_DEFAULT when this section was started: update_iopn31c; update_nat30f from gow2-nat30's install on (afternoon).
- **Code** (ext gow2-iop b08d7b4, merged into gow2-switch = **bc4213b** on top of gow2-nat30's 33d852b, IOP files only;
  gow2-iop fast-forwarded): SMPD fn 0b's group method 0x4454 and SMPD 0x4ac8 (989snd #11 / #15, 0x4330, 0x2a10) in
  989snd's Engine ([iop-native.md](iop-native.md) "SMPD fn 0b's group method 0x4454 and the bank unload 0x4ac8").
- PC (b2, silent): native 150 s 0 IRX; 989snd shadow 0 mismatches; soak port/iopn32/soak.log 6 x 150 s: 0 IRX in
  every window, 0 989 ERROR, missing_audible 0.
- **Console shadow** (update_iopn32a = gow2-iop b08d7b4, session shA `1b 3`, IRX code + 989snd shadow): 13 group calls
  and 1 unload, **all cycle-exact on the calling thread** (unload 2850), 0 mismatches in every command class.
- **update_iopn32a check r1** `M M 1 2 3 1b Pb Pb 1b` (handheld, FTP; port/iopn32/r1, not in git; correctness only: no
  VU files of update_nat30f; Pb = update_nat30f): ACCEPT ok in all 7 test runs, **0 IRX windows in every test run**
  (movies x2, save run1, Load run2 / run3, fights run1b x2; update_iopn31c had fight 1 window ~100-120 k and Load 2.9 k),
  0 interpreted, 0 989 ERROR / OUT OF DATA, missing_audible 0, movie ended=1 x2, native save store everywhere; Pb_2 1
  window / 88.5 k (the default's 0x4454). Restored update_nat30f, read back 068dd525....
- **update_iopn32b** (gow2-switch bc4213b, main md5 94edb759b3f2844f9177eb76931dffba): **check r2 `M M 1 2 3 1b Pb Pb
  1b` passed** (handheld, FTP, 15:45-16:42; port/iopn32/r2, not in git; Pb = update_nat30f): ACCEPT ok in all 7 test
  runs, **0 IRX windows (0 compiled / 0 interpreted IRX instructions) in every test run**: movies x2 (ended=1), save
  run1 (save menu 11 -> 17 -> 19 -> 20 -> 11), Load run2 / migrated card run3 -> gameplay (load_5 shots), fights run1b
  x2; Pb_2 1 window / 130.6 k (the default's 0x4454); 0 989 ERROR / OUT OF DATA, missing_audible 0, native save store
  everywhere; fight fps (tools/switch/fightsum.py) 40.0 / - / 38.0 / 40.9 (1b / Pb (no fight window) / Pb / 1b),
  worker 23.90 / 25.20 / 23.37 ms/f. Restored update_nat30f, read back 068dd525....
- **New default update_iopn32b**: CURRENT_DEFAULT committed first (2b1329e), then installed by the restore-only session
  `inst` (port/iopn32/inst.log): main md5 read back 94edb759b3f2844f9177eb76931dffba. SD switch/gow2: log.txt,
  log_prev.txt, users, lang. update_iopn32a package / ELF deleted; ELF /root/elf_update_iopn32b.elf kept (the default's).
- **Goal "0 IRX in every console phase" reached** (save, fight, Load, movie). Open / next (iop-native.md "Remaining"
  item 2): remove the IRX code, the IOP kernel HLE, run loop and IOP clock from the shipped path (threads as a host
  scheduler, RPC servers as direct calls, module start from the data image, the audio clock as the only clock); not
  started here. Rare decline left: fn 0b on a stream object while 989snd's lock is held by another thread (seen once
  in the shadow runs; would hand one batch to the IRX loop).
- Scripts (not in git): port/iopn32/ (runcon.sh AGENT=gow2-iopn32 with IPv4 redaction, waitrun.sh, rsum.sh,
  soak1.sh, run1.sh, pcbuild.sh). port/hw/console_hw.sh: EXTRA_ENV now also in phases 2 / 3.

## IOP: no IRX code in the shipped build, 989snd lock wait, audio-only IOP clock (agent gow2-iopn33, 2026-11-14) - handoff
CURRENT_DEFAULT when this section was started: update_iopn32b.
- **Privacy** (main repo b58a7f1): `port/hw/console_hw.sh` / `tools/switch/g2run.sh` run every console tool through
  `port/hw/redact_run.py` and filter their own output (switch_ftp.py's `FTP <host>:<port> failed` had reached
  `final_ls.txt` and run logs); 25 old run files under port/ scrubbed (none tracked, none in git history).
- **Code** (ext gow2-iop 8826402; build branch gow2-iopn33-sw = gow2-switch bc4213b + it, a fast-forward):
  (1) the RPC lock wait now also waits for 989snd's recursive lock 0x105c0 and the voice lock (the shadow's L205
  decline: SMPD fn 0b on the stream class while another thread holds 0x105c0; the wait had checked the sound-RAM lock
  only); (2) CMake `PS2X_IOP_IRX` (OFF on the Switch): no compiled IRX modules, no interpreter, IRX code reached =
  `[IOP] IRX code reached ...` + `irx_reached=` and the thread stops ([iop-native.md](iop-native.md) "989snd's recursive
  lock in the RPC lock wait, no IRX code in the shipped build"). Switch ELF text 103.5 -> 97.2 MB, main 50.6 -> 48.7 MB.
- PC (b2 = PS2X_IOP_IRX=OFF, silent): soak port/iopn33/soak.log 6 x 150 s: 0 IRX windows, irx_reached=0, 0 989 ERROR,
  missing_audible 0, 4 native VPK headers each; movie run (GOW_MOVIE_NOW) irx_reached=0, 0 errors. Negative check
  (GOW_NATIVE_SND_TICKTHREAD=0, the IRX tick loop): guard fires once (`IRX code reached at 0x2d910`), game goes on.
  Lock-wait A/B with IRX request / fill / loader / transfer threads (also interpreted, PS2X_IOP_COVER): no contention
  on the PC either way (0 partial batches); the console logs count it (`lock waits ... 105c0 n`).
- **update_iopn33a** (gow2-iopn33-sw 8826402, main md5 7727b2fa2f8071027672cef3f7f50e3b): **check r1 `M M 1 2 3 1b Pb
  Pb 1b` passed** (handheld, FTP, 17:42-18:38; port/iopn33/r1, not in git; Pb = update_iopn32b): ACCEPT ok in all 7
  test runs, **irx_reached=0 and 0 IRX windows in every run** (no IRX code in the build), 0 989 ERROR / OUT OF DATA,
  missing_audible 0, movie ended=1 x2, save run1 / Load run2 / migrated card run3 -> gameplay (load_5 shots), native
  save store everywhere, lock waits 0 (the contention did not occur); fight fps (fightsum.py) 1b - (no fight window) /
  Pb 41.1 / Pb 38.2 / 1b 39.1, worker 24.55 vs 23.29 / 25.15 ms/f. Restored update_iopn32b, read back 94edb759....
  final_ls.txt without the console address (the privacy fix).
- **The audio clock as the only IOP clock** (ext gow2-iop 59304cf, [iop-native.md](iop-native.md)): after the first
  audible sample EE grants are no IOP time; `GOW_IOP_CLOCK=ee` = before. PC (b3, silent): IOP thread x3, inline x3,
  movie: 0 989 ERROR, missing_audible 0, 0 IRX, playback rate <= 1.0009 (was <= 1.0045). Package **update_iopn33b**
  (gow2-iopn33-sw 59304cf = 33a + the clock, main md5 d1b70cc731fdb4fe4aa4d086c9163391): **check r2 `M M 1 2 3 1b Pb
  Pb 1b` passed** (handheld, FTP, 18:38-19:35; port/iopn33/r2, not in git; Pb = update_iopn32b): ACCEPT ok in all 7
  test runs, irx_reached=0 / 0 IRX windows everywhere, 0 989 ERROR / OUT OF DATA, missing_audible 0, movie ended=1 x2,
  save / Load / migrated card -> gameplay (load_5 shots), native save store; fight fps 1b 39.0 / Pb 40.9 / Pb 38.0 /
  1b 37.3 (adjacent pairs +0.9 / -0.7 in r1 / r2, -1.9 for the first: within the Pb runs' own 38.0-41.1 spread);
  IOP ms per 5 s (EE thread, inline) 410 / 420 vs Pb 451 / 405 (r1's 33a: 441 like Pb), runCycles calls per 5 s
  ~5 k vs 17-209 k, playback rate <= 1.0004-1.0009 vs <= 1.0046. Restored update_iopn32b, read back 94edb759....
- **New default update_iopn33b**: gow2-switch fast-forwarded to 59304cf (merge-only: IOP files + ps2_iop_thread.cpp);
  CURRENT_DEFAULT committed first (8547ab0), then installed by the restore-only session `inst` (port/iopn33/inst.log):
  main md5 read back d1b70cc731fdb4fe4aa4d086c9163391; SD switch/gow2: log.txt, log_prev.txt, users, lang.
  update_iopn33a package / ELF deleted (superseded); ELF /root/elf_update_iopn33b.elf kept (the default's).
- Open / next ([iop-native.md](iop-native.md) "Remaining" item 2, "Next steps"): direct dispatch in the run loop under
  PS2X_IOP_NO_IRX, RPC servers as direct handler calls, boot on the audio clock, the threads' guest CPU state / stacks
  -> plain C++ state. The 0x105c0 contention was never seen in a native run (lock waits 0 in all 14 console runs and on
  the PC); the wait is in place for it. PC out/build of ext/PS2Recomp-iop reconfigured back to PS2X_IOP_IRX=ON (the
  oracle default; port/iopn33/b3 = the OFF build of 59304cf's PC side).
- Scripts (not in git): port/iopn33/ (runcon.sh AGENT=gow2-iopn33, waitrun.sh, rsum.sh, soak1.sh, run1.sh, t1.sh,
  pcbuild2.sh IRX=ON|OFF: reconfigures ext/PS2Recomp-iop/out/build, now ON).

## VU1 worker: structural levers measured on the recordings - none reaches 15 % (agent gow2-nat32, 2026-11-14) - handoff
CURRENT_DEFAULT when this section was started: update_iopn33b (unchanged by me). Details: [profile.md](profile.md)
section 12 (breakdown, core loads, choice), [vu1.md](vu1.md) "Optimization 7" (method, tables). Worktree
**ext/PS2Recomp-nat32, branch `gow2-nat32`** = gow2-switch 59304cf, **no commits** (no runtime change: nothing to merge).
- **Breakdown** (fight, console sampler run port/nat30/p1, same worker code family): job 20.97 ms/f = per-vertex kernels
  ~10.0 (48 %), set-up ~2.7 (13 %), VIF walk + unpacks ~2.3 (11 %), run glue ~1.4 (7 %), memmove 1.35 (6 %: kick copy
  ~0.6, pushes ~0.4), hand-off / other ~0.8; condvar wait 1.33 outside. Core 3 (GSStage) ~12.5 ms/f of work, ~35 % free.
- **Second executor (re-evaluated on the typed carried state)**: footprints (input region + header buffer) proven on
  17 786 / 18 000 runs (tools/vu1/pkt/partest.cpp), but 80-92 % of consecutive runs share the header buffer and pass
  values through its bookkeeping words (0.x, 69, 79-85), and the slots repeat every 3 runs. Schedule simulation
  (tools/vu1/pkt/parsim.py): implementable hazards -3 .. -8 % at core 3's free time, -20 .. -24 % only with a whole free
  core at no cross-core cost; oracle per-word hazards -11 .. -18 %. Not built.
- **Memo of runs**: 0 hits with byte-identical inputs (three key forms). 15 % (fight) / 32 % (gameplay g2) of the
  larger runs repeat the previous frame's packets, with inputs that differ in unread header rows / lanes: an exact
  memo needs per-kind read sets. VIF / unpack on another core: the pre-decoder's cross-core cost. Kick copy: the
  in-place outputs are carried (<= 3 %).
- **No default change, no console session** (nothing to measure; console, lock and SD untouched).
- **Next** (fresh agent, in order of expected gain): (1) exact frame-coherence memo with per-kind read sets (proof per
  kind as partest's footprint check, store on the second sighting; fight upper bound ~-8 %, gameplay more); (2) a GS
  frontend fast path for the packet path's packet shapes (GSStage processGIFPacket 8 ms/f) to free core 3; (3) per-object
  set-up reuse under a header-buffer generation (~5 %). 50 fps in fights also needs GameThread (18.6 ms/f) and the EE <->
  worker idle (2 ms/f) down.
- Tools (not in git except tools/vu1/pkt/*): port/nat32/ (nat31's scripts renamed: sync.sh -> /root/g2pk32, harness
  pkx32; par/ the PAR_TRACE traces). WSL: /root/g2pk32 (29 MB), /root/vu1h/*_pkx32. No Switch build, no ELF / package.

## IOP: the IOP's cost on the EE thread -25 % (byte overlay, word-indexed tables, audio-only EE batch) (agent gow2-iopn34, 2026-11-14) - handoff
CURRENT_DEFAULT when this section was started: update_iopn33b.
- **Where the IOP time went** (update_nat29i sampler, fight; [iop-native.md](iop-native.md) "The IOP's cost on the EE
  thread"): the native handlers' per-byte `std::unordered_map` overlay (`Engine::r8` 1.31 % of GameThread + malloc /
  free / mutex behind it: gow2-nat29's note), inline mixing in `SoundEngine::sync` 1.36 %, the inline scaffolding
  (runInline / audioGrant / audioDeficit / runCycles / serviceDue / accrual ~2.2 %), hash lookups ~0.1 %.
- **Code** (ext gow2-iop 982d175; gow2-switch fast-forwarded to it, merge-only: IOP files + ps2_iop_thread.*):
  `IopByteOverlay` (open addressing, buffers recycled per thread) for 989snd's Engine / SMPD's XMem / shadows / seeds;
  override and import-stub tables indexed by word address; `reached()` keyed by literal; RPC send buffer reused;
  timrman `m_nextDue`; inline audio-only clock: EE batch `GOW_IOP_AUDIO_BATCH` (default 8192 IOP cycles, 0 = 512 as
  before) and no lock / grant / run while the device has requested no new frames (same IOP time).
- PC (IRX=ON, silent, port/iopn34/battq.log): inline x2, inline old batch, IOP thread, movie: 0 989 ERROR,
  missing_audible 0, irx_reached 0, 4 VPK headers, rate as before; shadow snd989 + SMPD 180 s: 0 mismatches. A first
  build hung at boot (overlay `clear()` broke linear-probe chains, stale slots in recycled tables): fixed (clear newest
  first), randomized overlay-vs-unordered_map test with ASan/UBSan 0 differences.
- **update_iopn34a** (gow2-iopn34-sw = gow2-switch 982d175, main md5 5afd8f33038196f0835de8711e10e12a): **check r1
  `M M 1 2 3 1b Pb Pb 1b` passed** (handheld, FTP, 21:00-22:05; port/iopn34/r1, not in git; Pb = update_iopn33b):
  ACCEPT ok x7, irx_reached=0 / 0 IRX windows, 0 989 ERROR / OUT OF DATA, missing_audible 0, movie ended=1 x2, save
  run1 / Load run2 / migrated card run3 -> gameplay (load_5 shots), native save store; fight fps 1b 41.6 / Pb 41.0 /
  Pb 38.9 / 1b 40.4 (run1 39.9); **IOP per 5 s on the EE thread in fights (t >= 105 s): `[IOP:native]` time total
  323 / 323 vs Pb 431 / 433 ms (-25 %), `[gow-perf]` iop_ms 351 / 356 vs 595 / 585 (-40 %)**; movie iop_ms 110 / 112
  (gow2-iopn33's r2: 162 / 174). Restored update_iopn33b (read back d1b70cc7...).
- **New default update_iopn34a**: CURRENT_DEFAULT committed first (f9dd7cf), installed by the restore-only session
  `inst` (port/iopn34/inst.log): main md5 read back 5afd8f33038196f0835de8711e10e12a. SD switch/gow2 after it: log.txt,
  log_prev.txt, users, lang **and pcs_GSWorker.txt (1.2 MB, a sampler file from another agent's run, not deleted)**.
  ELF /root/elf_update_iopn34a.elf kept (the default's).
- Not done / open ([iop-native.md](iop-native.md) "Remaining" item 2): RPC calls already reach the native server in
  the first run-loop step (no thread wake); the remaining settle is the ordering the game relies on (kept). Boot on
  the audio clock needs the EE's bind / first 989snd call to wait for the server's registration (the `989 ERROR 86`
  case) instead of the stub service; the threads' guest CPU state / stacks -> C++ state is a kernel refactor with no
  measurable cost left behind it. Biggest IOP item left on the EE thread: the inline mixing in `SoundEngine::sync`
  (the SoundMix worker on core 0 mixes only part of the samples; a register read forces the rest inline).
- Scripts (not in git): port/iopn34/ (pcbuild2.sh, batt.sh PC battery, runcon.sh / waitrun.sh AGENT=gow2-iopn34,
  rsum.sh, iopms.sh = fight fps + IOP ms per run). PC out/build of ext/PS2Recomp-iop left at PS2X_IOP_IRX=ON.

## IOP: mixer lanes (no inline mixing on the EE thread), boot on the audio clock (agent gow2-iopn35, 2026-11-14) - handoff
CURRENT_DEFAULT when this section was started: update_iopn34a.
- **Why the EE mixed** ([iop-native.md](iop-native.md) "Mixer lanes, boot on the audio clock"): structural, not core 0
  being full: 989snd reads ENVX / NAX ~40 000 times per 5 s and every read needed the mix up to it, so the EE mixed
  ~170 000 of 240 000 samples per 5 s even on the PC; console (update_iopn34a fight): + 50-107 ms per 5 s waiting for
  the worker's running batches.
- **Code** (ext gow2-iop 4440098, 5d00b48, fb40159): SoundEngine front lane (control state only, answers the reads on
  the caller) + back lane (the SoundMix worker mixes from a queue of the writes stamped with the sound clock, handed
  with try_lock every GOW_SOUND_BATCH = 256 samples; Switch runtime 32 -> 256); mixBlock (voice by voice, same sums);
  boot on the audio clock (default, GOW_IOP_BOOT_CLOCK=ee = before) with the bind to 989snd running IOP time until its
  server registers (the 989 ERROR 86 case, reproduced with GOW_IOP_BIND_WAIT_MS=0). Checks: GOW_SND_LANE_CHECK=1
  (1.2 M reads, 0 mismatches), GOW_SND_MIX_CHECK=1 (7 M samples, 0 mismatches).
- PC (IRX=ON, silent, port/iopn35/batt_a/b/c.log): inline / old batch / IOP thread / GOW_SOUND_THREAD=0 / movie /
  shadow: 0 989 ERROR, missing_audible 0, irx_reached 0, shadow 0 call mismatches; inline samples 0, waits 0; IOP time
  on the EE thread `[IOP:native]` total 110 -> 66 ms per 5 s.
- **update_iopn35a** (lanes only, gow2-iop 5d00b48, main md5 fc0510ef3cfbb967253912582389cebc): check r1 `M M 1 2 3 1b
  Pb Pb 1b` passed (port/iopn35/r1, not in git): ACCEPT ok x7, 0 IRX, 0 989 ERROR / OUT OF DATA, missing_audible 0,
  movie ended=1 x2, save / Load / migrated card; fight fps 1b 44.1 / 41.0 vs Pb (update_iopn34a) 39.7 / 38.8; IOP per
  5 s on the EE thread in fights: `[IOP:native]` total 158-162 vs 312-326 ms (-50 %), `[gow-perf]` iop_ms 226-227 vs
  334-350; movie iop_ms 99-100 (iopn34: 110-112); mixer thread on core 0 400-614 ms per 5 s (wall), waits 0. Restored
  update_iopn34a (read back 5afd8f33...). Not installed (superseded by 35b).
- **update_iopn35b** (35a + boot clock + mixBlock, gow2-iop fb40159 = gow2-switch fb40159 (fast-forward, merge-only),
  main md5 cd8942d65e867ef9b9f08eed06c048bf): **check r2 `M M 1 2 3 1b Pb Pb 1b` passed** (00:04-01:00, port/iopn35/r2):
  ACCEPT ok x7, 0 IRX, 0 989 ERROR / OUT OF DATA, missing_audible 0, movie ended=1 x2, save / Load / migrated card ->
  gameplay (load_5 shots), `bind wait: registered after 1.0 ms` in every run; fight fps (fightsum) 1b 43.2, run1 41.9
  vs Pb 40.4 (1b_2 / Pb_2 had no worker-bound windows; all windows from t >= 110 s: 1b 47.0 / 48.1 vs Pb 42.3 / 48.0);
  **IOP per 5 s on the EE thread in fights: `[IOP:native]` total 155-164 vs Pb 322-327 ms, `[gow-perf]` iop_ms 218-234
  vs 348-354, sync waits 0 vs 608-772 ms**; SoundMix worker 281-381 ms wall per 5 s (35a 381-516). Restored
  update_iopn34a (read back 5afd8f33...).
- **New default update_iopn35b**: CURRENT_DEFAULT committed first (91d8d0d), installed by the restore-only session
  `inst` (port/iopn35/inst.log, 01:58): main md5 read back cd8942d65e867ef9b9f08eed06c048bf. SD switch/gow2 after it:
  log.txt, log_prev.txt, users, lang and pcs_GSWorker.txt (another agent's sampler file, not deleted). ELF
  /root/elf_update_iopn35b.elf kept (the default's); my 35a ELF / package deleted.
- Not done: task 3 (IOP threads' `IopCpuState` / guest stacks -> C++ state): 246 references across the kernel HLE and
  the import modules, no measurable cost behind it, not safely verifiable in this session; left for a later agent.
- Scripts (not in git): port/iopn35/ (pcbuild2.sh, batt.sh, run1.sh, runcon.sh / waitrun.sh AGENT=gow2-iopn35,
  rsum.sh, iopms.sh). PC out/build of ext/PS2Recomp-iop left at PS2X_IOP_IRX=ON.

## VU1 worker: exact memos - the later tags' set-up (tagT) and whole runs frame to frame (agent gow2-nat33, 2026-11-15) - handoff
CURRENT_DEFAULT when this section was started: update_iopn34a; then update_iopn35b (gow2-iopn35's install). Unchanged by
me. Details: [vu1.md](vu1.md) "Optimization 8", [profile.md](profile.md) section 13. Worktree **ext/PS2Recomp-nat33,
branch `gow2-nat33`** (from gow2-switch 59304cf; head 73ed95c; my files: ps2_vu1_pkt.inl, ps2_vu1_pkt_setup.inl,
ps2_vu1_pkt_memo.inl (new)); build branches `gow2-nat33-sw` / `-swb` / `-swc` (0bd28e8) = gow2-switch 982d175 +
gow2-nat33 (merge commits). Switch `GOW_VU1_MEMO33` = bits: 1 tagT memo (default on in the branch), 2 run memo (default
off), 8 verify (every run-memo hit / store also run and compared), 16 / 32 tools.
- **Task 1, tagT set-up memo** (`tset::TagRec` / `TagCache`): tagT's expensive results (ERLENG, second matrix, light rows,
  scaled rows) taken from an entry per header buffer and matrix offset when their inputs are the same bits. Exact: x86 +
  aarch64 full checks (CARRYPOISON; KCHECK stag compares every memoized tagT with the Op oracle; kself replays), three
  planted errors caught. Hits 70-72 % of tagT calls (recordings), 71.6 % on the console. **Measured: tagT -11 % (sampler
  a3, same binary: 532 -> 472 ns per run in the fight), worker busy ~-0.5 % at best; gpvu gameplay VU per run 9.054 /
  8.984 (on) vs 9.068 / 9.012 (off), i.e. within the spread. Not a default candidate** (tagT's cost is spills / stores,
  not the reused products: profile.md section 13).
- **Task 2, run memo** (`vu1pkt::memo`): read set per kind from per-word scans (tools/vu1/pkt/memoscan.cpp), **proven on
  43 434 runs of 12 recordings** (memorule.cpp: complement with 4 patterns + equal-key test, 0 differing), pktcheck with
  the memo on 0 differing, verify mode 0 mismatches, x86 + aarch64 full checks with the memo on. Hit potential: only
  kind 2's repeats have equal read-set bits, ~4 % of the packet path in the fight (memotest: 8 % of the time repeats
  but with other read bits). **Measured +10 % VU per run on the console (a2: memo 3 9.980 / 10.007 vs 1 9.054 / 8.984):
  the stores (16 KB copy, word-wise poison / diff, allocation per second sighting) outnumber the hits. Off.**
- Console sessions (handheld, FTP, all `ACCEPT ok`, each restored the CURRENT_DEFAULT of the moment with md5 read-back;
  port/nat33/a1-a3, not in git): a1 update_nat33b `1b 1x 1x 1b` (restored update_iopn34a 5afd8f33...), a2 update_nat33c
  `1b 1x 1y 1y 1x 1b`, a3 update_nat33c sampler `1x 1b` (both restored update_iopn35b cd8942d6...). SD switch/gow2 at the
  end: log.txt, log_prev.txt, users, lang. The stray `pcs_GSWorker.txt` (another session's) was appended to by a3's
  first run and deleted with that run's pull (its 65 windows split off by the time reset: a3/run1x_clean). My packages
  update_nat33a-c and their ELFs deleted.
- **No default change, no merge request.** Note: /root/elf_update_iopn34a.elf was 0 bytes at 23:56 (not my scripts).
- **Next** (fresh agent): tagT (~4.9 % of the worker in fights) with fewer spills / stores (768-byte frame; group the
  outputs in registers); a run memo only pays with a store far cheaper than a run (footprint-only copy, SIMD lane masks,
  store on the third sighting) and is capped at ~4 % of the packet path in fights; pathA (0.73 ms/f) has equal inputs in
  41-62 % of its calls but its expensive part is a few calls among ~40 short dependent operations (not done).
- Tools: tools/vu1/pkt/memotest.cpp (repeats by time), memoscan.cpp (per-word read scan), memorule.cpp (read-set proof,
  hit rate; .vifr and .rec), in git. Scripts (not in git): port/nat33/ (console_hw.sh = port/hw's (redacted) + phases
  1x / 1y, runcon.sh / waitrun.sh AGENT=gow2-nat33, memo.sh, memochk.sh, rulerec.sh, probe.sh (the -DVU1PKT_PROBE33
  probe, patch in my scratch only), bench.sh, syms*.sh, mksyms.sh, annrun.sh, sdclean_pcs.sh, cmpprof.py, annot.py).
## IOP threads without the R3000 model (agent gow2-iopn36, 2026-11-15) - handoff
CURRENT_DEFAULT when this section was started: update_iopn35b. Plan: [iop-native.md](iop-native.md) "The IOP threads
without the R3000 model: plan" (6 steps). Work in ext/PS2Recomp-iop (gow2-iop); scripts port/iopn36/ (not in git).
- **Steps 1 + 2** (ext gow2-iop 18ec947, [iop-native.md](iop-native.md) "Steps 1 + 2 done"): no R3000 model in the
  shipped build - `IopContext` (args, results, gp, sp, ra, pc) instead of the register file / cop0 / delay slots, the
  interpreter not built. PC: IRX=ON battery + NO_IRX soak passed, IOP RAM at cmd 0x00 identical. **update_iopn36a**
  (main md5 f562926267345dd5efa5112b40aaef2a): **check r1 `M M 1 2 3 1b Pb Pb 1b` passed** (02:49-03:45,
  port/iopn36/r1, not in git): ACCEPT ok x7, irx_reached 0, 0 989 ERROR / OUT OF DATA, missing_audible 0 in every test
  run, movie ended=1 x2, save / Load / migrated card -> gameplay (load_5 shots), `bind wait: registered after 1.0 ms`;
  fight fps 1b 45.1 / 45.7 vs Pb 42.0 / 42.8; IOP per 5 s on the EE thread (fight) `[IOP:native]` total 154-156 vs
  159-166 ms, `[gow-perf]` iop_ms 222-227 vs 227-235 (no change expected: a refactor); Pb_2 (the default) had one 5 s
  window with 594 missing audible samples. Restored update_iopn35b (read back cd8942d6...). Not installed (36b).
- **Front lane by stretches** (ext gow2-iop 8472cef, the iopn35 follow-up): the control steps (pitch, envelope) run
  to the next block decode / envelope tick at once; exact (163 M voice-samples, 1.03 M lane reads, 0 mismatches); PC
  front lane 18-29 -> 3.4-6.4 ms per 5 s. **update_iopn36b** (36a + this, main md5 ad010bacc1c2a8fc2ab4abc557452789):
  **check r2 `M M 1 2 3 1b Pb Pb 1b` passed** (03:45-04:41, port/iopn36/r2): ACCEPT ok x7, irx_reached 0, 0 989 ERROR /
  OUT OF DATA, missing_audible 0 in every run (Pb too), movie ended=1 x2, save / Load / migrated card -> gameplay
  (load_5 shots); **IOP per 5 s on the EE thread in fights: `[IOP:native]` total 95-97 vs Pb 152-161 ms (-38 %),
  `[gow-perf]` iop_ms 165-176 vs 210-227 (-22 %)**, movie iop_ms 90-95 (36a 100-103); front lane (`[snd-ctrl] time`)
  10-18 ms per 5 s in fights; fight fps over all windows from the 23rd 1b 39.3 / 48.4 vs Pb 43.7 / 41.0 (VU1-bound
  fights, +-4 fps spread; r1: 47.6 / 48.0 vs 43.4 / 45.3). Restored update_iopn35b (read back cd8942d6...).
- **Merged**: gow2-switch fast-forwarded fb40159 -> 8472cef (= gow2-iop; only my IOP / sound-engine files).
- **New default update_iopn36b**: CURRENT_DEFAULT committed first (2995f22) after gow2-nat34's session, installed by
  the restore-only session `inst` (port/iopn36/inst.log, 05:35): main md5 read back ad010bacc1c2a8fc2ab4abc557452789.
  SD switch/gow2 after it: log.txt, log_prev.txt, users, lang. ELF /root/elf_update_iopn36b.elf and package
  port/switch/out/update_iopn36b kept (the default's); my 36a ELF / package and PC exe copies deleted.
- Not done: steps 3-6 of the plan (threads as C++ bodies, imports with C++ signatures, dead guest stacks, no sp / ra /
  pc); the ~95 ms per 5 s left on the EE thread in fights are the native handlers (989snd's Engine / tick, SMPD).
- Scripts (not in git): port/iopn36/ (pcbuild2.sh, batt.sh, chk.sh, dumprun.sh + cmpram.py, syn.sh (g++ syntax check of
  every ps2xIOP TU, NO_IRX or not), build_sw.sh, runcon.sh / waitrun.sh AGENT=gow2-iopn36, rsum.sh, iopms.sh,
  fpsall.sh, install.sh). PC out/build of ext/PS2Recomp-iop left at PS2X_IOP_IRX=ON.

## VU1 worker: re-profile after the mixer lanes, guarded statics off the run path (agent gow2-nat34, 2026-11-15) - handoff
CURRENT_DEFAULT when this section was started: update_iopn35b. Worktree **ext/PS2Recomp-nat34, branch `gow2-nat34`** (from
gow2-switch fb40159). Scripts port/nat34/ (not in git: nat33's renamed, prof.sh's console tools through
port/hw/redact_run.py, symprof.py, ldar.sh, ann.sh, rep.py).
- **Re-profile p1** (installed update_iopn35b, b1 plain + s1 sampler; [profile.md](profile.md) section 14): fights are
  GSWorker-bound alone (b1 96 %, 24.3 ms/f, 39.5 fps; s1 93 %, 42.5 fps); GameThread 66-72 % (IOP 1.1 ms/f, the rest of
  its wait is the VBlank pacing), GSThread 68-81 %, core 3 ~30 % free. Default restored, read back cd8942d6...
- **Change 1** (ext gow2-nat34 cf6b686): the worker's env switches as plain globals read on first use (2 % of the
  worker's samples on guard LDARs + 0.41 ms/f in out-of-line accessors). Pure refactor of when the environment is read:
  no env off switch possible (the A/B is binary against the default).
- **Change 2** (ext gow2-nat34 e9efb80): the set-up groups (secondMatrixV / lightRows3V / scaleRows4V) with only their
  BoundOps path inline, the FastOpsF / FastOps / exact redo paths in one cold out-of-line `...VFull` (the whole group
  again from its by-value inputs: same results); `GOW_VU1_SET34=0` = always VFull. tagT 15.5 -> 4.4 KB, pathA 16.3 -> 7.0
  KB (aarch64 harness object vs the Switch ELF of change 1).
- Exact (changes 1 + 2): full.sh both CARRYPOISON (x86 + aarch64): pktcheck / KCHECK / FORCE_DECLINE 0 packets / carried
  differing, reccheck 181, kself 100000 / 0. Planted: lightRows3V's hot path with row m0 for row 1 caught (g1: 105 packets,
  1288 runs' carried state); the last FMAC's MAC source (scaleRows4V raw = row 2) not observable on the recordings
  (nothing reads those flags before the next FMAC). KCHECK cannot see the groups (the Op oracle shares them).
- Builds (JOBS 2): update_nat34a = change 1 (main 806ae16f...), update_nat34b = changes 1 + 2 (main 84e42b3a...).
- **Incident**: my nat34a build's prune_elf.sh removed /root/elf_update_iopn35b.elf (the default's ELF; the package in
  port/switch/out/update_iopn35b is intact, md5 cd8942d6...): a 0-byte elf_update_iopn34a.elf and iopn36's two ELFs took
  the newest-4 slots. prune_elf.sh fixed (51264ec): the CURRENT_DEFAULT's ELF is never pruned, empty ELFs take no slot.
  The default's symbols survive as port/nat34/syms_update_iopn35b.txt.gz (made before the prune).
- **Change 3** (ext gow2-nat34 4414121): the buffered kernels' tag (tv::tagT for the kernels with a bound proof: Skin,
  Lit, Ad23) with only the BoundOps loop inline, FastOpsF / FastOps and the exact redo in one cold out-of-line lambda (same
  choice and order). BoundOps takes 95-98 % of the tags on the recordings (f1: skin 2649 / 150, ad23 2098 / 36, lit 1933
  / 0; probe in the harness only). Switch ELF: tagT<Skin> 12.2 -> 3.9 KB, <Lit> 9.9 -> 3.6, <Ad23> 12.0 -> 4.1 (+ the cold
  lambdas). Exact: full.sh both CARRYPOISON 0 differing, reccheck 181, kself 0; planted (the cold lambda doing nothing)
  caught: f1 84 / g2 280 packets differ, KCHECK ad23 / f46 differences. No env switch (the inline copies would have to stay).
- update_nat34c = changes 1-3 (main 72c9785a...). Console session c1 queued (`1b Pb Pb 1b 1x 1y`; 1x GOW_VU1_SET34=0, 1y
  sampler on GSWorker with memmove's callers) behind gow2-iopn36's sessions.
- My build script now prunes only my own ELFs (KEEP=99 for the shared prune_elf.sh, then the newest 2 of
  elf_update_nat34*): the shared prune in my nat34c build also removed /root/elf_update_iopn36a.elf (gow2-iopn36's,
  superseded by its 36b) before I noticed.
- **Console c1** (update_nat34c, handheld, FTP, `1b Pb Pb 1b 1x 1y`, port/nat34/c1, not in git; all `ACCEPT ok`; restored
  update_iopn35b, read back cd8942d6...). gpvu gameplay segment (same path every run), us per VU1 run vu + vif:
  **1b 8.316 + 1.598 = 9.91 / 8.337 + 1.538 = 9.88 vs Pb 8.731 + 1.552 = 10.28 / 8.695 + 1.608 = 10.30: -3.9 % (VU -4.5 %)**;
  fight segment (profsum t = 105-330 s) vu + vif per run 10.18 / 10.41 vs 10.83 / 10.84 (-5.0 %), worker 19.99 / 19.60 vs
  20.35 / 21.26 ms/f, **fight fps 47.2 / 48.0 vs 46.6 / 44.7** (runs per frame 1965 / 1883 vs 1880 / 1961). 1x (change 2
  off, `GOW_VU1_SET34=0`): gameplay VU 8.462, i.e. change 2 ~-1.6 % of VU, changes 1 + 3 ~-2.9 %. 1y (sampler, GSWorker,
  memmove's callers by `GOW_PC_SAMPLE_LR`): memmove 1.36 ms/f = the kick copy into the stage buffer (vector insert from
  runUnlit<N>) ~38 %, ps2_gs_stage::push <- GifArbiter::submitAndDrain (DIRECT / PATH2 packets) ~25 %, pathAChecked's SetA
  copies ~4 %, the rest small pieces.
- **Check c2** (update_nat34c, `M M 1 2 3 1b Pb`, port/nat34/c2, not in git): ACCEPT ok x6 test runs, 0 989 ERROR / OUT OF
  DATA, missing_audible 0, movie ended=1 x2, save (run1), Load slot 2 (run2) and the migrated card (run3) -> gameplay
  (shots); gameplay VU per run 1b 8.379 vs Pb 8.651. During c1 / c2 gow2-iopn36 made **update_iopn36b** (gow2-switch 8472cef)
  the CURRENT_DEFAULT, so c2's Pb and its restore were update_iopn36b (read back ad010bac...). update_nat34c lacks
  iopn36's IOP work: **not installed**. Merge build **gow2-nat34-sw f5c1285** = gow2-switch 8472cef + gow2-nat34 4414121
  (clean merge, commit-tree; my files only) -> update_nat34e, to be checked against update_iopn36b.

## IOP threads as native bodies, steps 3-6 (agent gow2-iopn37, 2026-11-15) - handoff
CURRENT_DEFAULT when this section was started: update_iopn36b. Plan: [iop-native.md](iop-native.md) "The IOP threads
without the R3000 model: plan". Work in ext/PS2Recomp-iop (gow2-iop); scripts port/iopn37/ (not in git: iopn36's renamed,
build_sw.sh prunes only its own ELFs).
- **Step 3** (ext gow2-iop 1466e3c, [iop-native.md](iop-native.md) "Step 3 done"): without the IRX code an IOP thread /
  call is a stack of native bodies (`IopContext::frames`), no pc / ra; the handlers' continuation (stay / continueAt /
  returnTo / jump) is one source for both builds (R3000 pc / $ra with the IRX code). PC NO_IRX: gameplay / IOP thread /
  movie 0 989 ERROR, irx_reached 0, missing_audible 0; IOP RAM at cmd 0x00 + 8 x cmd 0x0a byte-identical to the build
  before; IRX=ON oracle battery as before (shadows 0 mismatches), its whole IOP RAM identical. **update_iopn37a** (main md5
  197cb6a773cd143fbb23c0401a3b30ff): **console check r1 `M M 1 2 3 1b Pb Pb 1b` passed** (06:45-07:45, port/iopn37/r1):
  ACCEPT ok x7, irx_reached 0, 0 989 ERROR / OUT OF DATA, missing_audible 0 in every run, movie ended=1 x2, save / Load /
  migrated card -> gameplay (load_5 shots); fight fps (windows from the 23rd) 1b 45.1 / 46.2 vs Pb 45.2 / 43.7, `[gow-perf]`
  iop_ms 172 / 181 vs 178 / 169, `[IOP:native]` total 95 / 100 vs 98 / 96 ms per 5 s (a refactor: no change expected).
  Restored update_iopn36b (read back ad010bac...). Not installed (37b carries it).
- **Steps 4 + 5, partly** (ext gow2-iop cdf570a, [iop-native.md](iop-native.md) "Steps 4 + 5"): the fifth+ arguments of
  the native import / LIBSD calls as a C++ span without the IRX code (`IopStackArgs`), dead IRX frame stores not written;
  plus the Engine reads skip the overlay for lines it holds no byte of (PC tick 23 -> 16 ms per 5 s) and the RPC resume's
  getenv once. PC: NO_IRX 0 989 ERROR / irx_reached 0, RAM identical outside the stacks; IRX=ON identical, shadows 0
  mismatches. **update_iopn37b** (main md5 22f8e39af91dbcf2e74dca855d7a7511): check r2 stopped after its first phase
  (08:49-08:55, TERM: console_hw.sh restored the default, read back 18c0bc7c...): gow2-nat34 had made **update_nat34e** the
  CURRENT_DEFAULT meanwhile (ext gow2-nat34-sw f5c1285), which 37b lacks; deleted.
- **Merge** ext **gow2-iopn37-sw 71ed310** = gow2-nat34-sw f5c1285 + gow2-iop cdf570a (commit-tree; disjoint files: my 18
  IOP files, nat34's 8 VU / GS files) -> **update_iopn37c** (main md5 60c939914382891cee17a172a7fd002d): console check r3
  `M M 1 2 3 1b Pb Pb 1b` (Pb = update_nat34e, 08:55-09:50, port/iopn37/r3): ACCEPT ok x7, irx_reached 0, 0 989 ERROR /
  OUT OF DATA, movie ended=1 x2 with missing_audible 0, save / Load / migrated card -> gameplay, `[IOP:native]` total
  1b 85 / 89 vs Pb 95 / 95 ms per 5 s (tick 0x108c4 49-57 vs ~72 ms: the Engine read fast path), `[gow-perf]` iop_ms
  171 / 183 vs 174 / 175; but fight fps (windows from the 23rd) 1b 44.2 / 46.0 vs Pb 47.4 / 48.4 (VU / GS code identical
  to nat34e: same symbol sizes; within the +-4 fps run spread seen before, but lower in both pairs) and run1 (save
  screen) one 5 s window with 14 missing audible samples (level down to 1011 frames). Restored update_nat34e (read back
  18c0bc7c...). Extra pair **r4 `Pb 1b 1b Pb`** (11:03-11:40, port/iopn37/r4): ACCEPT ok x2, 0 989 ERROR, missing_audible
  0, fight fps 1b 49.2 / 47.0 vs Pb 45.1 / 45.1, `[IOP:native]` total 88 / 91 vs 96 / 96; over r3 + r4 the fight fps
  are equal (1b 46.6 vs Pb 46.5 mean of four), the IOP time on the EE thread lower. Restored update_nat34e (read back
  18c0bc7c..., after two FTP 451 retries).
- **New default update_iopn37c**: CURRENT_DEFAULT committed first (964dc01) after gow2-nat35's session, installed by the
  restore-only session `inst` (port/iopn37/inst.log, 12:37): main md5 read back 60c939914382891cee17a172a7fd002d. SD
  switch/gow2 after it: log.txt, log_prev.txt, users, lang. ELF /root/elf_update_iopn37c.elf and package
  port/switch/out/update_iopn37c kept (the default's); my 37a / 37b ELFs and packages deleted.
- Not done (next, [iop-native.md](iop-native.md) "Remaining", gow2-iopn37 paragraph): the rest of step 4 (typed imports
  instead of `callImport` by library name + ordinal with the register context), step 5 (parameter blocks passed by
  pointer, SMPD's boot frame tree, the request / loader frames, the Engine's sp-relative overlay frame; fb2b0a2 / 8cf0292
  on gow2-iop are PC-verified only and need a console check), step 6 (no sp). Perf: SMPD fn 0b in 989snd's batches
  (~100 ms per 5 s on the console's EE thread in fights) is the largest native cost, then the tick (~50 ms).
- Scripts (not in git): port/iopn37/ (pcbuild2.sh, batt.sh, run1.sh, dumprun.sh + cmpram.py, syn.sh, build_sw.sh (prunes
  only its own ELFs), runcon.sh / waitrun.sh AGENT=gow2-iopn37, rsum.sh, iopms.sh, fpsall.sh, install.sh). PC out/build of
  ext/PS2Recomp-iop left at PS2X_IOP_IRX=ON (built before GOW_PC_NOPAD existed: cherry-pick gow2-gpu6 b16842e + 49c6f6d
  before the next PC run).
- **Merged**: gow2-switch (gow2-nat34 had merged f5c1285 into it) fast-forwarded f5c1285 -> 71ed310 (= gow2-iopn37-sw:
  + my IOP commits through cdf570a; the PC-only fb2b0a2 / 8cf0292 stay on gow2-iop).
- **Step 5, the fill-done thread's locals** (ext gow2-iop fb2b0a2, PC only, not in update_iopn37b): its IRX frame words
  +0x28 .. +0x44 as C++ state without the IRX code; PC NO_IRX clean, IOP RAM identical; needs a console check. Also
  PC only: 8cf0292 (the request / SMPD loader threads' fifth-argument words for IRX callees not written, the SMPD
  loader's GetOtherData mode as a C++ stack argument).
- Console finding (37a, fight): native bodies on the EE thread per 5 s: 989snd batch 0x177c ~105 ms (90 % SMPD fn 0b),
  tick 0x108c4 ~72 ms ([iop-native.md](iop-native.md) "Perf found on the way").
- **Trial 4, measured slower, not kept** (ext gow2-nat34-c4 679ccf6, update_nat34d = changes 1-3 + 4 on fb40159): the set-up
  groups' cold calls by value (a Rows4 struct returned) so the caller's raw / acc / rows never have their address taken
  (tagT stored its MAC source `raw` to one stack slot 4 times). Console d1 (`1b Pb 1b`, Pb = update_iopn36b, port/nat34/d1):
  gameplay VU per run 8.420 / 8.527 vs Pb 8.596 (-1.5 %; update_nat34c measured 8.316 / 8.337 / 8.379, -3.9..4.5 %): the
  struct return and the by-value calls added more spills elsewhere (tagT 42 sp stores / 65 loads vs 48 / 50).
- **Check e1** (update_nat34e = gow2-nat34-sw f5c1285, main 18c0bc7c..., vs update_iopn36b; `M M 1 2 3 1b Pb Pb 1b 1y`,
  port/nat34/e1, not in git): ACCEPT ok x8 test runs, irx_reached=0, 0 989 ERROR / OUT OF DATA and missing_audible 0 in all
  9 runs, movie ended=1 x2, save (run1), Load slot 2 (run2), migrated card (run3) -> gameplay (shots). gpvu gameplay vu +
  vif per run **1b 8.495 + 1.552 = 10.05 / 8.461 + 1.586 = 10.05 vs Pb 8.716 + 1.579 = 10.30 / 8.603 + 1.556 = 10.16:
  -1.8 % (VU -2.0 %)**; fight (profsum t = 105-330 s) fps 44.6 / 46.9 vs 47.4 / 40.8, per run 11.41 / 10.50 vs 10.82 /
  10.89 us (fight content noise; runs per frame 1869 / 1926 vs 1847 / 2152). The merged build gains less than
  update_nat34c did against update_iopn35b (-3.9 %); update_nat34c against update_iopn36b in c2 / d1: -2.5..3.1 %; the
  rest is the merged binary's layout (same VU1 sources). 1y (sampler, 4 threads): fights still GSWorker-bound (94 %),
  GameThread 63 % (IOP 0.78 ms/f), GSThread 72 %.
- **New default update_nat34e**: CURRENT_DEFAULT committed first (56c080a), installed by the restore-only session `inst`
  (port/nat34/inst34e.out): main md5 read back 18c0bc7cefd884d7c26d6bf88556cedf. SD switch/gow2 after every session:
  log.txt, log_prev.txt, users, lang. WSL keeps /root/elf_update_nat34e.elf (the default's); my other ELFs / packages
  deleted (update_nat34a-d), harness copies /root/g2pk34h / g2pk34p deleted (/root/g2pk34 + pkx34 / pka34 kept).
- **Merge request**: gow2-nat34-sw f5c1285 into gow2-switch (a fast-forward from 8472cef; my files only:
  ps2_vu1_pkt.inl, ps2_vu1_pkt_vtx.inl, ps2_vu1_pkt_stream.inl, ps2_vu1_pkt_batch.inl, ps2_vu1_pkt_carry.inl,
  ps2_vu1_nat_lit.inl, gs/gs_stage.cpp, ps2_memory.cpp (gifDirectBuffer only)). Not merged by me (merge-only).
- **Next** (fresh agent): fights are still worker-bound (94-96 %), ~2-5 % short of 50 fps in light fights, ~20 % in heavy
  ones. Left on the worker (fight, ms/f): tagT<Lit> / <Skin> / Skin28 ~1.5 each (per-vertex FMAC chains near their floor;
  Skin28 still streams with FastOpsF / FastOps / exact inline per vertex: the same cold-path outlining as change 3 may
  help it), memmove 1.4-1.5 (kick copy ~38 %, DIRECT / PATH2 stage pushes ~25 %: one copy each, the chain buffer is
  reused), clipTagsT 1.3, tpart::run 1.2 (48 KB, per-op exact), tset::tagT 1.1 (ERLENG's sqrt + divide ~11 % of it),
  condvar (EE jobs) 1.2. By-value cold calls (trial 4) were slower: GCC's spills move rather than vanish.
- **Merged** (coordinator OK): gow2-switch fast-forwarded 8472cef -> **f5c1285** (= gow2-nat34-sw, tree identical to update_nat34e's, the default).

## VU1 worker: code layout, cold paths, the particle program's clean values (agent gow2-nat35, 2026-11-15) - handoff
CURRENT_DEFAULT when this section was started: update_nat34e. Worktree **ext/PS2Recomp-nat35, branch `gow2-nat35`** (from
gow2-switch f5c1285). Scripts port/nat35/ (not in git: nat34's renamed; runcon.sh through port/hw/redact_run.py;
console_hw.sh phase `2b` = a second test build UPD2; mkorder.py, mksymsm.sh, fnstat.sh, a2l.sh / a2l2.sh, bucket.py).
- **Layout** (ext 11937da, a6d38f1): the console sampler profile's hot functions packed at the start of .text in profile
  order (GSWorker 140 functions / 615 KB, GSStage, GSThread, GameThread 95 %: 905 sections, ~10 MB), by
  `ld --section-ordering-file` (binutils 2.46; every function has its own section through -ffunction-sections; .crt0 kept
  first or the entry moves) = `switch/hot_order.ld` from `port/nat35/mkorder.py` on update_nat34e's run e1/1y; CMake
  `PS2X_SWITCH_HOT_ORDER`. Same object code, only addresses. No env switch possible. GCC emits no `.cold` parts without
  a profile; nat34's cold lambdas already sit in .text.unlikely. update_nat35a = layout only (main d6ca8b1c...).
- **Code** (ext 097df40, e565bcf): clipTagsT's fast cull strip on copies of the pipe / rows whose address is never taken
  (they went by reference to the out-of-line stripExact: memory-resident, reloaded after every byte store through d),
  cull::run always inline (it went out of line in update_nat35b, the store hook then an indirect call); Skin28's stream loop
  with only the FastOpsF step inline (FastOps / exact redo in one cold lambda on copies; fastIn inline): tagT<Skin28> 11.6
  -> 8.2 KB + a 2.2 KB cold lambda; the particle program (tpart) with its clean values typed (C / CM<M>: n() of a clamped
  result is the value itself, mat0-3 / proj normalised once per run, the seed kept normalised, loaded values normalised
  once): tpart::run 48.5 -> 45.5 KB. Plus `GOW_CHAIN_STREAM_FIRST_KB` (ext eb66abd; default = the piece size, unchanged).
  x86 pktcheck + KCHECK 0 differing; planted sprite lane error caught by KCHECK part (9 / 17 / 16 runs).
  update_nat35c = all of it (main c779df55...).
- **Cold fallbacks** (ext 211a11d): `VU1N_COLD` (noinline + cold) on maddExact, maddExact1, fcarExact, cull::stripExact,
  Undo::logFull. update_nat35d = layout + all code changes (main 22c13db7...). full.sh both CARRYPOISON on nat35c and
  nat35d: 0 packets / carried differing, reccheck 181, kself 100000 / 0.
- **Console s1** (09:50-10:50, `1b Pb 2b 1x 2b Pb 1b 1x`, 1b = update_nat35d, 2b = update_nat35a (layout only), 1x = nat35d
  + GOW_CHAIN_STREAM_FIRST_KB=16; port/nat35/s1, not in git; ACCEPT ok x6, restored update_nat34e, read back 18c0bc7c...).
  gpvu gameplay vu + vif per run: **2b (layout) 9.94 / 9.97, 1b 9.98 / 9.97, 1x 9.93 / 9.97 vs Pb 10.06 / 10.05: layout
  -1.0 %, the code changes ~0 on top** (clipTagsT / Skin28 / tpart / cold hints: no measurable gain), chain-first ~0.
  Fight (lhsum.py, windows by runs/frame >= 2000 = heavy; content differs per run): light fps 2b 48.9 / 48.2, 1b 46.6 /
  44.2, 1x 49.1 / 49.3, Pb 45.6 / 48.4; heavy 2b 44.6 / 44.6, 1b 42.0 / 38.9, 1x 45.9 / 44.0, Pb 42.7 / 40.7.
  So the merged-vs-branch gap of nat34 was layout: with the hot functions packed the same sources run ~1 % faster.
- Merge build **gow2-nat35-sw 0bd2c05** = gow2-switch 71ed310 + gow2-nat35 211a11d (clean) -> update_nat35e (main
  b33a3283...). **Check e1 passed** (`M M 1 2 3 1b Pb Pb 1b`, Pb = update_nat34e, port/nat35/e1, not in git): ACCEPT ok x7,
  irx_reached=0, 0 989 ERROR / OUT OF DATA and missing_audible 0 in all 9 runs, movie ended=1 x2, save (run1), Load slot
  2 (run2) and the migrated card (run3) -> gameplay (load_5 shots); restored update_nat34e (read back 18c0bc7c...).
  Gameplay vu + vif per run **1b 9.93 / 9.92 vs Pb 10.03 / 10.02 (-1.0 %)**; fight light fps 49.7 / 49.7 vs 47.9 / 44.9,
  heavy 44.7 / 43.4 vs 43.6 / 43.0. During e1 gow2-iopn37 made update_iopn37c (= gow2-switch 71ed310, update_nat35e's
  base) the CURRENT_DEFAULT: pair e2 (`1b Pb Pb 1b` against it) before any install.
- **Pair e2** (update_nat35e vs update_iopn37c, port/nat35/e2, not in git; ACCEPT ok x2, 0 989 ERROR / OUT OF DATA,
  missing_audible 0; restored update_iopn37c, read back 60c93991...): gameplay vu + vif **1b 9.91 / 9.93 vs Pb 9.91 /
  9.95: -0.1 %, no gain**. update_iopn37c (same sources as update_nat35e minus gow2-nat35) already runs as fast as the
  ordered layout: the -1 % against update_nat34e was a layout difference between binaries, which the hot-function order
  fixes in place (no lottery from later merges) but does not beat. Fight fps (light 48.3 / 49.1 vs 46.4 / 46.9, heavy
  46.9 / 45.4 vs 42.9 / 43.6) differ by content (1b had 2 / 5 heavy windows, Pb 27 / 17): not counted.
- **Result: not installed, no default change.** gow2-nat35-sw 0bd2c05 (= gow2-switch 71ed310 + gow2-nat35, clean) is
  available if the coordinator wants the deterministic layout (neutral in speed); not a merge request for speed.
  Kept: port/switch/out/update_nat35e, /root/elf_update_nat35e.elf; my other packages / ELFs deleted. SD switch/gow2:
  log.txt, log_prev.txt, users, lang.
- **Next** (fresh agent): the worker's kernels are limited by their live NEON values (register pressure), not by the
  spills these changes removed; layout is no longer a variable. What remains for fights is structural (vu1.md
  Optimization 7: per-kind read-set memo, a GS frontend fast path to free core 3).

## GPU meshes: feasibility study (agent gow2-gpu5, 2026-11-15) - handoff
- Study only (no code, builds or runs): [gpu-mesh.md](gpu-mesh.md). The mesh vertex data is static model data (WAD
  MESH objects = pre-built VIF packets in REF-only tag lists ending in RET, UNPACK targets = the three input slots;
  mogaika's format), so meshes can live in GPU vertex / index buffers with only the per-batch `Setup` constants sent per
  frame; GS side gets one in-order mesh command per batch. Estimate after phases 1-3: worker ~24 -> ~15-16, GSStage
  ~15 -> ~6-8, GSThread ~17-19 -> ~12-13, GPU 15.2 -> ~16 ms/f: fights ~50-55 fps (GameThread then limits).
- Next: phase 0 (PC tools only): `sendDmaChain` tag / REF-share / per-address hash census, and an OUTPOISON replay of
  the to-be-converted runs on the recordings; then phase 1 (Skin + Skin28 per object), `GOW_GPU_MESH`.

## GPU meshes: phase 0 census (agent gow2-gpu6, 2026-11-15) - handoff
- Results and design corrections: [gpu-mesh.md](gpu-mesh.md) section 6. **GO for phase 1.** Vertex streams are 99.91 %
  from REF blocks that never changed while loaded (610 s PC run: menus, intro scenes / movie, combat tutorial, arena
  fights). 0.00 % of the vertex-stream bytes come from a changed block. All UNPACK bytes together are 94.5 % stable; the
  rest is per-frame V4-32 data (Skin's bone palette 6 %, the winding kinds 8 / 13 almost entirely). OUTPOISON replay
  (f1 / g1 / g2, every kind but 254 / 255 converted): only the particle program reads converted data (the 8-qword quad
  q565..571 / q795..801, last written by lit, Skin28 or kind 3), plus one kind-3 state word (q930). Header windows must
  stay CPU-UNPACKed.
- Corrections: key per REF block {addr, qwc, hash} and route per run kind (60 % of the REF tags are not inside CALLed
  lists); skip only UNPACKs into the input slots; per-frame STROW + ROW-reading UNPACKs: shader constant or a CPU
  fallback (kind 3: 5 %, Skin / Skin28: < 0.1 %); materialise the particle quad for any kind; kinds 8 / 13 are dynamic.
- Ext worktree **ext/PS2Recomp-gpu6, branch gow2-gpu6** (from gow2-switch 71ed310), not merged. Commits: 7e2a891 / 317e164 /
  6d4790f `GOW_MESH_CENSUS=1`; 4fd7dc6 / 5fadf5c replay `GOW_VU1N_REPLAY_PAR_OUTPOISON` (+ the MSVC fix of the cold lambda
  in ps2_vu1_pkt_vtx.inl); **b16842e + 49c6f6d `GOW_PC_NOPAD=1`** (the PC runner opens no input device: glfwInit before
  InitWindow with dinput8 / xinput unloadable, rumble off; `[nopad]` lines; for every PC run while the user plays).
  PC build: `port/gpu6/pcbuild.sh` (its build folder was seeded from ext/PS2Recomp-iop's with the paths rewritten).
- Open (not covered): a level change that evicts and reuses mesh addresses (death / restart, area load); console:
  nothing run. Next: phase 1 (Skin + Skin28) with corrections 1-4 and 7.

## IOP imports as C++ functions, step 4 (agent gow2-iopn38, 2026-11-15) - handoff
CURRENT_DEFAULT when this section was started: update_iopn37c. Plan: [iop-native.md](iop-native.md) "The IOP threads
without the R3000 model: plan"; result: "Step 4 done". Work in ext/PS2Recomp-iop (gow2-iop); scripts port/iopn38/ (not
in git: iopn37's renamed; run1.sh sets GOW_PC_NOPAD=1; build_sw.sh JOBS=1 and prunes only its own ELFs).
- **PC tree**: gow2-gpu6 b16842e + 49c6f6d cherry-picked onto gow2-iop (d69a20c / 2aa9541, GOW_PC_NOPAD; PC only, not
  merged into gow2-switch). Shared PC build folder ext/PS2Recomp-iop/out/build left at PS2X_IOP_IRX=ON.
- **iopn37's PC-only fb2b0a2 / 8cf0292**: PC soak n0 (NO_IRX, gow2-iop 8cf0292 + NOPAD) gameplay inline / IOP thread /
  movie 0 989 ERROR, missing_audible 0, irx_reached 0; console-checked inside update_iopn38a (below).
- **Step 4** (ext gow2-iop b21b310): `IopImports` (native/iop_native_imports.h, `call.services.hle()`): the kernel /
  HLE imports the native code makes as C++ functions with C++ arguments (thbase, thsemap, intrman, sysmem, loadcore,
  sysclib, stdio, ioman, cdvdman, sifman / sifcmd, timrman), implemented on typed functions of the HLE modules that the
  IRX stubs' register dispatchers (IRX=ON only) call too; `callImport` gone, SMPD's reader / CD thread pieces carry a
  typed import id; printf / sprintf variadic arguments as a C++ list. Step-5 part: o32 stack words of the typed calls
  and SMPD's / 989snd's CreateSema / CreateThread blocks only with the IRX code. PC: NO_IRX n1 / n2 clean (0 989 ERROR,
  missing_audible 0, irx_reached 0, VPK 4 / 4 / 2), IOP RAM at cmd 0x00 + 8 x cmd 0x0a byte-identical to n0 (n1; but
  the timing byte 0x44f88) / outside the call stacks (n2); IRX=ON b1: shadows 0 call mismatches (the same 20
  interrupted-tick lines), RAM identical outside the stacks.
- **update_iopn38a** (ext gow2-iopn38-sw 0e6ea82 = gow2-switch 71ed310 + gow2-iop's IOP files through b21b310; main md5
  7187a192a4fa96ba8c6700d30b26077e): console check r1 `M M 1 2 3 1b Pb Pb 1b` vs update_iopn37c (13:49-14:47,
  port/iopn38/r1): ACCEPT ok x7, irx_reached 0, 0 989 ERROR / OUT OF DATA, missing_audible 0, movie ended=1 x2, save /
  Load / migrated card -> gameplay, `[IOP:native]` fight total 1b 86 / 86 vs Pb 84 / 87 ms per 5 s, fight fps (windows
  from the 23rd) 1b 46.3 / 47.5 vs Pb 42.6 / 47.5. Restored update_iopn37c (read back 60c93991...).
- **New default update_iopn38a**: CURRENT_DEFAULT committed first (e958a1a), installed by the restore-only session `inst`
  (port/iopn38/inst.log, 15:18): main md5 read back 7187a192a4fa96ba8c6700d30b26077e. SD switch/gow2 after it: log.txt,
  log_prev.txt, users, lang. ELF /root/elf_update_iopn38a.elf and package port/switch/out/update_iopn38a kept (the
  default's); the update_iopn37c package / ELF left as they were (the previous default's, not mine to prune).
- **Merged**: gow2-switch (gow2-lang3 had added 3c113e2, ps2xIOP/src/disc_source.cpp) fast-forwarded 3c113e2 ->
  336e648 (= 3c113e2 + my IOP files through b21b310; disjoint files). update_iopn38a lacks 3c113e2 (built on 71ed310).
- Not done (next, [iop-native.md](iop-native.md) "Remaining", gow2-iopn38 paragraph): the native LIBSD as typed calls
  (`callLibsd` / `iopNativeLibsdImport`: still by ordinal with the register context, LIBSD 23's attribute block), the
  remaining IRX-shaped stack data (CpuSuspendIntr state words, USec2SysClock clocks, sceCdRead's mode, 989snd's
  CreateSema blocks, SMPD's boot frame tree, the request / loader frames, the Engine's overlay frame), step 6 (no sp).
  Perf (not attempted): SMPD fn 0b in 989snd's batches (~100 ms per 5 s on the console's EE thread in fights), then the
  tick (~50 ms).

## GPU meshes: phase 1 Skin (agent gow2-gpu7, 2026-11-15) - handoff
- Built: `GOW_GPU_MESH=1` (Skin, kind 5) on ext **gow2-gpu7** (worktree ext/PS2Recomp-gpu7, head f45f881 = mesh path
  664b6c7..61b909a + merge of gow2-iopn38-sw + deko3d table). The worker caches each batch's input lanes in a GPU pool
  keyed by content hash and kicks a mesh command (A+D 0x7E) instead of the vertices; the GS backend draws it with
  `kVsMeshSource` (vertex pulling from SSBO 3). Details / tools / results: [gpu-mesh.md](gpu-mesh.md) section 7.
  Default off.
- PC verified: model vs exact kernel 0 deviation over ~40 M vertices (GOW_GPU_MESH_CHECK=1); cache ~100 % hits after
  load; ~1.5 M vertices per 10 s on the mesh path in fights; screenshots `port/gpu7/shots/ab4/*_side.png` (mesh | CPU |
  diffs) look right, differences are motion only.
- **Stopped**: the Switch build `update_gpu7a` (port/gpu7/build_sw.sh; private WSL copies /root/src-gpu7 and
  /root/gpu7-switch-build exist) was killed by the low-memory guard; not restarted (PC RAM critical, coordinator rule:
  one build at a time, -j1, >= 4 GB free). Console not used, no lock taken. No default change, no merge request.
- Next: rebuild `update_gpu7a` (JOBS=1) when memory allows; console A/B `port/gpu7/console_hw.sh update_gpu7a <dir>
  "1b 1x 1x 1b"` with EXTRA_ENV="GOW_DK_GPU_TIME=1" EXTRA_ENV2="GOW_GPU_MESH=1 GOW_DK_GPU_TIME=1" (profsum.py); then
  Skin28 (GPU clipping), a cheaper key, skipping the input UNPACKs.
- To clean when done: /root/src-gpu7, /root/gpu7-switch-build, /root/g2sw/inputs-gpu7 (if made), port/gpu6/rec,
  /root/g2gpu6, ext/PS2Recomp-gpu7/out (4.2 GB PC build).

## EE game code (agent gow2-ee1, 2026-11-15) - handoff
- Goal: GameThread < ~14 ms/f in heavy fights (60 fps). Ext worktree ext/PS2Recomp-ee1, branch gow2-ee1 (gow2-switch
  336e648 + gpu6 b16842e / 49c6f6d GOW_PC_NOPAD + 4fd7dc6's MSVC lambda fix); the EE work itself is in this repo
  (port/ee1/gow2_ee_native.cpp, gprcache.py, gen_xf.py), built in through the inputs (port/ee1/build_sw.sh). Merge-only.
- Profile on update_lang3b (profile.md 15): fight GameThread busy 15.9 ms/f = EE code 11.7, memmove 1.7, dispatch 1.3,
  VIF/DMA 0.9, IOP 0.6; ~36 % of the generated code's samples are guest-register traffic through R5900Context.
- Frame pacing (play.md): 60 fps game with a measured step (0x18A0E0, target word 0x2D80B8 = 60, confirmed on the
  console); "30 fps" on hardware is the VSync quantisation of slow frames. Nothing to force.
- Done (docs/ee-native.md): native 0x27CB48 / 0x27CC00, 0x18ADD0 countdown skip, register locals for 33 of the top 40
  generated functions, check mode GOW_EE_NATIVE=2 (0 mismatches in 186 716 checked calls on the console), A/B
  GOW_EE_NATIVE=0. **Console update_ee1b (md5 39f1ac7f...): fight GameThread -1.1 ms/f (busy 14.6 vs 15.8, max clocks),
  gameplay -0.9**; all phases ACCEPT ok; default restored (md5 read back). Candidate, not the default.
- Next: (1) full handheld check of update_ee1b (port/ee1/runcon.sh "U P M 1 2 3 1b Pb", default-clock pair) -> if it
  passes: CURRENT_DEFAULT line, install, read back, merge request; (2) per-function sampler A/B (s1 runs with
  GOW_PC_SAMPLE on both settings) to drop register locals where they spill (0x1759C0, 0x112380, 0x228F90 ...);
  (3) register locals in the recompiler itself for all functions (gprcache.py's rules as emitter options), the
  quiet-checkpoint accessor public in ps2_runtime.h (one full rebuild), more functions; (4) dispatchGuestBranch fast
  path for JAL to known functions (~0.5 ms/f).
- To clean when done: /root/src-ee1, /root/ee1-switch-build, /root/g2sw/inputs-ee1, /root/elf_update_ee1*.elf,
  port/switch/out/update_ee1*.
## GPU meshes: phase 1 on the console (agent gow2-gpu8, 2026-11-15) - handoff
- Ext **gow2-gpu7** now ca125db (f45f881 + merge of gow2-switch 336e648 + gpu8: GOW_GPU_MESH_TEE same-frame tool,
  GOW_GPU_MESH_TIME / CPUIF / LOGAB debug switches, AFAIL workaround). Not merged; no default change; console clean
  (CURRENT_DEFAULT update_lang3b restored, md5 read back, only logs / users / lang on SD). Details: [gpu-mesh.md](gpu-mesh.md) section 8.
- Console A/B `update_gpu8a` (= 0065b56, not installed), 4 paired runs, fights: mesh on 45.1 / 48.0 / 47.1 / 42.6 vs
  off 44.8 / 48.5 / 46.2 / 40.1 fps; GSWorker stays 95 % busy (no gain), GSThread -0.3..-1.6, GSStage -0.3..-0.6,
  GPU +0.8..+1.1 ms/f. Screenshots look right (`port/gpu8/shots/ab1_grid.jpg`).
- Worker: a Skin tag is 7.3 vertices; mesh::tag 280-290 ns vs the kernel 258 ns per tag, + finish ~850 ns per run
  (PC, GOW_GPU_MESH_TIME): Phase 1 cannot buy fps while the worker limits; Skin is ~7 % of the runs.
- Same-frame check (PC, GOW_GPU_MESH_TEE): null test 0 px; mesh path exact up to present ~8100, then the RGB_ONLY fail
  draws of alpha-tested Skin batches (all of them) lose bodies; cause not found; workaround = those batches on the CPU
  (= no GPU batches left). GOW_GPU_MESH must stay off.
- Next: the fail-draw cause (tee + GOW_GPU_MESH_AFAIL=1 around present 8100-8400); a cheaper worker tag (raw set-up
  rows, no exit kernel, skip on hits); Skin28 GPU clipping (not started); other families for worker time.
- Console FTP dropped at the end of two runs (restore unverified until rerun with phase `none`): watch for it.
- Cleaned: see the end of this agent's report (WSL /root/src-gpu7, /root/gpu7-switch-build, /root/g2gpu6, port/gpu6/rec,
  run ppm shots).

## GPU meshes: fail-pass bug + worker cost (agent gow2-gpu9, 2026-11-16) - handoff
- Ext **gow2-gpu9** (worktree ext/PS2Recomp-gpu7, from gow2-gpu7 ca125db): becf4ca (mesh vertex stage bit-exact:
  precise, exact 1/w and Z quotient), b0d6e76 (mesh batches join same-state CPU batches; Cmd::seq stale check;
  GOW_GPU_MESH_EXTENT debug; worker kSetup once / key in call order), 8bbbcc1 (ftoi4 saturation). Not merged; no default
  change; no console run (console untouched by this agent). Details: [gpu-mesh.md](gpu-mesh.md) section 9.
- Fail-pass bug: three causes fixed (shader precision -> tee 7950-8400 0 px; ftoi4 saturation; batch split vs the CPU
  path's same-state merge). Still differs in some frames >= 9000 (fail draws involved, null tee 0): open, next step a
  per-batch tee readback. The gpu8 AFAIL workaround stays the default.
- Worker (PC, GOW_GPU_MESH_TIME): mesh::tag 263-276 ns vs kernel 245-278 ns per tag, finish ~560-770 ns per run; the
  exact tail kernel is needed (GOW_GPU_MESH_NOEXIT experiment broke the game). Verdict: Skin on the GPU cannot buy
  GSWorker time; next levers are a REF-address key that also skips UNPACKs (+ proof of the exit registers read later)
  or the high-volume families (Lit, winding, clip with GPU clipping).
## EE game code 2: register locals in the recompiler (agent gow2-ee2, 2026-11-16) - handoff
- Goal: GameThread fight busy < 14 ms/f (update_ee1b 14.6, default 15.8). Ext branch **gow2-ee2** (worktree
  ext/PS2Recomp-ee2, from gow2-switch 336e648): recompiler option `register_locals = true` (ps2xRecomp
  register_locals.cpp: guest GPRs / VU0 / FPU registers as C++ locals, written back only where the runtime can see ctx,
  and only the locals that may have changed: dataflow over labels / gotos / blocks / #if), ps2_register_locals.h,
  PS2Runtime::eeCheckpointQuiet, dispatchGuestBranch call-target cache. Not merged. Tools port/ee2/ (docs/ee-native.md
  "Register locals in the recompiler").
- Per-function sampler A/B of update_ee1b's 33 (port/ee2/s2, ab_s2.txt): the set 3.68 vs 4.17 ms/f (-0.49), busy 14.58
  vs 15.38; losers 0x228F90 (+46 %, 136 calls: every call wrote back all locals), 0x1034C8 (+10 %), 0x179C50 (+6 %),
  0x135E48 / 0x16B1D8 (+7 %); 0x1759C0 / 0x112380 win (-15 / -7 %).
- Recompiler output: 6333 of 6585 functions transformed; with PS2RECOMP_RL_ALL_FLUSH=1 the text equals gprcache.py's
  for all 6335 both transform (port/ee2/cmp_py.py); plain output = the default's inputs (port/ee2/cmpdir.sh).
- Console: home-menu cursor was on the user column (a run launched the profile editor): DDOWN to the power button,
  then DRIGHT reaches the first tile.
- **update_ee2b (main md5 fc12db4c8f9427da468dc4b30317ed1e, ext aa3bed7, port/ee2/gen_rl3.sh): full check passed**
  (c2: 1y M M 1 2 3 1b Pb Pb 1b all ACCEPT ok, check mode 473 533 calls 0 mismatches; default restored + md5 read back,
  SD only logs / users / lang). Fight GameThread busy **14.06 vs 15.45 ms/f (-1.39) at max clocks, 14.80 vs 16.21
  (-1.41) at default clocks**, gameplay -1.26; fps unchanged within noise (GSWorker-bound). Direct calls: dispatch
  1.00 vs 1.21 ms/f. Details docs/ee-native.md. Approved 2026-11-16: merged (gow2-switch c5e7783, the merged head rebuilds to the same md5), CURRENT_DEFAULT = update_ee2b, installed + md5 read back (port/ee2/inst2: Pb on the installed default 44.2 fps, busy 14.12; SD = logs / users / lang).
- update_ee2a (98e2bb64..., without direct calls / skips): c1 check 0 mismatches, busy -1.17. Superseded.
- VIF1 chain copy: GOW_CHAIN_VERIFY (ext gow2-ee2 84e31fa, not merged) on the console (port/ee2/v1, movie + fight +
  gameplay): 47 647 chains, 44 M blocks, 60 GB compared after the worker ran them: 0 changed. Skip not built (needs the
  VIF1 parser on segments); docs/ee-native.md "VIF1 chain copy".
- 0x170DB8: no hand rewrite: samples spread over the whole 2386-instruction function (top 512 B = 5 %); assessment
  and cheaper next steps in docs/ee-native.md.
- Next (a fresh agent): (1) VIF1 parser on segments + skip the copy of RAM blocks, A/B with GOW_CHAIN_VERIFY; (2)
  recompiler option: GPR-only register locals for VU0-heavy functions, per-function A/B; (3) hand rewrites of short
  hot leaves (0x1034C8, 0x179C50 are excluded from register locals) under check mode.
- To clean when done: /root/src-ee2, /root/ee2-switch-build, /root/g2sw/inputs-ee2, /root/ee2-out-*, /root/ee2-deps,
  /root/ee2-recomp-build, /root/elf_update_ee2*.elf, port/switch/out/update_ee2*; ee1's (status above) once ee2's
  package exists.

## EE game code 3: in-place VIF1 chains (agent gow2-ee3, 2026-11-16) - handoff
CURRENT_DEFAULT when this section was started: update_ee2b (unchanged). Ext branch **gow2-ee3** (worktree
ext/PS2Recomp-ee3, from gow2-switch c5e7783 + ee2's GOW_CHAIN_VERIFY; not merged). Scripts port/ee3/ (build_sw.sh,
build_sw2.sh, gen_rl4.sh, runcon.sh). Details docs/ee-native.md "In-place VIF1 chains".
- **Candidate update_ee3v** (main md5 39a2ff4b8406b25eed9dc3000af17345, ext gow2-ee3 head, inputs-ee2 = the default's
  generated code): `GOW_CHAIN_INPLACE` (default on) sends VIF1 chains to the GS worker as segments, guest RAM read in
  place (no copy; 0 joins, pending headers only). Full check passed (c1 max clocks `M M 1 2 3 1b Pb Pb 1b`, c2 default
  clocks `1b Pb Pb 1b`, all ACCEPT ok, default restored + md5 read back, SD = logs / users / lang). Fight GameThread busy
  **11.97 / 11.77 vs 14.00 / 13.66 ms/f (max), 12.62 / 13.42 vs 15.09 / 14.70 (default clocks)**; GSWorker per VU1 run
  unchanged (d1 one-binary A/B), fps unchanged within noise (GSWorker-bound).
- Verify: GOW_CHAIN_VERIFY=1 per-segment compare (v2, M 1b 2): 9.5 M RAM segments, 0 changed before / after parse.
- GPR-only register locals (recompiler option `register_locals_gpr_only`, update_ee3b sampler A/B): within noise, not used.
- Hand rewrites 0x1034C8 / 0x179C50 (0.17 + 0.13 ms/f): not done (expected gain ~0.05-0.1 ms/f; goal already met).
- Approved 2026-11-16: gow2-ee3 merged (gow2-switch 7bda31f; the merged head rebuilt to update_ee3v's md5); after
  gow2-iopn39's IOP merge (f0563e8) the default is **update_ee3i** (main md5 58e7d9e1cb6a8ac401599c5605f26ec7,
  port/ee3/build_sw.sh BRANCH=gow2-switch on inputs-ee2): check c3 `M 1 2 3 1b Pb` all ACCEPT ok, movie / audio missing
  0, fight busy 12.46 vs 13.76 (Pb); installed (port/ee3/inst), md5 read back, SD = logs / users / lang;
  gow2-gpu11 / gow2-gpu12 told.
- To clean when done: /root/src-ee3 and /root/ee3-switch-build (the private build copies; update_ee3i's ELF is
  /root/elf_update_ee3i.elf), port/switch/out/update_ee3i only once it is no longer the default; ee2's
  /root/ee2-out-* and /root/g2sw/inputs-ee2 are still the default's inputs (keep).

## GPU meshes 3: per-kind worker profile, cheap Skin tag (agent gow2-gpu10, 2026-11-16) - handoff
- Ext **gow2-gpu10** (worktree ext/PS2Recomp-gpu7): gow2-gpu9 + merge of gow2-switch c5e7783 (331d77c) + 2265a41, c47387b, 8573252, 4f7d36c, c1011ae (head).
  PC build port/gpu10/bin; scripts port/gpu10/. Not merged,
  no console run (no clear PC worker win), console untouched. Details: [gpu-mesh.md](gpu-mesh.md) section 10.
- `GOW_VU1PKT_KINDTIME=1` ([vu1-kind] / [vu1-phase], port/gpu10/kindsum.py): worker time per run kind. PC fights: Skin28
  (6) 12 %, Lit (4) / kCullClip (11) / Skin (5) ~6 % each, kind 33 5 %, unlit (2) 4 %; runUnlit vertex loops ~21 % in all.
- Exit registers proven not needed (GOW_GPU_MESH_VSTATE shadow runs, 550 k runs: packets / carried words identical, only
  the prime pass scratch 931 / 933 / 934 differs, written before read in every run); gpu9's NOEXIT stall was vi2.
  `GOW_GPU_MESH_TAIL=1` = no tail kernel (to become the default of the mesh path).
- Skin mesh tag 120-128 ns vs tagT 210-222 (gpu9: 263-276), finish 202-221 ns (gpu9 561-769): kind 5 run time ~-20 %, the
  worker ~-2 %. KEYCHK 0 / 524 k hits differ, CHECK 13.8 M vertices exact.
- Next: Lit (kind 4) on the mesh path with this structure (model + shader branch + dk_shaders.py), then kind 2; the TEE
  fail-draw diffs from present ~9000 (section 9) still open; GOW_GPU_MESH stays off.
- Note: gs_mesh.h changes rebuild all 206 game unity files on the PC (~30 min); keep new switches in the .inl files.

## GS thread on the GPU: raw vertices (agent gow2-gpu11, 2026-11-16) - handoff
CURRENT_DEFAULT when this section was started: update_ee2b (unchanged; nothing installed). Ext branch **gow2-gpu11**
(worktree ext/PS2Recomp-gpu11, from gow2-switch c5e7783), head 832c005 + 8ef6840.. (see git log). Not merged.
Scripts port/gpu11/ (build_sw.sh, runcon.sh / waitrun.sh, gssum.py, lrprof.py, crashrep.sh, fixmenu.sh, ztest/).
Details [gs-gpu.md](gs-gpu.md).
- GSThread in fights was the per-vertex CPU conversion (submitKicks + addVertexC ~6 ms/f) and the draw / upload work,
  not texture swizzle or CLUT conversion (decoded textures are kept).
- Raw-vertex batches: GS vertices go to the GPU as they are (bulk per strip run, straight into a CPU-cached vertex
  stream), `kVsRawSource` converts them (Z by exact integer arithmetic, exhaustive CPU test 0 mismatches); CLUT source
  word cache, faster ClutHash, per-batch timing only with GOW_PERF_DIAG.
- **Console A/B (handheld, default clocks, fights): GSThread 13.23 vs 16.30 ms/f (update_gpu11d, -19 %), 13.40 vs
  16.86 (update_gpu11b)**; fps unchanged (GSWorker-bound). Screenshots right.
- **Open before any default change**: the GPU-side same-frame check crashes (both versions) -> exactness is by
  construction only; no full check run. Not merged, nothing installed; console restored (md5 read back) after every
  session, SD = logs / users / lang.
- Console notes: TaskStop on a background `waitrun.sh` did not stop its bash child (it started an extra session
  later: kill by PID); after a failed launch the home-menu cursor sat on "All software" (port/gpu11/fixmenu.sh puts it
  back: close, start the game once, close).
- To clean when done: /root/src-gpu11, /root/gpu11-switch-build, /root/elf_update_gpu11*.elf,
  port/switch/out/update_gpu11*.

## gow2-iopn39 handoff (2026-11-16): native LIBSD as typed calls + step 5 parts
- ext gow2-iop a868547: `iopNativeLibsd(services, memory, IopLibsdCall, v0, cycles)`, no register context on the native
  path (LIBSD 23's attribute block by value; iopNativeLibsdImport only for the IRX stubs); CpuSuspendIntr state,
  USec2SysClock clock, sceCdRead mode blocks, 0x74e4's / cmd 0x68's CreateThread / CreateSema blocks only with the IRX
  code. docs/iop-native.md "LIBSD as typed calls + step 5 parts". Merged into gow2-switch as f0563e8 (IOP files only).
- PC: NO_IRX RAM identical to b21b310 outside the call stacks; IRX=ON shadows 0 mismatches; 0 989 ERROR,
  missing_audible 0, irx_reached 0 (port/iopn39).
- Console: update_iopn39a (on 336e648) r1 and update_iopn39b (gow2-switch c5e7783 + the files, inputs-ee2, main md5
  ce5a59df88bd244f91c69caa21bf0fc6) r2 vs update_ee2b: ACCEPT ok x7 each, all clean; fight fps r1 1b 45.2 / 49.1 vs Pb
  40.6 / 49.4, r2 1b 41.9 / 43.5 vs Pb 43.5 / 47.0 (not settled: r3 pairs were contaminated by a lock race with
  gow2-gpu12 and stopped; default restored, read-back fc12db4c). NOT the default: update_iopn39b predates gow2-ee3's
  merge 7bda31f; the next default build from gow2-switch f0563e8 carries it.
- Next: SMPD's boot frame tree, the request / loader frames, the Engine's overlay frame, then step 6 (no sp); SMPD fn 0b
  perf cut not started.

## GSWorker stages (agent gow2-gpu12, 2026-11-16) - handoff
CURRENT_DEFAULT when this section was started / ended: update_ee2b (unchanged, nothing installed). Ext branch
**gow2-gpu12** (worktree ext/PS2Recomp-gpu12, gow2-switch 7bda31f = ee3 merged + 6e5e04e, fba2261, fc70a5b; not merged).
Scripts port/gpu12/ (stages.py: sampler samples by worker stage; build_sw.sh on inputs-ee2; runcon.sh / waitrun.sh).
- Console breakdown (session c1, update_gpu12c with GOW_GPU12=0 = the old code, fight, max clocks, % of GSWorker busy):
  per-vertex kernels 54, per-run / per-tag set-up 13, output (kick copy, GS stage push) 9, unpack 8, runUnlit bodies 7,
  classify / glue 5, VIF walk 5; idle 2.5 ms/f (10 %). Table: docs/profile.md section 16. The PC's "vertex loops 21 %"
  counted only runUnlit's loop phases; on the console the kernels are the majority and the rest has no item > 5 %.
- Changes (all behind GOW_GPU12=0): DC ZVA before the batch / header kick appends, path A in place on ra (no SetA
  copies), masked-unpack fast path (never reached in boot / gameplay / fights). Paired A/B (1b 1x 1x 1b): busy per run
  11.07 -> 10.98 us (-0.8 %), fps 42.65 -> 43.45: within the noise; exactness run 1y ACCEPT, all 5 phases ACCEPT ok.
  No default change asked for.
- Console: default update_ee2b restored, md5 read back, SD = logs / users / lang (c1/final_ls.txt).
- Incident 2026-11-16 16:36: this agent's session and gow2-iopn39's r3 passed console_hw.sh's check-then-write lock in
  the same second and ran together until 16:42 (mine killed, kill -9 tree, iopn39 reruns r3). Fix: port/hw/console_lock.sh
  (atomic noclobber take, owner token with pid, owner-only release) in port/ee1/console_hw.sh, port/ee1/prof.sh,
  port/hw/console_hw.sh (docs/switch.md "Console lock").
- Next (not done): the remaining levers are the kernels themselves (54 %: the GPU mesh path is worth more than the
  premise said) and the worker's idle 10 % (EE / worker pipeline bubble; `PS2X_GS_WORKER_DIAG=1` shows the sync sites).
- To clean when done: /root/src-gpu12, /root/gpu12-switch-build (17 GB, private build copies).

## GPU meshes 4: rounding mode, Lit on the GPU, console per-kind table (agent gow2-gpu13, 2026-11-16) - handoff
CURRENT_DEFAULT when started: update_ee2b; when ended: update_ee3i (unchanged by this agent). Ext branch **gow2-gpu13**
(worktree ext/PS2Recomp-gpu7, from gow2-gpu10 + merge of gow2-switch f0563e8; not merged). Scripts port/gpu13/. Details:
[gpu-mesh.md](gpu-mesh.md) section 11.
- Console per-kind table (s1, fight, max clocks, KINDTIME): Skin (5) 23.6 %, Lit (4) 15.0 %, unlit (2) 11.1 %, kCullClip
  (11) 9.6 %, particles (255) 7.1 %, kind 28 7.1 %, kind 12 4.8 %. With the mesh path (Skin + Lit) both kinds -30 % per run.
- TEE cause 1 found: the CPU side (VU kernels, the model) rounds toward zero + FTZ (EE MXCSR / FPCR), the GPU to nearest:
  the mesh vertex stage now rounds every operation toward zero by hand; `GOW_GPU_MESH_VCHK=1` (per-batch GPU vertex
  readback vs CPU): 0 of 6-7 M vertices differ (before: most 1-2 ulp). Cause 2: the GS threads' MXCSR is not always RZ
  (the CPU expansion rounded to nearest at times): `gsfp::RzScope` around ExpandMesh; addVertexC's own conversion follows
  the thread's mode, so each batch carries it (slot word 87). The tee still differs at present 8300 (Kratos' armour tint,
  mesh vs CPU): open. Trace fixed: at 8300 (t8) the first differing draw is a sprite into fbp 120 = the Z buffer memory
  as a colour target, carried over from earlier frames: next = trace earlier presents (< 8000) for the first draw.
- Lit (kind 4) on the mesh path (`GOW_GPU_MESH=5` = Skin + Lit): Skin's model / shader with the weighted rows zero; CHECK
  8.3 M vertices 0 differ. VSTATE for kind 4 not run yet.
- Console A/B s1 (update_gpu13b, KINDTIME on, 1b 1x 1x 1b, 1x = mesh 5 + TAIL + AFAIL=1): fps 42.1 / 38.6 off vs 44.5 /
  48.6 on (mean +6.2); GSWorker 21.64 / 23.81 vs 20.36 / 18.47 ms/f (per run 10.98 -> 9.92 us); GSThread 16.38 / 16.67 vs
  15.88 / 14.12 ms/f. s2 (update_gpu13c = f50ad50, no KINDTIME): fps 45.2 / 44.3 off vs 42.6 / 40.7 on, but the on runs
  had 9-17 % more runs per frame; per run GSWorker -3.5 % (10.37 vs 10.82 us), GSThread -4.5 %: small gain, not exact yet
  (tee), no default candidate. Default update_ee3i restored after s2, md5 read back.
- Console: default update_ee3i restored after s1, md5 read back (58e7d9e1...).
- Next: tee trace at 8300 (the pass that differs), VSTATE kind 4, then unlit (kind 2: its own model + shader branch),
  then the clip kinds; full check only after the tee is 0.
- To clean when done: /root/src-gpu13, /root/gpu13-switch-build (gpu12's copies, moved), /root/elf_update_gpu13*.elf,
  port/switch/out/update_gpu13*, port/gpu13/runs, port/gpu13/shots.

## gow2-iopn40 handoff (2026-11-16): step 6 (no stack pointer without the IRX code), SMPD fn 0b measured
CURRENT_DEFAULT when started / now: update_ee3i (unchanged, nothing installed).
- ext gow2-iop 5512fba (+ diagnostics 8d0afe2, 651cca6): `IopContext` (NO_IRX) has no sp; every IRX-shaped frame
  address is an `IopOracleAddr` (empty without the IRX code: the compiler rejects any IOP RAM access through it).
  Removed without the IRX code: SMPD's boot frame tree (TOC name -> C++ string + `IopImports::printText`, #48's frame
  words), 989snd module start / boot frames (0x2018's fifth argument and the banner's fourth printf value as values,
  RPC semaphores as values), the request / stream loader / transfer / fill-done / SMPD loader frames (the request
  thread's 0x15020 word and the loader's GetOtherData receive data were still written), the tick Engine's overlay frame
  (0x12e84's refill flag a C++ bool; localLo / localHi gone), cmd 0x68 / batch / RPC / tick-thread frames; 989snd's RPC
  threads address their guest-visible RPC data from `threadStackTop()`. docs/iop-native.md "Step 6".
- PC (port/iopn40, silent, NOPAD): NO_IRX n1 RAM at cmd 0x00 + 8 x 0x0a = a868547's outside the stacks (but 0x44f88),
  thread stacks identical, 18 call-stack bytes (the TOC name) no longer written; inline / IOP thread / movie 0 989
  ERROR, missing_audible 0, irx_reached 0, VPK 4 / 4 / 2, stack_arg_ram_reads 0; IRX=ON b1 RAM = n1's outside the
  stacks, shadows 0 mismatches (tick 43 772), the known 20 interrupted-tick lines.
- SMPD fn 0b (not cut): console 35-39 us per call (update_iopn39b logs); PC IRX=ON (logs off) soundSet ~15 us = #36
  4.6 + #32 4.0 + #38 3.0 + #41 2.5 us, stream ~20 us, no-Engine path 0.3 us; the Engines make no sound engine read,
  Engine construction ~0, the overlay pool's table size is not it (tried, reverted). The cost is inside the setter
  bodies' Engine work: needs a sampling profile (`[smpd] fn 0b time`, `GOW_SND_TIMEDIAG=1`, docs "Step 6").
- Note: ext/PS2Recomp-iop/out/build-noirx has PS2X_ENABLE_AGRESSIVE_LOGS=ON (1.3 GB ps2_log.txt per run, 4-12 fps):
  NO_IRX PC timings are inflated there.
- Switch: ext gow2-iopn40-sw 30669e1 (= gow2-switch f0563e8 + gow2-iop 8d0afe2 IOP files): update_iopn40a built (BUILD_DONE, main md5 8f985f7cb6c302781eb14eef805d321f, port/iopn40/build_sw_a.log).
  Console check
  NOT run (context limit): next agent `UPD=update_iopn40a bash port/iopn40/waitrun.sh r1 "M M 1 2 3 1b Pb Pb 1b"`
  (waitrun retries while console_hw.sh reports "console locked"), then port/iopn40/rsum.sh / fpsall.sh port/iopn40/r1;
  ask the user before any CURRENT_DEFAULT change or merge.
- Cleaned: port/switch/out/update_iopn39b, /root/elf_update_iopn39b.elf deleted, port/iopn39 -> D:\Claude Archive\GoW-Archive\port\gow2\iopn39 (runs deleted). To clean when done: port/iopn40/runs + n0..n3 / b0..b5 exe dirs,
  port/iopn40/dumps, ext branch gow2-iopn40-sw (test build only).

## gow2-iopn41 (2026-11-17): console check of update_iopn40a (step 6, no IOP sp)
CURRENT_DEFAULT when started / now: update_ee3i (unchanged; restored after the run, read-back md5 58e7d9e1 ok).
- update_iopn40a built (ext gow2-iopn40-sw 30669e1, main md5 8f985f7cb6c302781eb14eef805d321f, port/iopn40/build_sw_a.log).
- Console port/iopn40/r1 (`M M 1 2 3 1b Pb Pb 1b`, handheld, card copies): every ACCEPT ok, 0 989 ERROR / OUT OF DATA,
  missing_audible 0, interpreted 0, irx_reached 0 / irx windows 0 (all runs incl. the default's Pb), both movies
  ended=1, Load slot 2 (run2) and the migrated card's slot 1 (run3) reach gameplay (load_5 shots). A few FTP
  TimeoutErrors on pulls during the run (non-fatal: every log pulled, all phases ACCEPT).
- Fight fps (fpsall, windows >= 23), paired: test 1b 44.8 / 1b_2 41.5 (mean 43.2) vs default Pb 40.9 / Pb_2 42.0
  (mean 41.5); run1 44.5. No regression (within the run-to-run spread). SD after restore: logs, users, lang.
- Merged (approved): gow2-switch 07dfbc9 (tree = gow2-iopn40-sw 30669e1, parent f0563e8) rebuilt to the same main md5
  8f985f7c; CURRENT_DEFAULT = update_iopn40a (462d639), installed, read-back md5 ok, SD: logs, users, lang.
  Cleaned: port/iopn40 runs / n0..n3 / b0..b5 / dumps, ext branch gow2-iopn40-sw. Not done: SMPD fn 0b perf cut.

## gow2-iopn42 (2026-11-17): SMPD fn 0b perf cut - done, default change awaiting approval
CURRENT_DEFAULT when started: update_iopn40a (restored after the run, read-back md5 8f985f7c ok); since then
update_gpu14b (gow2-gpu14, gow2-switch a2ad80f) - update_iopn42b below is on the older head 07dfbc9.
- Hot spot (PC IRX=ON, own GameThread stack sampler port/iopn42/winsamp2.py + winsym2.py, GOW_SND_FN0B_REPEAT=40):
  pitchApply / blockSound's voice scans - nextVoice reloaded the voice mask word for each of 48 voices through the byte
  overlay (line dirty from the +0x14 store): ~36 % of fn 0b, lock / unlock probes ~20 %; cold, the setter Engines ran
  on 8192-slot overlay tables recycled from the tick (GOW_SND_TIMEDIAG histogram). Fix, exact (ext gow2-iop 9d5df42,
  6342f6d): mask words read once per scan, dirty filter per 4-byte word, stored-word r32 without four r8, overlay pool
  smallest table cut to 256 slots + one-jump growth. Details: docs/iop-native.md "SMPD fn 0b's cost", "Audio: final state".
- PC proofs (port/iopn42, p4 / p7 vs p4o): cmd 0x00 + 8 x cmd 0x0a RAM identical but the timing byte 0x44f88; shadows
  0 mismatches (0x68 63 007 calls; the known 20 interrupted-tick lines); inline / IOP thread / movie 0 989 ERROR,
  missing_audible 0, irx_reached 0.
- Console r1 (update_iopn42b = ext gow2-iopn42-sw 6f891f6 = gow2-switch 07dfbc9 + gow2-iop 6342f6d IOP files, main md5
  181d052077505818ff4bac922f04da11, port/iopn42/build_sw_b.log; `M M 1 2 3 1b Pb Pb 1b`, handheld, card copies): all 7
  ACCEPT ok, 0 989 ERROR / OUT OF DATA, missing_audible 0, interpreted 0, irx_reached 0 (incl. Pb), movies ended=1.
  fn 0b per call (batch lines): test 1b 29.1 / 29.9 us vs default Pb (update_iopn40a) 37.7 / 37.8; prediction by path
  soundSet 24.0 vs 34.6, stream 32.0 vs 34.3; iop_ms 142 / 152 vs 167 / 161 per 5 s. Fight fps 40.3 / 45.3 (mean 42.8)
  vs Pb 42.3 / 40.9 (mean 41.6): no regression. SD after restore: logs, users, lang.
- Left: the Engine's generic byte-overlay work (no single hot spot; structural: a word-granular store log).
- Merged (approved): gow2-switch 1645c95 (= a2ad80f + gow2-iop 6342f6d IOP files); update_iopn42c (md5 c7b02ddd) short
  check r2 (M 1 2 3 1b Pb): all ACCEPT ok, 0 989 ERROR, missing_audible 0, irx_reached 0, movie ends; fn 0b 27.9 vs
  35.8 us per call; fps 1b 41.3 vs update_gpu14b Pb 46.9 (one pair). CURRENT_DEFAULT = update_iopn42c (20a983d),
  installed, read-back md5 ok, SD: logs, users, lang. Cleaned: update_iopn42a/b, their ELFs, gow2-iopn42-sw; kept
  port/iopn42 scripts (incl. the sampler winsamp2.py / winsym2.py), r1 / r2 logs.

## Multi-core VU1 split (agent gow2-par1, 2026-11-16) - handoff
CURRENT_DEFAULT when started / ended: update_ee3i (unchanged, nothing built for the console, console not used).
Ext branch **gow2-par1** (worktree ext/PS2Recomp-par1, from gow2-switch f0563e8): 9b94974 = replay-only owner rules
`GOW_VU1N_REPLAY_PAR_BY=hdr|obj|rnd` (no runtime change; nothing to merge). Details: [threads.md](threads.md).
- Placement now: core 0 GSThread + IopRun (boost 1) + SoundMix + unnamed threads; core 1 GameThread alone; core 2
  GSWorker alone (the limiter); core 3 GSStage (boost 1) + ChainCopy (idle since in-place chains). No placement change
  gives GSWorker more time.
- Helper on shared VU memory: parsim (implementable hazards) at half a core -14 / -8 / -3.5 % for M 1.0 / 1.15 / 1.3;
  M measured ~1.5 (GoW1 PS2X_VU1_ASYNC) and 2.0 -> 5.6 us VIF per run (GoW II pre-decoder): a few % at best.
- Two executors with replicated VU memory, whole objects each (replay on par_f1, 6000 runs): owner by header buffer 148
  failing runs (vs 870 alternating runs), objects in groups 195-270, random objects ~196; the failures read the other
  executor's in-place slot data at object boundaries (123 / 148 need more than one 64-qw block). Exact forwarding waits
  for the other executor to finish the previous object (serial again); speculation needs per-kind read sets that do not
  exist for Skin / clip / generic kinds. Each executor would also unpack every gap. **Not built.**
- Next for 50 fps: less work per run (GPU mesh path, kernels) and the EE / worker job bubble (gow2-gpu14); a second VU1
  executor only with proven read sets for every kind (speculative object-level split, verify + re-run).
- Cleaned: /root/g2par1, the harness objects; kept /root/vu1h/par1x (22 MB, the replay binary for port/par1/repl*.sh; rebuild: port/par1/hbuild.sh).
## Native object renderer (agent gow2-gpu15, 2026-11-16/17) - handoff
CURRENT_DEFAULT when started / ended: update_ee3i (unchanged; console not used, nothing built for it). Ext branch
**gow2-gpu15** (worktree ext/PS2Recomp-gpu7, from gow2-gpu13 d4fb0fb; f7887b1 = tee trace fixes only, nothing to merge).
Scripts port/gpu15/. Details: [native-render.md](native-render.md).
- Feasibility (sections 1-8): EE packet-buffer API (write pointer 0x3636E8, 0x14CF60 / 0x14D000 / 0x14D440 / 0x14D068 /
  0x14D150 -> sceDmaSend 0x2B6300) and the chain builders (virtual draw methods, vtables 0x2F2F6C-0x2F315C, 0x2F44FC-
  0x2F4534, ...); recommended design = run skip on the worker keyed by in-place REF segment addresses (not at the EE).
- Tee: still differs with AFAIL=1 (all Skin batches are alpha-tested + DATE + RGB_ONLY fail); extent ruled out; next
  candidate DATE's in-draw feedback (fragment reads its own target after one barrier); trace must move into draw().
- PC per-run cost of a Skin mesh run: 4.3 us = set-up 0.39 + tag loop 2.61 (mesh::tag ~1.5, per-tag tset ~1.1) + kick
  0.43 + VIF 0.34 + rest. Stage 1 run skip (set-up on CPU) saves only ~15-19 % per Skin run (~0.5-0.7 ms/f console);
  the big saving needs stage 2 (set-up on the GPU, exact). User decision 2026-11-17: (c) tee / DATE fix first, then
  (a) stage 2 on Skin.
- **Next steps for the fresh agent** (worktree ext/PS2Recomp-gpu7, branch gow2-gpu15; PC build port/gpu15/pcbuild.sh,
  runs port/gpu15/run.sh <name> <s> ENV..., e.g. `GOW_GPU_MESH=1 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1
  GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_TEE_SHOTS=<p-1,p,...> GOW_GPU_MESH_TEE_TRACE=<p> GOW_GPU_MESH_TEE_TRACE_TO=<q>`;
  diffs with `python port/gpu13/teediff.py <run> <out>` (plain python, PIL is not in -I mode), traces with
  `python -I port/gpu15/tracecmp.py <run.log> [ctx] [p]`):
  1. Trace: move the `teeTraceDraw` call from flushPending into the end of `draw()` in gs_hw_backend.cpp (and the
     raw-vertex batch path, gs-gpu.md `GOW_GS_HW_RAWVTX`), so every draw of a present is hashed; keep the per-present
     `p=` field. Check on the r3 window (presents 7700-7900 had 1 traced draw each) that frames now show 100+ draws.
  2. Find the first differing present with display diffs every 10-20 presents (e0: first at ~8400; e2: ~7800, run to
     run timing varies), then TRACE that present and its predecessors; the first differing draw names the pass.
  3. DATE hypothesis: Skin batches carry TEST 0x5360b (ATE GEQUAL 0x60, AFAIL RGB_ONLY, DATE, ZTST GEQUAL); the
     backend's DATE reads the target in the fragment shader after one TextureBarrier (`uDate`, draw()), undefined when
     triangles of one draw overlap. Tests: add a CPUIF bit for DATE (gs_hw_backend.cpp submitMesh `cpuIf`) -> tee 0
     confirms; then make DATE exact for both paths (e.g. alpha -> stencil pre-pass, or split the draw at overlaps with
     barriers) and check the null tee stays 0 and the console fps cost.
  4. Exit criterion: tee 0 over the fight window (shots every 50 presents 6000-12000) with AFAIL=1.
  5. Stage 2 on Skin (native-render.md sections 3 / 9): move tset's per-tag set-up (tv::tset::loopA / tagT / pathA:
     joint matrices from the header rows by the batch tag's joint indices, light rows through both matrices, scaled
     rows, ERLENG / DIV / ERSQRT) and kSetup<Skin> into kVsMeshSource, every op rounded toward zero as gpu13's
     rz / mz / az (VU EFU semantics as the CPU path implements them); per run upload the header rows (itop + 0..85) once
     into the slot ring instead of per-tag constants. The CPU keeps: VIF walk, header UNPACKs, the run-level set-up
     only where it decides culled / clipped (sphere test), the header GIF kick, the mesh command.
  6. Native header bookkeeping: the words the set-up writes that later runs read (0.x, 69, 79-85; vu1.md
     "Optimization 8", gow2-nat33's memos) stored by a small native function per run; exit registers as TAIL
     (vi1 / vi2 / vi3 / vi5).
  7. Checks before any timing: GOW_GPU_MESH_CHECK (model vs exact kernel incl. the GPU set-up model), VCHK (shader
     readback vs CPU, 0 ulp), KEYCHK, and a whole-run VSTATE: extend GOW_GPU_MESH_VSTATE so the skipped run (no
     set-up, no loop) is followed by the exact run on a copy and VU data outside dead regions, the header words,
     exit registers and GIF packets are compared (0 diffs required); then tee 0.
  8. PC timing (KINDTIME + MESH_TIME, target ~1.4 us per Skin run vs 4.3), then the console A/B (paired, order
     1b 1x 1x 1b, handheld, fight; port/gpu13/runcon.sh pattern); ask the user before CURRENT_DEFAULT / merge.
- To clean when done: port/gpu15/bin (exe), port/gpu15/runs.

## GS thread on the GPU 2: check fixed, full check (agent gow2-gpu14, 2026-11-16/17) - handoff
CURRENT_DEFAULT when this section was started: update_ee2b, now update_ee3i (nothing installed by me). Ext branch
**gow2-gpu14** (worktree ext/PS2Recomp-gpu11, = gow2-gpu11 + merge of gow2-switch f0563e8 + 533269a; not merged).
Scripts port/gpu14/ (build_sw.sh on /root/src-gpu11 copies, runcon.sh / waitrun.sh via the atomic lock, fullcheck.sh,
crashrep.sh). Details [gs-gpu.md](gs-gpu.md).
- Check-mode crash cause: gs_dk's deko3d queue had no `DkQueueFlags_Compute` (only with GOW_DK_COMPUTE), so the check's
  dispatch faulted the queue. Fixed (compute flag when GOW_GS_HW_RAWCHECK is set, Full barrier).
- Console check c1 (`GOW_GS_HW_RAWCHECK=4`, M + fight): 204 k batches / 118 M vertices compared, **0 differences**.
- update_gpu14a (on gow2-switch f0563e8): full check f1 / f2 all ACCEPT ok (superseded by 14b).
- **Candidate update_gpu14b** (main md5 6678f58048688014e554d44c5c4325b8, gow2-gpu14 25640a0 = gow2-switch 07dfbc9 +
  gpu11 / gpu14, inputs-ee2, port/gpu14/build_sw.sh): full check g1 (max, `M M 1 2 3 1b Pb Pb 1b`) + g2 (default clocks,
  `1b Pb Pb 1b`) against update_iopn40a: all ACCEPT ok; fight GSThread 11.03 vs 15.51 / 12.41 vs 15.43 ms/f; fps
  unchanged. **User OK 2026-11-17: merged into gow2-switch (a2ad80f, rebuilt to 6678f580) and installed as
  CURRENT_DEFAULT** (port/gpu14/i1: md5 read back, SD = logs / users / lang); gow2-gpu17 / gpu18 / iopn42 notified.
- GSWorker idle (gs-gpu.md): the EE never syncs with the worker in fights; its idle is the game's own DMA-done wait;
  no runtime lever. Next milestone designed, not built (gs-gpu.md "Next milestone"): runs by vertex pulling, written
  once into a GPU ring, PACKED decode on the GPU; one console check per finished milestone (user 2026-11-17).
- To clean when done: /root/src-gpu11, /root/gpu11-switch-build, /root/elf_update_gpu11*.elf,
  port/switch/out/update_gpu11* and update_gpu14a (keep update_gpu14b: the default).

## Native object renderer 2 (agent gow2-gpu16, 2026-11-17) - handoff
CURRENT_DEFAULT when started / ended: update_ee3i -> update_iopn40a (changed by gow2-iopn41; console not used by me,
nothing built for it). Ext branch **gow2-gpu16** (worktree ext/PS2Recomp-gpu7, from gow2-gpu15 f7887b1): 8d08349, 5345ff7,
d49a459 (framework hooks F1-F3 + tee fix); not yet merged with gow2-switch 07dfbc9 (needed before any console build).
Scripts port/gpu16/ (run.sh, pcbuild.sh, tracecmp.py, tee_ab.sh). Details: [native-render.md](native-render.md) section 10.
- User directive (via coordinator, 2026-11-17): move all graphics work to the GPU now, optimise later; prove exactness
  on PC (tee / CHECK / VCHK / VSTATE = 0), one console check per finished milestone. Scope of this line: mesh framework,
  tee fix, stage 2 (set-up math on the GPU) for Skin (5) + Lit (4), then Skin28 (6 / 28) and the clip kinds (11, 12)
  with GPU clipping. gow2-gpu17 (own branch, rebased on d49a459) does the other kinds through the framework hooks.
- Tee: gpu15's DATE suspect was wrong (TEST 0x5360b has DATE off). Found and fixed one cause: ALPHA 0x01 shader blend
  (in-draw target read) in the fight's environment pass -> fixed-function (GOW_GS_HW_BLEND10=0 = old). Not yet tee 0:
  the next first difference is the fbp 120 sprite pass (ALPHA 0xa4 = (Cs - Cd) * FIX, also shader blend, target = Z
  memory as colour). Control: two renderers without the mesh path agree (t7, 81 shots, 0 px).
- Framework hooks for gpu17 (F1-F3): families >= 8 -> gsmesh::kindVertex (gs_mesh_kinds.cpp), vertex stage =
  kVsMeshHead + kVsMeshKindsSource + kVsMeshMain with meshOut(); marker = compact vertex word 5 bits 16-31; dk table
  regenerated (tools/switch/dk_shaders.py reads both files).
- **Next steps for the fresh agent** (same worktree / branch; PC build `bash port/gpu16/pcbuild.sh` (full rebuild ~45 min
  after a gs_mesh.h change), runs `bash port/gpu16/run.sh <name> <s> ENV...`, diffs `python port/gpu13/teediff.py`,
  traces `python -I port/gpu16/tracecmp.py <run.log> [ctx] [p]`; the fight window moves between runs: shots every 100
  presents 6000-14000, ~430 s):
  1. Tee: hash every target (or at least the draw's own target before the draw) in teeTraceDraw; trace from ~7000 to find
     the first differing draw; fix the fbp 120 pass ((Cs - Cd) * FIX fixed-function, FUNC_SUBTRACT with constant
     factors) and any other target-reading draw (shader blend / DATE / Z alias: fixed-function or per-triangle barrier
     runs); exit: tee 0 over 81 shots with AFAIL=1.
  2. Stage 2 design (not started): per Skin run the worker puts the header rows tagT reads (itop + 0..85, incl. the
     second matrix rows at 16(ITOP + tag.w)) once into the ring plus a per-tag integer record (mo, second-matrix base,
     flags full / p11d0 / i6 / i3 / i1); a **compute pre-pass** (GL 4.3 compute / deko3d compute) runs tset::tagT's fast
     form (nlit::Op scaleRows4V / secondMatrixV / lightRows3V = x::BoundOps: plain RZ mul / madd, no overflow handling)
     + ERLENG (sqrt then 1/len, both RZ-exact) + OnA<Skin>::setup and writes the 20 constant rows per slot, so the
     vertex stage stays as it is. The CPU keeps the integer decode (exit registers via TAIL) and the bigWithin bound
     tests (fallback: CPU tagT for that tag). Check: a GOW_GPU_MESH_SETCHK readback of the compute output vs CPU
     tagT + kSetup (0 ulp), then CHECK / VCHK / VSTATE / tee. gpu17 notes: the head's rz() returns +0 for an exact -0
     (sign lost; the CPU keeps -0); harmless so far (VCHK 0) but relevant for the set-up math.
  3. Then Lit, Skin28, the clip kinds; PC timing (KINDTIME + MESH_TIME) after each; one console check per milestone
     (merge gow2-switch head first, pair against CURRENT_DEFAULT; ask the user before CURRENT_DEFAULT / merge).
- To clean when done: port/gpu16/bin, port/gpu16/runs, port/gpu16/shots (port/gpu15 runs / bin already removed).

## Other VU1 kinds on the GPU mesh path (agent gow2-gpu17, 2026-11-17) - handoff
CURRENT_DEFAULT when started / ended: update_iopn40a (unchanged; console not used, nothing built for it). Ext branch
**gow2-gpu17** (worktree ext/PS2Recomp-gpu17, on the framework branch gow2-gpu16 = gpu16 / gpu18's; not merged). Scripts
port/gpu17/. Details: [native-render.md](native-render.md) section 11. Scope: every kind except Skin 5 / Lit 4 / Skin28
6 / 28 / clip 11 / 12 (gpu16 -> gpu18).
- **Kind 2 (unlit, 11 % of the console worker) on the mesh path, exact on PC**: `GOW_GPU_MESH=0x100` (family 8). The run
  records its tags instead of running the loop, the GPU draws the batch (meshUnlit2), fallback = the exact loop later.
  CHECK 0 / 15.5 M vertices, VSTATE 0 / 0 / 0 over 223,637 runs, KEYCHK 0 / 2.9 M, VCHK 0 / 87.5 M vertices (1.25 M
  batches). Framework: F1-F3 hooks by gpu16 (d49a459), the VCHK slot patch for the kinds by me (cherry-picked as b38a929).
- **Tee not 0**: t2 (kind 2 only, AFAIL=1, shots every 100 presents 6000-14000) 0 until 9700, then 8-100 % (Kratos' glow /
  the shield highlight, a horizontal edge first, port/gpu17/shots/t2/9800_side.png); the null tee t3 (same commands,
  `GOW_GPU_MESH_CPU=1`) is 0 in all 81 shots. So the vertices are exact and the difference is in how the backend draws
  a kind-2 batch on the GPU path (indexed draw vs the CPU path's draw: state / sampling / in-draw order), not in the
  kind's math.
- **Next steps for the fresh agent** (worktree ext/PS2Recomp-gpu17; build `bash port/gpu17/pcbuild.sh` (-m:1, checks C:
  and RAM), runs `bash port/gpu17/run.sh <name> <s> ENV...`, tee diff `python port/gpu13/teediff.py <run> <out>`):
  1. Kind 2 tee: `GOW_GPU_MESH_TEE_TRACE=<p> GOW_GPU_MESH_TEE_TRACE_TO=<q>` around the first differing present (t2:
     9700-9800; runs vary), `python -I port/gpu15/tracecmp.py`, first differing draw -> which backend difference
     (vUV / vUVClamp / native-texel / hostSub features the CPU path applies to STQ strips, blend order, DATE); coordinate
     with gpu18 (framework / backend owner) before changing gs_hw_backend.cpp.
  2. PC timing done (k0 / k1, KINDTIME): kind 2 1.91 -> 1.24 us per run, kick bytes 762 -> 16 MB per 10 s.
  3. Next kinds, same machinery (family ids 9+ in gs_mesh_kinds.h, mask bit = id): 10 / 15 (unlitAbLoop: ST not divided,
     its z from vf9 / vf8 alternating by block, `verticesUnlitAb`), 16 / 17 (posAbLoop, XYZ only); these use nlit::x
     (normalised operands, clamped FMAC, DIV as `vu1n::rcpv`; maddc's exact tiny path) - check those semantics in the
     shader. Then 13 / 14 (windLoop: per-triangle winding with pipelined state and exit registers: a vertex-pulling
     shader like the clip kinds'), 255 particles (ps2_vu1_pkt_part.inl), 3 (NoDiv + clipper), 33 / generic.
  4. deko3d shaders: `python -I tools/switch/dk_shaders.py ext/PS2Recomp-gpu17 ext/PS2Recomp-gpu17/switch/dk_variant_keys.txt
     ext/PS2Recomp-gpu17/ps2xRuntime/src/lib/gs/gpu/gs_dk_shaders_gen.cpp` after GLSL changes (not run yet for kind 2).
  5. Before any package: merge gow2-switch a2ad80f (gow2-gpu14 merged; CURRENT_DEFAULT is now update_gpu14b, Pb runs it).
  6. Milestone (all kinds exact on PC): one console check (console_hw.sh phases M M 1 2 3 1b Pb Pb 1b, mesh on), per-thread
     ms/f + fps; ask the user before CURRENT_DEFAULT / merge.
- To clean when done: port/gpu17/bin, port/gpu17/bin_a, port/gpu17/runs, port/gpu17/shots; ext/PS2Recomp-gpu17/out (4.8 GB).

## Native object renderer 3 (agent gow2-gpu18, 2026-11-17) - handoff
CURRENT_DEFAULT when started / ended: update_iopn40a -> update_gpu14b (changed by gow2-gpu14; console not used by me,
nothing built for it). Ext branch **gow2-gpu16** (worktree ext/PS2Recomp-gpu7), my commits 7352f99, 4bff85c, b38a929
(gpu17's eea8365 cherry-picked), 52cd917, 06f1838, 18d3a44 (framework: gs_mesh.h back-pressure), and the ring-quarter
fix 4ad0b0e. Not merged with gow2-switch (now 1645c95, CURRENT_DEFAULT update_iopn42c: merge it before any console package). Scripts port/gpu18/.
Details: [native-render.md](native-render.md) section 12.
- Done (PC): ALPHA 0xa4 FIX 128 fixed-function; every target-reading / self-sampling CPU batch drawn as barrier runs
  (`GOW_GS_HW_SELFRUN=0` old); barrier for draws sampling their own depth; tee shadow with its own GS memory copy;
  tee trace `pre=` / `afail=`; mesh back-pressure (pool half / ring quarter; `[gpu-mesh] waits`, `[gs-hw-mesh] overrun`);
  shader `rz()` keeps -0 (dk table regenerated). gpu19's framework items (RGBAQ slot words, last-vertex state in Cmd,
  wind-kind corner records) approved by me, to be implemented by gpu19 on top of 18d3a44.
- **Tee not 0** (t7: differs from present 9200; waits / overrun / selfread 0). Stage 2 (Skin / Lit set-up on the GPU),
  Skin28 and the clip kinds: not started.
- **Next steps** (same worktree / branch; `bash port/gpu18/pcbuild.sh` (~45 min after a gs_mesh.h change),
  `bash port/gpu18/tee_ab.sh <name>` (430 s, shots every 50 presents 6000-12000), traced run:
  `bash port/gpu18/run.sh <name> 1150 GOW_GPU_MESH=1 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE=1
  GOW_GPU_MESH_TEE_SHOTS=... GOW_GPU_MESH_TEE_TRACE=8800 GOW_GPU_MESH_TEE_TRACE_TO=10200`, `python -I port/gpu18/tracecmp.py`):
  1. Tee: the open leads in native-render.md section 12 (mesh batch that drew nothing; gpu19's last-vertex state; the
     GPU draw path per gpu17's CPU=1 control).
  2. Stage 2 design (compute pre-pass, my reading of the code): later tags' set-up = tset::tagT (ps2_vu1_pkt_setup.inl
     ~1202: H rows mo..mo+3, second matrix 16(ITOP + tag.w) when vi6 < 0, l456 / l362 / s82 per run; scaleRows4V,
     secondMatrixV, lightRows3V x2, texGen rows, then OnA<Skin>::setup's 20 rows), tag 0 = pathA (~638). lr / lr2 / m2
     carry over from the previous tag when not recomputed, so one compute invocation per run walking its tags in order is
     the simple form. Implement the VU-exact ops in GLSL (RZ product then RZ sum, FTZ keeping the sign, overflow to
     +-max: the head's mz / az) so the GPU equals the exact (Full) path everywhere and the CPU needs no bound tests;
     check with a SETCHK readback (0 ulp incl. zero signs) vs CPU tagT + kSetup.
- To clean when done: port/gpu18/bin, port/gpu18/runs, port/gpu18/shots; port/gpu16/{bin,runs,shots} (gpu16's, kept).

## Other VU1 kinds on the GPU mesh path 2 (agent gow2-gpu19, 2026-11-17) - handoff
CURRENT_DEFAULT when started: update_iopn40a; when ended: update_iopn42c (gow2-iopn42's; gow2-switch 1645c95: merge it
before the next package). Console not used, nothing built for it. Ext branch **gow2-gpu17** (worktree
ext/PS2Recomp-gpu17), rebased onto gow2-gpu16 18d3a44 + gpu18's 4ad0b0e (6d10f65). Framework owner now gow2-gpu21
(gow2-gpu16, ext/PS2Recomp-gpu7): it cherry-picks my framework commits. Details: [native-render.md](native-render.md)
section 11 (families 9 / 10, framework items).
- Commits (ext, gow2-gpu17): 875b398 families 9 (kinds 10 / 15 unlitAb, `GOW_GPU_MESH` 0x200) and 10 (16 / 17 posAb,
  0x400): models, shader, worker records (`meshu::tag(fam, ...)`, ineligibility reasons); ps2_vu1_pkt.inl back to CRLF
  (gpu17's commit had made it LF: rebases would conflict on every line). d872d8d **framework (2)** Cmd::last* +
  gsmesh::setLast + GS::meshDraw leaves the frontend's ST / RGBAQ state as the CPU batch would. d12284e / 84fa859 meshu
  back-pressure waits (as gpu18's). 8122669 **framework (1)** draw-time ST / RGBAQ (Cmd::gs*, gsmesh::tagLacks, slot 22 ->
  24 qwords, words 88-92, ExpandMesh + meshOut). b7bf514 meshu GIF layouts generalised. 7a0ffbb dk table regenerated.
- Measured (c1 / c2, PC, before items 1 / 2): kind 2 still exact on the rebased tree (CHECK 0 / 14.8 M, VSTATE 0 / 213,820
  runs, KEYCHK 0); VCHK prints nothing when combined with VSTATE (run it alone). Families 9 / 10 convert nothing yet: kind
  10 / 17 runs are all on the clip path (undo: the clipper reads their loop outputs -> with GPU clipping); kind 15's
  batches are PACKED ST XYZ2 (hi 0x52, S 2) -> need item (1) (now in); kind 16's layout: census pending (S >= 1 allowed).
- **Next (fresh agent)**: build (`bash port/gpu17/pcbuild.sh`; a full rebuild after the gs_mesh.h change was running),
  then: (a) run `GOW_GPU_MESH=0x700 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1`
  (`bash port/gpu17/run.sh <name> 300 ...`): families 9 / 10 `[gpu-mesh-ab]` / `[gpu-mesh-pos]` runs > 0, check bad 0,
  vstate 0; kind 16's `gif not converted` lines if any; (b) a VCHK run alone (`GOW_GPU_MESH=0x700 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_VCHK=1`, `[gs-hw-vchk]`);
  (c) the tee after item (2) (main asked: does the late-frame difference shrink? `GOW_GPU_MESH=0x130 GOW_GPU_MESH_TEE=1
  GOW_GPU_MESH_AFAIL=1` shots 6000-14000 as gpu17's t2, `python port/gpu13/teediff.py`); tell main + gpu21 the result and
  any fix commit ids. Then item (3) (wind 13 / 14 / 8 / 9 corner records, design in native-render.md section 11; gpu21
  cherry-picks the VCHK / pool parts), 255 particles, 3, 33 / generic.
- Note: python edits on Windows must write bytes (open(p, 'wb')) to keep each file's line endings; heredocs through the
  shell hook turned "\\n" into real newlines once (fixed with the Edit tool).
- To clean when done: port/gpu17/bin, port/gpu17/runs (c1, c2 here), port/gpu17/shots, ext/PS2Recomp-gpu17/out.

## Native object renderer 4 (agent gow2-gpu21, 2026-11-17) - handoff
CURRENT_DEFAULT when started / ended: update_gpu14b (unchanged; console not used, nothing built for it). Ext branch
**gow2-gpu16** (worktree ext/PS2Recomp-gpu7): gpu19's framework items cherry-picked (9acc7e9 = d872d8d last-vertex
state, 4cb0035 = 8122669 draw-time ST / RGBAQ slot words), eab1205 (tee fix), ed3eea7 (dk table). Not merged with
gow2-switch. Scripts port/gpu21/. Details: [native-render.md](native-render.md) section 13.
- **Tee cause found and fixed**: the GPU mesh path's backend state was namespace-scope in gs_hw_backend.cpp, shared by
  the tee's two renderers (two GS threads); now per `GSHwBackend::Impl`. t1: 120 of 121 shots 0 px (one 0.0009 %).
  Console unaffected (one renderer). gow2-gpu17 should take eab1205 (its kind-2 tee had the same cause).
- **Stage 2 / Skin28 / clip kinds: not started** (notes in native-render.md section 13).
- **Next steps**: (1) trace the 11700 residual (`port/gpu21/run.sh <n> 1150 ... GOW_GPU_MESH_TEE_TRACE=11600
  GOW_GPU_MESH_TEE_TRACE_TO=11750`, `python -I port/gpu21/tracecmp.py`); (2) stage 2 design questions (exit state /
  carries vs VSTATE), then the compute pre-pass; (3) milestone console check after merging gow2-switch head (ask first).
- To clean when done: port/gpu21/bin, port/gpu21/shots (port/gpu18 bin / runs / shots removed).

## Other VU1 kinds on the GPU mesh path 3 (agent gow2-gpu22, 2026-11-17) - handoff
CURRENT_DEFAULT when started and ended: update_iopn42c (gow2-switch 1645c95). Console not used, nothing built for it (the
milestone "all my kinds exact on PC" is not reached yet). Ext branch **gow2-gpu17** (worktree ext/PS2Recomp-gpu17).
Details: [native-render.md](native-render.md) section 11.
- Commits (ext, gow2-gpu17): 978b23b meshu: S = 1 tags (kind 16 XYZ2 only) indexed at[-1] -> segfault with GOW_GPU_MESH
  bit 10; CHECK compares STQ / RGBA only where the input has them; `many` reasons + S histogram. c64376b = gpu21's
  eab1205 (backend mesh state per renderer; ed3eea7 skipped: no GLSL change, my dk table 7a0ffbb stays valid). bf75bf8
  kind 3's callback form (Div loop) as family 8. 9f2d707 `GOW_VU1PKT_PARTCENSUS=1`. Main repo: docs commits.
- Checks (PC, fight, 0x700): CHECK 0 bad (205.7 M family-8 vertices incl. kind 3 cb, 1.2 M family 9, 0.94 M family 10),
  VSTATE 0 diffs (17 reports), KEYCHK 0 of 3.47 M; VCHK alone 0 of 65.3 M vertices / 0 lists. Tee: without eab1205 still
  45 / 81 differing (change 2 alone did not shrink it); with it, 0x730: 78 / 78 shots 0 px.
- Kinds now converting on PC: 2, 3 (callback form), 15, 16 (wide kind-16 vertices still exact: `wideQ`).
- Note: an .inl edited while a build compiles is not rebuilt by the next build (obj newer): touch it again.
- One c4 run (CHECK + VSTATE) stopped logging at 180 s (process alive till the kill); c5 with the same flags ran the whole
  300 s: not reproduced.
- Continued after the first handoff: b75317f (ext) dumps the first particle packets per routine; layouts in section 11
  (sprite: one PACKED tag, strip of 4 with FST 1 = UV; strip1: two tags, a Gouraud triangle fan, NLOOP segs + 1). The
  mesh path lacks FST 1, fans and many-packets-per-command: framework items for the owner (gow2-gpu23) first.
  Wind: tv::wind::pass (ps2_vu1_pkt_vtx.inl) is a 3-stage software pipeline whose state (Pipe) carries across tags
  and into the exit registers; the corner-record design of section 11 still applies.
- **Next (fresh agent)**: particles (census + GPU design in section 11: strip1 / sprite / axes = 99.5 % of the drawn
  elements, routine ~half of the time), then wind 13 / 14 / 8 / 9 (corner records, item 3), 3's own NoDiv form, 33 /
  generic (lit-family loops: tv::mesh side). Then the milestone console check (console_hw.sh M M 1 2 3 1b Pb Pb 1b, mesh on).
- To clean when done: port/gpu17/bin, port/gpu17/runs, ext/PS2Recomp-gpu17/out.


## GS thread on the GPU 3: pulled runs (agent gow2-gpu20, 2026-11-17) - handoff
CURRENT_DEFAULT when this section was started: update_gpu14b, now update_iopn42c (nothing installed by me). Ext branch
**gow2-gpu20** (worktree ext/PS2Recomp-gpu20, from gow2-switch 1645c95, head 17435db; not merged). Scripts port/gpu20/
(build_sw.sh on /root/src-gpu20 + /root/gpu20-switch-build = gpu14's copies renamed; pcseed.sh / pcbuild.sh / run.sh:
PC build of the worktree, seeded from ext/PS2Recomp-gpu7; runcon / waitrun / fullcheck.sh). Details
[gs-gpu.md](gs-gpu.md) "Pulled runs".
- Step 1 of the vertex-pulling milestone built: strip / fan runs are appended as they came and drawn by an instanced
  vertex stage (one instance per triangle, kick flags / ADC on the GPU, corner order unchanged); the GS stage hands
  over each run's extent (GSKickRunInfo, SubmitKicksRun); GSThread no longer walks runs, builds indices or scans the
  extent. deko3d: 12 attributes, divisors, large pointers, instanced draws.
- **Exactness**: console c1 (`GOW_GS_HW_RAWCHECK=4`, M + 1b): raw check 110 M vertices bad 0 (shared word decode +
  kick field), pulled triangles 74.7 M compared, 0 different; run extents 0 bad. PC GL: pulled triangles 0 bad.
- **Candidate update_gpu20a** (main md5 4514d018bf0b79baeaa15851b3ae8dc1, inputs-ee2, lang patch / overlay as the
  default): full check f1 (max, `M M 1 2 3 1b Pb Pb 1b`) + f2 (default clocks, `1b Pb Pb 1b`) vs update_iopn42c: all
  ACCEPT ok, screenshots right, default restored + md5 read back, SD = logs / users / lang. Fight GSThread 10.94 vs
  11.45 ms/f (max), 11.94 vs 12.80 (default clocks); draw() grew ~0.7-1 ms/f (per-segment attribute rebinds), so the
  net gain is small; fps unchanged. **Not merged, not installed: ask the user** (merge-only gow2-switch).
- **Next steps** (fresh agent, same worktree / branch): (1) cut the per-segment cost: fixed pull pointers +
  `firstInstance` = segment base (check on console that deko3d's base instance moves per-instance fetches; the raw /
  pull check catches a wrong picture only indirectly, so add a GPU-side check of one segment), no program switch back at
  the end of a pass; (2) step 2 of gs-gpu.md "Next milestone": the GS stage writes runs straight into a CPU-cached
  deko3d ring (fence-retired), Op::Kicks carries the offset, no chunk -> stream copy; (3) step 3: PACKED decode on the
  GPU. The PC GPU's raw check shows 1-ulp Z24 conversion differences (unchanged code; console 0) - PC only.
- To clean when done: /root/src-gpu20, /root/gpu20-switch-build, /root/elf_update_gpu20*.elf, port/switch/out/update_gpu20*,
  ext/PS2Recomp-gpu20/out (PC build, ~5 GB), port/gpu20/runs, c1, f1, f2. gpu14 leftovers deleted (port/gpu14 run
  data, update_gpu11* / update_gpu14a packages, /root/elf_update_gpu11*/14b).

## Wind kinds on the GPU mesh path (agent gow2-gpu24, 2026-11-17) - handoff
CURRENT_DEFAULT when started: update_iopn42c; when stopped: update_gpu20m (gow2-switch 734b420, gpu25's). Console not used.
Stopped early on main's order. Ext branch **gow2-gpu17** (worktree ext/PS2Recomp-gpu17). Details: [native-render.md](native-render.md)
section 11 "Family 11".
- Commits (ext): 1e2f3a1 **framework** (for gpu23: Cmd::pad -> extra, upload poolBase + nVerts + extra, VCHK over corner
  records); 50520de family 11 (worker tv::meshw in ps2_vu1_pkt_mesh_wind.inl, windTag tail / window, model
  gsmesh::kinds::wind, shader meshWind, dk table); 71b5005 S 1 tags as wide records (all fight tags are S 1), particle-quad
  vertices written exactly, dk table regenerated (uam compiles the fp64 path).
- Checks (PC fight, `GOW_GPU_MESH=0x800`, 300 s, run w3): CHECK 0 bad of 45.2 M vertices (exit registers 0, memory 0),
  VSTATE 0 diffs (13 windows), KEYCHK 0 differing; ~2,770 wind runs / s converted (kinds 8 / 9 are clip path: ineligible).
- **Open**: VCHK run w4 printed nothing: `[gs-hw-mesh] gpu batches 0 ... cpu batches 27744`: every family-11 command is drawn
  by the CPU path (ExpandMesh), so the GPU shader was never used / checked. Next: find the backend gate that sends family 11
  to the CPU (family allow-list / mask in gs_hw_backend.cpp submitMesh or GS::meshDraw), then VCHK alone (0x800), tee
  (`GOW_GPU_MESH=0xF30 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_AFAIL=1`), then the milestone console check.
- Kinds 22 / 31-33 (generic, Lit machinery): gpu23 says not his; main decides.
- To clean when done: port/gpu17/runs (w1-w4), port/gpu17/bin, ext/PS2Recomp-gpu17/out.

## Native object renderer 5 (agent gow2-gpu23, 2026-11-17) - handoff (stopped: user out of tokens)
CURRENT_DEFAULT when started / ended: update_iopn42c / update_gpu20m (set by gpu25; console not used by me, no lock
held, nothing built for it). Ext branch **gow2-gpu16** (worktree ext/PS2Recomp-gpu7): d5794e9 (precise gl_Position +
tee shot shortcut), 13a8afa (KINDTIME later-tag split), **5718cd2 (stage 2)**, 1a5474d (deko3d table). Not merged with
gow2-switch (head now 734b420). Scripts port/gpu23/. Details: [native-render.md](native-render.md) section 14.
- **Tee 0**: t2 121 / 121 shots 0 px (6000-12000, Skin mesh). VCHK=2 did not stop in 200 s.
- **Stage 2 (Skin / Lit later tags' set-up in the vertex stage)**: SETCHK 8.43 M tags 0 bad, VCHK 87.5 M vertices 0 bad,
  VSTATE packets / carry 0 (data only 931 / 933 / 934 = TAIL=1 scratch, same with SET=0). Tee with stage 2 not run.
  Layout change for every kind: kConstQw 24 (kRows 20), kSlotQw 28 / slot stride 112 words (told gpu22 / gpu24; gpu24's
  1e2f3a1 on gow2-gpu17 still has "* 96u" rep strings: fix when merging).
- PC timing: Skin later-tag set-up 0.61 -> 0.33 us / run, but kick +0.12 (setLast recomputes the last tag's rows):
  net equal. Next: skip deferring the last tag (`t + 1u < nTags`), re-time; tee with `GOW_GPU_MESH=5` + stage 2.
- Not started: Skin28 (6 / 28), clip kinds 10 / 11 / 12 / 17 (GPU clipping), gpu22's particle requests (FST 1 UV, fans,
  one command for many packets). Milestone console check not done.
- To clean when done: port/gpu23/bin, port/gpu23/runs, port/gpu23/shots.

## GS thread on the GPU 4: base-instance segments (agent gow2-gpu25, 2026-11-17) - handoff (stopped: user out of tokens)
- Step 0 done: gow2-switch 734b420 = --no-ff merge of gow2-gpu20 17435db (tree = 17435db); rebuilt update_gpu20m main md5
  4514d018 = update_gpu20a; CURRENT_DEFAULT = update_gpu20m, installed (restore-only console_hw run port/gpu25/inst0,
  read-back md5 ok, SD = logs / users / lang, lock released). gpu23 / gpu24 told.
- Ext branch **gow2-gpu25** (worktree ext/PS2Recomp-gpu20, from 734b420, WIP 0346c0e, **does not build yet**): API
  `DrawArraysInstancedBaseInstance` (GL loader; deko3d passes firstInstance to dkCmdBufDraw and binds SSBO 2 for the vertex
  stage), `vaoPull[2]` (strip / fan) with fixed pointers set once (corner c at +c vertices, fan corner 0 divisor 2^30),
  check shader `kVsPullCheckMain` + `programPullCheck` / `pullCheckBuf` / `locPullSlot` (ivec4) made under RAWCHECK.
  Still to do: rewrite `drawPulled` (one `DrawArraysInstancedBaseInstance(..., first + sg.first)` per segment, bind
  vaoPull[fan] only on change, no switch back at the end), add a `pullFirst` flag (draw() selects the pull program /
  vaoPull[0] when pullSegs[0].idxPos == 0, reset at the end of draw()), `pullGpuCheck(first, raw)` after pullCheck
  (draws every segment with the check program, reads SSBO 2 back, compares 10 words per (instance, corner) with
  raw[fan && c == 0 ? first : first + m + c]; counters gpuChecked / gpuBad / gpuFull in PullDiag + reportPull). The
  prepared patch text failed in a shell heredoc (apostrophes); nothing of it is in the tree. deko3d's base-instance fetch is
  not confirmed yet (needs the console check). Scripts port/gpu25/ (runcon.sh, waitrun.sh = gpu20's renamed).
- Cleanup still pending: gpu20's leftovers (status section above) incl. ext/PS2Recomp-gpu20/out (~5 GB);
  port/switch/out/update_gpu20a (= update_gpu20m) can go once nobody needs it. /root/src-gpu20 + /root/gpu20-switch-build
  are still the build copies for gow2-gpu25 (BRANCH=gow2-gpu25 port/gpu20/build_sw.sh <name>).
