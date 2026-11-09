# Nintendo Switch build

Status (2026-11-09, agent gow2-switch): the GoW II Switch runner **builds** and is packed as an NSP and as a code-only
update under `port/switch/out/` (not in git). It has **never run on a console** (the console is not available until
the user says so) and was not installed. Everything below "First console test" is the plan for that day. The
installed emulators (Citron, yuzu) cannot run deko3d builds at all, GoW1's included ("Emulator test").

The GoW1 Switch pipeline (GoW1 repo: `docs/switch.md`, `docs/switch-deko3d.md`, `docs/performance.md`,
`docs/saves.md`) is reused unchanged in shape: devkitPro in WSL, deko3d GS renderer, native VU1 on its own core, the
Switch threading / audio / per-account saves / env.txt / log ring. Only what GoW II needs differently is described here.

## How GoW II joins the pipeline
| | GoW1 | GoW II |
|---|---|---|
| ext branch | GoW1 WSL tree `/root/src-mlang` (not a git repo; mirrored by ext branch `gow1-switch`) | `gow2-switch` = `gow2` (PC work) + `gow1-switch` merged + the Switch settings below |
| WSL source tree | `/root/src-mlang` | `/root/src-gow2` (exported from `gow2-switch` by `tools/switch/build_switch.sh`) |
| WSL build folder | `/root/gow-switch-<name>` | `/root/gow2-switch-build` |
| title ID | 0100D0D0600A0000 | **0100D0D0600C0000** (`port/switch/nsp/gow2.json`, npdm name GodOfWar2) |
| NSP name / home menu | God of War | **God of War II** (`port/switch/out/God of War II.nsp`) |
| SD folder (log, env.txt, saves) | `sdmc:/switch/gow/` | **`sdmc:/switch/gow2/`** |
| saves | `sdmc:/switch/gow/users/<uid>/play.mcd` | **`sdmc:/switch/gow2/users/<uid>/play.mcd`** (same per-account logic, GoW1 docs/saves.md) |
| boot ELF | `romfs:/disc-usa/SCUS_973.99` (else SD) | `romfs:/disc-usa/SCUS_974.81` (else `sdmc:/switch/gow2/disc-usa/`) |
| code-only update | `atmosphere/contents/0100D0D0600A0000/exefs` | `atmosphere/contents/0100D0D0600C0000/exefs` |
| languages | `lang/` overlays in the RomFS | none (USA disc, English only; the runtime logs "missing: plain USA disc") |

The two titles can be installed side by side: different title IDs, SD folders, save cards and exefs override folders.

**Why a separate tree instead of merging into `/root/src-mlang`**: `gow2` changes shared runtime code that GoW1's
console build depends on (COP0 Count, SetupThread argv, the native VU1 exactness paths, IOP override gating, ioman host
files, GS shuffle / sampling rules). Each is meant to be GoW1-neutral, but none was measured on GoW1 on the console,
and GoW1's tree must keep producing the identical build. So GoW1's tree is not touched (checked: checksums of all
6855 files of `/root/src-mlang` before and after this work are equal; GoW1's committed deko3d table was not
regenerated). A later merge of `gow2-switch` back into GoW1's
tree needs a GoW1 console regression run (fps sweep + boss cards, GoW1 docs/switch-sweep.md) first.

The only change made for the per-game settings is GoW1-neutral by construction: `ps2_switch_runtime.cpp` builds every
SD path from `PS2X_SWITCH_APP_DIR` (default `"sdmc:/switch/gow"`) and the RomFS check from `PS2X_SWITCH_DISC_ELF`
(default `"SCUS_973.99"`) by string-literal concatenation, so with the CMake options empty (GoW1) the compiler sees
the same literals and no extra define. Checked: GoW1's and gow2-switch's `ps2_switch_runtime.cpp`, compiled with
GoW1's exact compile command (`/root/gow-switch-mlang/compile_commands.json`), give identical code and data (the
objects differ only in debug line numbers, which the NSO does not carry).

## What the GoW II Switch runtime contains (ext branch `gow2-switch`)
- Everything from `gow2` (docs/status.md): GoW II boot fixes (SetupThread argv, COP0 Count on the guest clock, ioman
  host files, IOP native overrides gated by module hash, GoW II LIBSD on the native SoundEngine), **native VU1
  exactness** (`ps2_vu1_native.h`: maddc underflow / cancellation test and `maddExact`, `fcar` MAC flags, the flags
  carrier; NEON paths `vceqzq` / `macBitsNeon` are compiled for the first time here), **GS shuffle on texel centres and Z
  source by last depth write, 2x render-target sampling** (`gs_hw_backend.cpp`), **movie audio** (sceIpuInit no longer
  runs GoW1's setD4_CHCR, PSS SShd codec, **scratchpad DMA interleave** D_SQWC), the frame clock / movie catch-up and
  **pnach support** (`GOW_PNACH`, docs/patches.md) in `gow2_overrides.cpp`.
- GoW1 Switch tree up to kx1 (KIexster fixes: memory card crash safety, SPR chain STR bit, callback stacks above the
  runtime pools, MPEG program end, cdvd, EE scheduler, sound engine). These are not in the PC branch `gow2` yet.
- **deko3d shaders regenerated** from the GoW II backend: `tools/switch/dk_shaders.py` (copy of GoW1's) over the
  `gow2-switch` worktree, draw-variant keys = GoW1's 67 (`switch/dk_variant_keys.txt`); 79 programs, 0 failures. The
  table `gs_dk_shaders_gen.cpp` is committed in the branch. uam is not deterministic: two runs over the same sources
  differ in a few scheduling bytes in 5 shaders (GoW1's own table regenerated today differs from its committed one the
  same way), so compare shader tables by the source hashes, not the bytes.
- Generated inputs that are not in git come from a working PC build (snapshot in WSL `/root/g2sw/inputs`):
  `ps2xRuntime/src/runner/*` (6585 function starts, `gow2_overrides.cpp`), `ps2xRuntime/include/ps2_recompiled_*.h`
  (sync_runner puts them there; the copies in `src/runner` are stale and are overwritten), `ps2xIOP/src/native/iopn_*.cpp`,
  and the VU1 C++ (`out/build/ps2xRuntime/vu1_generado`, `vu1n_generado`, generated with `--locals` as the Switch needs).

## Build
Free RAM first: ~6 GB with 10 jobs (each generated-code unit takes ~0.5-1 GB); WSL builds one at a time.

    # Git Bash; SNAP=1 refreshes the generated inputs from ext/PS2Recomp (tell the PC agent first)
    MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/tools/switch/build_switch.sh"
    # deko3d shaders after any change of gs_hw_backend.cpp's GLSL (Windows Python, uam in WSL), then commit the table
    python -I tools/switch/dk_shaders.py ext/PS2Recomp-switch ext/PS2Recomp-switch/switch/dk_variant_keys.txt ext/PS2Recomp-switch/ps2xRuntime/src/lib/gs/gpu/gs_dk_shaders_gen.cpp
    # packages (WSL), output in port/switch/out/
    bash port/switch/nsp/make_romfs_links.sh                  # Git Bash, once: RomFS = hard links to disc/
    MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/.../port/switch/nsp/make_update.sh"            # code-only update
    MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/.../port/switch/nsp/build_nsp.sh" <prod.keys>  # full NSP

- `ext/PS2Recomp-switch` is a git worktree of `ext/PS2Recomp` on `gow2-switch` (the PC agent's checkout stays on
  `gow2`). To bring new PC work over: `git -C ext/PS2Recomp-switch merge gow2`, regenerate the deko3d table if the GS
  GLSL changed, `SNAP=1` build.
- Keys: the user's `prod.keys` (Citron's copy, `%APPDATA%\citron\keys\prod.keys`) is read by build_nsp.sh and a
  filtered copy is deleted after packing; never commit or copy them.
- First full build: ~36 min at JOBS=10 (WSL peak ~6.5 GB; 24 jobs reached 14 GB and was stopped). An unchanged rerun
  is a no-op ("ninja: no work to do"). ELF `/root/gow2-switch-build/ps2xRuntime/ps2EntryRunner.elf` (1.2 GB with
  symbols, for addr2line on crash offsets), NRO next to it (100 MB; GoW1 ~70 MB).

## Built packages (2026-11-09, not installed)
From ext `gow2-switch` ae99160, runner snapshot of 2026-11-09 00:30
(6585 function starts), VU1 C++ of the PC build of 00:33:
- `port/switch/out/God of War II.nsp`: 8 200.8 MB (8 599 198 936 bytes), title 0100D0D0600C0000, version 0, RomFS =
  `disc/` without mc0/mc1 and screenshots (18 files, `make_romfs_links.sh`).
- `port/switch/out/update/atmosphere/contents/0100D0D0600C0000/exefs/` (`main` 49.3 MB NSO + `main.npdm`): the
  same program as a code-only update, for after the NSP is installed.
- Not installed, not copied anywhere else (builds stay local).

## First console test (when the user makes the console available; ask before using it)
**Handheld mode only**: every console test and every fps measurement is done with the console in handheld mode, not
docked. The game is optimized for handheld; docked runs at full power and overstates fps. Emulators that have a
handheld/docked setting are set to handheld too (Citron: `use_docked_mode=0`, see "Emulator test").

Install path: the code-only update cannot be used first (it needs an installed GoW II NSP): install
`God of War II.nsp` (DBI / sphaira over the network as GoW1). Then, in this order, one item per run, log
`sdmc:/switch/gow2/log.txt` (previous run: `log_prev.txt`) pulled after each:
1. **Boot**: HOME shows "God of War II" with the GoW II icon, the user picker appears, the log shows
   `[switch] saves: sdmc:/switch/gow2/users/<uid>/play.mcd`, the boot ELF opens from `romfs:/disc-usa/SCUS_974.81`.
   GoW1 still starts and still uses `sdmc:/switch/gow/` (no shared folder).
2. **Legal screens + intro movie with sound** (movie audio / scratchpad DMA interleave on ARM).
3. **Title menu** (deko3d shaders: no `[gs-dk] no deko3d build of a shader ... (uber used)` storms; each such key goes
   into `switch/dk_variant_keys.txt`, regenerate).
4. **New Game -> first gameplay (Colossus of Rhodes)**: no green layer, no flat polygon over the sky, light shafts
   fade (the GS shuffle fixes), fps in the log (`GOW_PERF_DIAG=1` in env.txt for the per-thread budget).
5. **Native VU1**: no `[vu1nat-skip]` floods; the NEON exactness paths are new code: if geometry is wrong,
   `GOW_VU1_NATIVE=0` in env.txt (compiled programs) tells VU1 from GS; `GOW_VU1_NATIVE_RUN=0` turns off GoW1's
   hand-written families.
6. **Save and load** on two accounts (new card per account, "format card" offer on the first save).
7. **Pad**: Nintendo layout (A = Cross), sticks, rumble.

Fallback if the first run goes badly (stutter, movie out of sync, game speed wrong, hang at a VSync or in a movie):
`GOW_FCLK_CATCHUP=0` in env.txt turns off the frame-clock catch-up (`gow2_overrides.cpp`: before the VSync wait
0x186D38 and `catchUpToHost` in the movie loop 0x191BD0). It is on by default and written for a slow CPU, but was only
tested on the PC; compare one run with and one without it.
Restore after every run: delete test env.txt lines, keep `sdmc:/switch/gow/` (GoW1) untouched.

## Emulator test (2026-11-09): the shipped build cannot be checked in an emulator
Emulators on this PC: **Citron** (GoW1 repo `ref/citron/citron-cmd.exe`, nightly 0237a9b88; data `%APPDATA%\citron`)
and mainline **yuzu** (2024-01-01, `C:\Users\lovas\Claude\Far Lone Sails\yuzu\yuzu-windows-msvc\yuzu-cmd.exe`; it
creates `%APPDATA%\yuzu` on first start). No other Switch emulator is installed.

How it was run (no focus stealing: `Start-Process -WindowStyle Minimized -PassThru`, stopped by its PID):
- NSP: `citron-cmd.exe "port\switch\out\God of War II.nsp"` (Citron reads `%APPDATA%\citron\keys\prod.keys`).
- NRO: `citron-cmd.exe <sdmc>\switch\gow2\<x>.nro`; the NRO has no RomFS, so the disc goes to
  `<sdmc>\switch\gow2\disc-usa\` (PART1/2.PAK as NTFS hard links to `disc\`, the 16 small files copied; set up in
  Citron's SD). yuzu reaches the same SD with `sdmc_directory=C:/Users/lovas/AppData/Roaming/citron/sdmc`.
- Handheld mode in both (`use_docked_mode=0` in `config\sdl2-config.ini`; the game logs `[switch] mode handheld`).
- `<sdmc>\switch\gow2\gow2.pnach` is PCSX2's `SCUS-97481_2F123FD8.pnach` for `GOW_PNACH` (not reached, see below).
- Logs: the game's `<sdmc>\switch\gow2\log.txt` (written from a ring every 100 ms: a crash in the first 100 ms
  leaves it empty), the emulator's `log\citron_log.txt` / `log\yuzu_log.txt`, and Windows' Application event log
  (the emulator process's own crash).

Results (all crashes are of the emulator process, not of the guest):
| run | result |
|---|---|
| NSP, Citron | starts; RomFS + ExeFS of 0100D0D0600C0000 load; account picked: `sdmc:/switch/gow2/users/<uid>/user.txt` created (GoW II's own folder); citron-cmd aborts (0xc0000409 in ucrtbase) 3.2 s in, at the GPU service init by deko3d |
| GoW1 deko3d NRO (console-proven), Citron | the same abort right after `[gs-dk] init: queue` (as in GoW1's docs/switch-deko3d.md) |
| deko3d NRO (`/root/gow2-switch-build/.../ps2EntryRunner.nro`), yuzu | gets further: env.txt read, `sdmc:/switch/gow2` paths, boot ELF from the SD, deko3d device, queue, swapchain, `79 shaders, swapchain 1280x720`, all IOP modules as native code, 989snd, pad, memory card `sdmc:/switch/gow2/users/none/play.mcd` (no account in an NRO launch); then yuzu dies of an unhandled C++ exception (0xe06d7363) before the first frame |
| GoW1 deko3d NRO, yuzu | the same yuzu exception, after its first presents |
| GL test variant (`PS2X_SWITCH_DEKO3D=OFF`, built only for this test, not kept), Citron / yuzu | boot as far as the first render target, then the emulator dies: Citron's shader recompiler hits "Invalid insn" on the nouveau shaders and aborts; yuzu throws as above. GoW1's old GL NRO still runs in Citron (with a black picture, as documented in GoW1's switch.md) |

Conclusion: both emulators fail on deko3d itself, and fail identically on GoW1's build that works on the console,
so this is an emulator limitation, not a GoW II bug. The boot path up to the renderer (paths, env.txt, RomFS, user
account and save folder, IOP, sound driver init) works on the ARM build. Title screen, intro movie with audio,
in-engine scenes, gameplay with Skip Cutscenes and the green-layer check **could not be tested** (no frame is ever
shown), so no screenshots exist. Even a GL build would show a black picture in Citron. These checks need the console
(see "First console test").

## Risks
- **Never run on ARM**: the GoW II runtime changes were built and tested only with MSVC on x86. NEON code paths of
  the native VU1 exactness fixes (`maddc` underflow test, `macBitsNeon`, `fcar`) compiled for the first time here;
  a wrong lane mask shows as broken geometry, not as a crash.
- **Speed**: GoW II on PC runs ~45-55 fps with native VU1; GoW1 on the console reaches 40-60 with heavy Switch-only
  tuning. GoW II scenes are heavier (more VU1 blocks, the shadow pass with CT16 shuffles every frame), so expect
  well under 30 fps at first; no GoW II Switch profile exists yet.
- **deko3d variant keys**: GoW1's 67 keys only; GoW II draw variants missing there fall back to the uber program
  (slower, correct). Collect GoW II keys from a PC run with `GOW_GS_HW_STATS=1` and console logs.
- **VU1 coverage**: native blocks exist only for the captured micro memories (title, intro movie, early scenes,
  combat tutorial); other scenes run the compiled programs (much slower on the A57).
- **Memory**: GoW II's runner is larger (6585 functions); the NRO/NSO size and heap headroom on the 4 GB console
  were not checked beyond a successful link.
- **kx1 divergence**: the Switch branch has GoW1's kx1 fixes, the PC branch `gow2` not yet: a PC/Switch behaviour
  difference in memory card, MPEG end-of-program or callback stacks may come from that.
- **Shared-tree merge**: GoW1's tree does not have the GoW II changes; whoever merges must re-run GoW1's console
  checks (see above).
