# Nintendo Switch build

Status (2026-11-09): **installed on the console and boots to the title menu** (see "First console run"); in-game
input from the remote bot still blocked. Update 3 (deko3d keys, VU1 families on the A57, audio limiter, sprite sampling, pad) is built, not
installed ("Update 2"). Earlier (agent gow2-switch): the runner builds and is packed as an NSP and as a code-only
update under `port/switch/out/` (not in git). "First console test" is the plan, "First console run" what happened. The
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
| saves | `sdmc:/switch/gow/users/<uid>/play.mcd` | **`sdmc:/switch/gow2/users/<uid>/play.saves/`** (native save store, from gow2-hw1; an existing `play.mcd` there is migrated once and kept: [saves.md](saves.md)); same per-account logic, GoW1 docs/saves.md |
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
  `gow2-switch` worktree, draw-variant keys = GoW1's 67 + 12 GoW II keys (gow2-sw2: the 11 the first console run
  logged at the title screen and 200c03 from a PC gameplay run with `GOW_GS_HW_STATS=1`; `switch/dk_variant_keys.txt`);
  91 programs (79 draw variants), 0 failures. The
  table `gs_dk_shaders_gen.cpp` is committed in the branch. uam is not deterministic: two runs over the same sources
  differ in a few scheduling bytes in 5 shaders (GoW1's own table regenerated today differs from its committed one the
  same way), so compare shader tables by the source hashes, not the bytes.
- **Audio limiter** (gow2 199ee9b, merged in gow2-sw2): `SoundEngine::step` output limiter (`GOW_SND_LIMITER=0` off).
- **VU1 on the A57** (gow2-sw2, docs/vu1.md "Families on the Switch"): every GoW1 family runs natively (mask 0x3F,
  GoW1's tree 0x23), the exact paths compute in double instead of AArch64's software long double, FastOps::maddOne.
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

- **Inputs must match the repo**: build_switch.sh overlays `$INPUTS/runner/` (including `gow2_overrides.cpp`)
  on the branch (the IOP code: next item). A stale snapshot ships old game overrides (update_iopn15b was built with
  `/root/g2sw/inputs-iopn6`, whose `gow2_overrides.cpp` predates gow2-hw1's native save store and direct-hardware
  overrides). IOP agents build with `tools/switch/build_iop_sw.sh <update>` (inputs `/root/g2sw/inputs-iop`, refreshed
  from `port/overrides/gow2_overrides.cpp` before every build, stops if a copy
  differs); gow2-hw agents with `port/hw/build_sw.sh`. A candidate's console log must show `[mc2] native save store`.
- **Generated IOP code is always regenerated** (the `iopn_*.cpp` files are gitignored): build_switch.sh (so every
  Switch build: build_iop_sw.sh, port/hw, port/nat* via build_private.sh) runs `tools/iop/iopn_sync.sh copy` into its
  stage, which generates them with tools/iop/iopn_gen.py from `port/iop_mods` (the module dump) and
  `tools/iop/native_overrides.txt` (cache `/root/g2sw/iopn-gen`, keyed by the md5 of the generator, the overrides
  file and the dump), compares every file and **stops the build** on a difference / missing / extra file; the
  snapshot's `iopn/` is refreshed to the same files. A stale copy lacks newer override stubs: the compiled IRX code
  runs past the address and the native handler there never runs (2026-11-13: every `/root/g2sw/inputs*/iopn` lacked
  the `989nomid_irx 15778` stub). The stubs follow the branch being built: a line of native_overrides.txt with
  `since=<ext commit>` (the commit that adds its handler; every new line gets one) is generated only if `$BRANCH`
  contains that commit (`git merge-base --is-ancestor`), so a branch behind the list gets no handler-less stub (that
  would cost an interpreted instruction per pass, `interpreted=0` fails). PC builds: `bash tools/iop/iopn_sync.sh copy
  <worktree>/ps2xIOP/src/native` before cmake (`check` only verifies; in WSL, where git cannot read a Windows worktree,
  set `IOPN_GIT=ext/PS2Recomp IOPN_REV=<branch>`).
- `ext/PS2Recomp-switch` is a git worktree of `ext/PS2Recomp` on `gow2-switch` (the PC agent's checkout stays on
  `gow2`). To bring new PC work over: `git -C ext/PS2Recomp-switch merge gow2`, regenerate the deko3d table if the GS
  GLSL changed, `SNAP=1` build.
- Keys: the user's `prod.keys` (Citron's copy, `%APPDATA%\citron\keys\prod.keys`) is read by build_nsp.sh and a
  filtered copy is deleted after packing; never commit or copy them.
- Home-menu icon: `port/switch/nsp/icon.jpg`, made from `port/switch/icons/gow2_icon_v2_storm.png` (since
  2026-11-11): 256x256 Lanczos, baseline JPEG with 4:2:0 chroma, no EXIF (PIL `subsampling=2`, quality 92,
  `progressive=False`). The console draws "?" for 4:4:4 or optimized JPEGs (GoW1 docs/switch.md "Why the home menu
  showed ?"). `ICON=<jpg>` overrides it in build_nsp.sh.
  - Why v2: the user's image `gow2_icon_src.png` (512x512 RGBA, given 2026-11-09) is a cut-out: 70 649 pixels fully
    transparent and 44 569 partly (soft edges, the sky fading out above the temple and around the lightning).
    Composited on black (the first icon) it became a temple-shaped sticker on a flat black square, with dark halos
    where the soft edges faded into black.
  - The v2 backgrounds come from Nano Banana (Gemini image model) through the Antigravity CLI: `agy -p` with
    `--dangerously-skip-permissions`, in a scratch folder holding the source, asking for its `image-generator`
    subagent (no API key needed; `agy` is signed in). Gemini redraws the whole picture (mean abs difference over the
    source's opaque pixels 8-18 levels), so its output is used only as the background: the original RGBA is
    alpha-composited over it at 512x512, which keeps every opaque pixel of Kratos, temple and logo byte-identical
    (checked) and lets the soft edges blend into the new sky. Variants in `port/switch/icons/`:
    `gow2_icon_v2_storm.png` (dark blue storm clouds, chosen), `gow2_icon_v2_olympus.png` (red-orange storm sky,
    mountains and a cliff city: the close second), `gow2_icon_v2_dark.png` (charcoal-bronze gradient).
- **Control-only package** (new icon or name without moving 8.2 GB; the base NSP is on D: since 2026-12-25, docs/storage.md): `REUSE_NSP="/mnt/d/Claude Archive/GoW-Archive/gow2/port/switch/out/God of War II.nsp"
  VERSION=<above the installed one> build_nsp.sh <keys>` -> `port/switch/out/God of War II control v<VERSION>.nsp`
  (~0.6 MB). As GoW1: its content meta lists the installed NSP's program NCA (read with hactool from the cnmt,
  `HBP_REUSE_PROGRAM` of the patched hacBrewPack, `pfs0.py`) as a 0-byte placeholder plus the new control NCA, so it
  must be installed with sphaira, "skip if already installed" ON (with it off the empty file would replace the game).
  The home menu only refreshes the icon when the content meta version goes up, so each icon/name change needs a
  higher VERSION (65536, 131072, ...), and any later full NSP must be at least that version too.
  The icon package of 2026-11-09 is `God of War II control v65536.nsp` (580 824 bytes, program placeholder
  04e15fa681201eeb034b1241b1255cd7 = the installed v0 NSP's program, control 7544362621e832829cff1644048dda87,
  icon checked byte-equal inside it). **Installed 2026-11-09** (agent gow2-console3; the console's GoW II is now
  v65536, so the next icon/name change needs `VERSION=131072` and any later full NSP at least that): copied to
  `sdmc:/nsp/`, sphaira L -> `nsp` -> the file -> "Install Selected files?" Sì (touch the Sì button: `cmd touchHold
  830 469 150`), "Installed God of War II control v65536.nsp" in ~1 s; the HOME tile shows the new icon at once and
  the game still starts (update 5's exefs override runs). The NSP was deleted from the SD card afterwards. sphaira's
  setting lives in Y (Menu) -> Avanzato -> Install options -> "Skip if already installed" (`skip_if_already_installed`
  in `sdmc:/config/sphaira/config.ini`; it was already On).
  **v2 icon (2026-11-11)**: `God of War II control v131072.nsp` (629 976 bytes; program placeholder
  04e15fa681201eeb034b1241b1255cd7 as before, control a993a80e8667862584b04302cea670aa, cnmt version 131072, all 16
  icon_*.dat byte-equal to icon.jpg). Installed the same way; the config.ini no longer has the key (sphaira's default)
  but the Install options screen showed "Skip if already installed" On before installing. The HOME tile showed the
  storm icon at once, the game started to the title menu, the NSP was deleted from `sdmc:/nsp/`. The console's GoW II
  is now v131072: the next icon/name change needs `VERSION=196608`, any later full NSP at least 131072.
- **Code layout** (gow2-nat35): the link takes `switch/hot_order.ld` (CMake `PS2X_SWITCH_HOT_ORDER`, empty = off) as
  `ld --section-ordering-file` (binutils >= 2.43; devkitA64 has 2.46): the hot functions of a console sampler run
  (`GOW_PC_SAMPLE`), GSWorker's first, then GSStage, GSThread and GameThread's, are placed at the start of `.text` in
  that order, every function being its own section through `-ffunction-sections`. The file starts with
  `KEEP (*(.crt0))`: the ordered sections are inserted before everything else in `.text`, and without it the entry
  point moves. newlib's memcpy / memmove (assembly, a plain `.text`) are named by their archive member
  (`*libc.a:libc_a-memcpy.o`). Regenerate after a big change of the worker's code:
  `port/nat35/mksymsm.sh <update>` (WSL; the default's ELF), then `python -I port/nat35/mkorder.py
  port/nat35/symsm_<update>.txt.gz ext/<worktree>/switch/hot_order.ld 105000 330000 <run>/pcs_GSWorker.txt.gz
  <run>/pcs_GSStage.txt.gz <run>/pcs_GSThread.txt.gz <run>/pcs_GameThread.txt.gz:95`; a name the build no longer has
  is ignored by the linker. Same object code; only addresses change. GCC emits no `.cold` function parts without a
  profile; functions marked `cold` (the VU1 exact fallbacks, `VU1N_COLD`) go to `.text.unlikely`, which switch.ld
  places as one block after the ordered hot functions (not between them).
- First full build: ~36 min at JOBS=10 (WSL peak ~6.5 GB; 24 jobs reached 14 GB and was stopped). An unchanged rerun
  is a no-op ("ninja: no work to do"). ELF `/root/gow2-switch-build/ps2xRuntime/ps2EntryRunner.elf` (1.2 GB with
  symbols, for addr2line on crash offsets), NRO next to it (100 MB; GoW1 ~70 MB).
- Disk space: the WSL disk image (`%LOCALAPPDATA%\wsl\{...}\ext4.vhdx`) lives on C: and only grows. Every build copies its
  ELF to `/root/elf_<tag>.elf` (~1 GB); `tools/switch/prune_elf.sh` (run by build_private.sh; agents' own build scripts
  must call it too) keeps the newest 4 non-empty ones and never the CURRENT_DEFAULT's `elf_<default>.elf` (gow2-nat34,
  after a prune removed the default's ELF behind a 0-byte one). On 2026-11-12 225 ELFs (211 GB) and 136 old GoW1 build trees (45 GB) filled C:,
  the WSL root fs went read-only and every build failed. The image is sparse since then (`wsl --manage Ubuntu
  --set-sparse true`); space freed inside WSL is reused before the image grows. Keep C: above ~10 GB free.

## Built packages (2026-11-09, not installed)
From ext `gow2-switch` ae99160, runner snapshot of 2026-11-09 00:30
(6585 function starts), VU1 C++ of the PC build of 00:33:
- `port/switch/out/God of War II.nsp` (since 2026-12-25 at `D:\Claude Archive\GoW-Archive\gow2\port\switch\out\`): 8 200.8 MB (8 599 198 936 bytes), title 0100D0D0600C0000, version 0, RomFS =
  `disc/` without mc0/mc1 and screenshots (18 files, `make_romfs_links.sh`).
- `port/switch/out/update/atmosphere/contents/0100D0D0600C0000/exefs/` (`main` 49.3 MB NSO + `main.npdm`): the
  same program as a code-only update, for after the NSP is installed.
- Not installed, not copied anywhere else (builds stay local).

## Update 3 (2026-11-09, agent gow2-sw2; tested on the console, superseded by update 3c)
From ext `gow2-switch` 74cfa1f (limiter merge, 12 deko3d keys, VU1 families on the A57, ntx's upscaled-sprite
sampling bfd503c, P1-any-style pad + `[pad-sw]` log), same runner snapshot:
`port/switch/out/update_sw3/atmosphere/contents/0100D0D0600C0000/exefs/` (`main` 48 816 577 bytes, md5
33dc04215b74d589d580136176c930b1, `main.npdm`); it replaces update 2 (deleted). Install: copy `atmosphere/` to the SD root over the installed NSP (no
data changes). Check on the console: no `[gs-dk] no deko3d build` lines at the title, `[vu1nat-run] native families
mask 3f`, 6df5c750 under `nat` (not `rec`), `[gsw-split] job_ms` well below 4700; then gameplay fps.

**Privacy (console scripts)**: the console's address and the FTP login (GoW1 `port/switch/bot_ip.txt`, `ftp_cred.txt`)
never go into the terminal or a run file. `port/hw/console_hw.sh` and `tools/switch/g2run.sh` run every console tool
(switch_ftp / switch_mtp / switch_bot / ftp_tree) through `port/hw/redact_run.py` (stdout / stderr redacted, exit code
kept) and filter all of their own output through it (`switch_ftp.py`'s error text `FTP <host>:<port> failed` used to
land in `final_ls.txt` and the run logs). Old run files were scrubbed 2026-11-14 (gow2-iopn33).

**Console lock** (`port/switch/console.lock`, one console session at a time; sys-ftpd takes one connection): taken and
released only through `port/hw/console_lock.sh` (gow2-gpu12, 2026-11-16): `lock_take <file> "<agent> <date> (<what>)"`
creates the file atomically (bash noclobber = an exclusive create; the token inside = owner, time, what, pid) and fails
with `console locked: <holder>` when it exists; `lock_release <file>` removes it only while it still holds this session's
token. Used by `port/ee1/console_hw.sh`, `port/ee1/prof.sh` and `port/hw/console_hw.sh`. The old check-then-write
(`[ -f lock ] || echo ... > lock`) let two sessions that started in the same second both run (2026-11-16 16:36, gow2-gpu12
and gow2-iopn39). Waiters (`waitrun.sh` scripts) only poll for the file to be gone and retry when the session they start
prints `console locked`; they never write the lock themselves.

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

## First console run (2026-11-09, agent gow2-console): boots to the title menu; in-game input blocked
Installed: `God of War II.nsp` copied to `sdmc:/nsp/` over FTP (sys-ftpd, **~1.7 MB/s: 80 min** for 8.2 GB), then
installed from the SD card with sphaira (L file browser, `nsp`, the file, "Install Selected files?" Sì; ~15 min, to
the SD). HOME shows the GoW II tile with its icon. The NSP was deleted from `sdmc:/nsp/` afterwards; no exefs
override for 0100D0D0600C0000 exists (the NSP's own program runs). Free space after the install: system memory 17.9 GB,
microSD 41.8 GB minus ~8.2 GB.

Two runs, handheld, max clocks (env.txt `GOW_EMC_MHZ=max`, `GOW_GPU_MHZ=max`; CPU 1785 by default): log lines
`mode handheld; clocks ... cpu 1785000000, emc 1600000000, gpu 460800000`. Logs and shots (not in git):
`port/switch/logs/console1/` (`run1_log.txt`, `run2_log.txt`, `title.jpg`, `controllers.jpg`).

| goal | result |
|---|---|
| 1. boot | **works**: user picker, account list, `saves: sdmc:/switch/gow2/users/<uid>/play.mcd (no card yet ...)`, disc from `romfs:/disc-usa`, all IOP modules native, 989snd, deko3d `render-target renderer ready (deko3d (Tegra X1))`, no crash in 3 min |
| 2. title screen | **works**: title menu (New Game / Load / Options / Treasures) at ~45 s, picture correct (`title.jpg`); ~50 fps there (`[gs-hw-present] full` ~250 per 5 s) |
| 3-6. New Game, movie, scenes, gameplay + fps | **not tested**: the game ignores the test bot's input (below) |
| 7. save folder | `sdmc:/switch/gow2/users/<uid>/` created (`user.txt`); `play.mcd` only after the first save, which needs input |
| language | logged: `system it ... (missing: plain USA disc, English)`, as designed |

Findings from the title-screen log:
- **11 deko3d draw-variant keys missing** (uber program used): `002c61 004c61 022c21 022c61 024c21 024c61 201c03
  202c21 203c61 204c21 205c61`. Added (gow2-sw2, with 200c03 from a PC gameplay run), table regenerated.
- **VU1 is the limit already on the title screen**: GSWorker (core 2) busy ~95 % (`[gsw-split] job_ms=4741` of 5000);
  the native VU1 covers 3d0d1206 / 7ab32108, but **6df5c750 runs as the compiled program** (~32 000 runs x 59 us =
  ~1.9 s per 5 s). Cause and fix (gow2-sw2): the Switch's family mask left 6df5c750 out and AArch64's software long
  double doubled its cost; see docs/vu1.md "Families on the Switch" (expected GSWorker ~78 % on the title screen).
- `[gow-perf] guest_flip_hz` reads 0 for GoW II (the counter is GoW1's), so fps comes from `[gs-hw-present]`.

**Input**: in-game, the remote-test bot (usb-botbase's virtual controller) is ignored while HOME from it works. The
Controller screen (`controllers.jpg`) shows the bot itself as P1, drawn as a white right Joy-Con (the user owns no such
Joy-Con; white body / black buttons are botbase's colours), and the attached yellow Joy-Cons as handheld. The runtime
reads only P1 + handheld (`padInitializeDefault`; reading every pad was declined by the user). Prepared, untested:
- Bot as a Pro Controller: GoW1 `tools/switch_bot.py pad pro` (usb-botbase `configure controllerType 3` + re-attach;
  other candidates `fullkey6`, `fullkey15`, `system`), see GoW1 docs/switch.md "Remote testing". botbase's default is
  already 3, so the Joy-Con look may be the firmware's reading of the virtual device; the Controller screen after
  `pad <type>` tells which type gives a Pro Controller.
- Runtime (update 3, ext gow2-switch 74cfa1f): P1 accepts any style (NpadStandard = Pro, pair, single Joy-Con, plus
  the System / SystemExt styles hid:dbg devices can take) + handheld, still no other pads; `[pad-sw] p1_style=
  p1_active= handheld= buttons=` is logged on every change, so the next console log shows whether P1's presses arrive.

Remote closing without HOME (when the bot's HOME is ignored): botbase `pokeMain <svcSleepThread stub> 0xE10000D4`
(`svc 0x7`, svcExitProcess) ends the foreground program at its next sleep; the system shows "Il software è stato chiuso
a causa di un errore", OK with A. Stub offsets (`61 01 00 D4 C0 03 5F D6`, found in the decompressed NSO .text):
GoW II (this build) 0x54C5A44, GoW1 update_dips40s 0x3368E44; check with `peekMain <off> 4` = `610100D4` first. It does
not touch files, but anything unsaved is lost (and a card write in progress would be cut). A suspended program does
not run its threads: resume it first. Touch works where buttons do not (`cmd touchHold x y 150`, e.g. sphaira).

## Update 3 console run (2026-11-09, agent gow2-console2): playable end to end; installed: update 3c
Six runs, handheld, max clocks (env.txt `GOW_EMC_MHZ=max`, `GOW_GPU_MHZ=max`, CPU 1785 by default), logs and
screenshots in `port/switch/logs/console2/` (not in git; `runN_log.txt`, `s*/t*/u*/v*/w*/x*.jpg`). fps = `[gs-hw-present]
full` / 5 s; VU1 = `[vu1nat-run]` per 5 s window; GSWorker = `[gsw-split] job_ms` / 5000.

**Controller**: `tools/switch_bot.py pad pro` (GoW1 repo) turns the bot's virtual pad into a Pro Controller as P1 (the
Controller screen shows it; before: a white right Joy-Con). The other types were not needed. The game reads it:
`[pad-sw] p1_style=0x20000001 p1_active=1 handheld=1 buttons=...` on every press, menus and combat respond. The type is
a sysmodule global: `pad pro` again after every console reboot.

| phase | result | fps | GSWorker | VU1 per 5 s (ms) |
|---|---|---|---|---|
| boot -> title | title menu ~10 s after the account picker, picture correct | 54-58 (was ~50) | 95 % | 3700: 6df5c750 1610 (34.6k x 44 us, native; was compiled 32k x 59 us = 1.9 s), 7ab32108 910, misc 1170 |
| New Game -> Spartan | works (`s10.jpg`) | | | |
| in-engine scenes before the movie | correct | 39-49 | 93-96 % | 3300-3950 |
| intro movie (Semo01) | **pictures correct, plays at ~0.55x** (below) | 16-18 | 1 % | 0 |
| scenes after the movie (Colossus) | correct | 52 -> 32-35 | 97 % | 3600-3850 |
| combat tutorial, bot attacking (Skip Cutscenes pnach) | Kratos visible, HUD, no green layer; **blue blocky shape over the sky** (below) | 28-35 (mostly 30-33) | 97 % | 3300-3900: misc 1300-1950, 39f38df4 500-1100, 6df5c750 0-900, 93febeec 450-700, 7ab32108 130-300 |
| save (GOW_DEBUG_SAVE) | **update 3 crashed** at the first save (below); update 3c: format card, "Save Complete" | 57-58 in the menu | 5 % | |
| load (title > Load) | save listed (Spartan, "Not A Save Point"), "Load Complete", back in the combat tutorial | | | |

VU1: the estimate of ~78 % GSWorker on the title screen was not reached: it stays at 95 % (VU1 3.7 s per 5 s), but the
title runs ~8 fps faster. In gameplay GSWorker is 97 % busy: VU1 is still the limit (~30 fps in fights).

Failures:
- **First save ended the program** (update 3): `[SIO2] memory card creada ...` then `[terminate] unhandled exception`.
  Cause: `MemoryCard::backupOnce` (kx1) starts the `.bak` writer with `std::thread(...).detach()`; libnx has no
  `__syscall_thread_detach`, so `pthread_detach` fails, `detach()` throws, and the joinable temporary calls
  `std::terminate` during unwinding. Fix (ext `gow2-switch` bc9d40f): on `__SWITCH__` the thread object is leaked
  instead of detached. Checked: format + save + load work. The PC branch is unaffected (detach works there); GoW1's
  Switch tree has no such thread.
- **Intro movie at ~0.55x** (fix in update 4, not yet on the console): 16-17 pictures per wall second instead of 30, sound produced at ~27k of 48k frames/s
  (`GOW_MPEG_DIAG=1` `[MPEG:sync]`: `audio_produced` falls behind `audio_played`), the EE thread 96 % busy. The decoder
  is not the cost (`get_ms` ~3.6 ms per picture). PC sampling of the EE thread (`GOW_PC_SAMPLE=500`,
  `GOW_PC_SAMPLE_THREADS=GameThread`, `GOW_MOVIE_NOW=1`, run 3, mapped with GoW1 `tools/switch_pcprof.py`): 33 %
  `dispatchGuestBranch`, 11 % the demux callback 0x192D20, 7 % 0x2A7990, 5 % `sceMpegDemuxPssRing`, 5 %
  `sceMpegGetPicture`, 4 % libmpeg2 `emit`, ~8 % mutexes / map lookups; idct etc. < 3 %. So the guest's
  nodata -> demux -> get-picture polling round trip is the cost, and guest time (which paces the pictures) only advances
  by the cycles this loop executes plus at most one field per movie-loop iteration (`gow2MovieEndTest` ->
  `catchUpToHost`). Next: a native 0x192D20 / larger demux steps per nodata call, or guest time held at the wall clock
  in that path (`catchUpToWall`), then check the A/V lines again.
- **Blue blocky shape over the sky** in the combat tutorial (candidate fix in update 4, not yet on the console; Switch only: the PC frame `port/gs_fix2/after_frame.png`
  has a clean sky). Not ntx's native-texel sampling (`GOW_GS_HW_NATIVETEXEL=0`, run 4: unchanged) and not the native VU1
  families (`GOW_VU1_NATIVE_RUN=0`, run 5: unchanged). Next: deko3d draw variant / texture format of that draw
  (`GOW_GS_HW_STATS=1`, GS dump on the console), or `GOW_VU1_NATIVE=0`.
- The bot's launches showed the system's account picker only once; later launches used the preselected account
  (Waffle565). The test card made there was deleted afterwards with its folder.

Update 3c = update 3 + the memory-card fix (bc9d40f) + `GOW_DEBUG_SAVE` (runner snapshot `/root/g2sw/inputs/runner/
gow2_overrides.cpp` refreshed from `port/overrides`, the only change since the 00:30 snapshot):
`port/switch/out/update_sw3c/.../exefs/main` 48 813 516 bytes, md5 341581b93ef17b82d81ec34723ecce35; installed on the
console. Incremental build: ~5 min (one unit + link). The remote-close stub offset in "First console run" is for the
first build only; find it again in a new NSO before using it.

## Update 4 (2026-11-09, agent gow2-sw4; built, not installed)
Update 3c + two fixes for the open items of "Update 3 console run". Code-only update
`port/switch/out/update_sw4/atmosphere/contents/0100D0D0600C0000/exefs/` (`main` 48 815 526 bytes, md5
5e609c4da9589ee3ab42baa29878b68f, + `main.npdm`), from ext `gow2-switch` 9d69d94 and the runner snapshot with
port/overrides/gow2_overrides.cpp refreshed (`/root/g2sw/inputs/runner/`). Copy `atmosphere` to the SD root over 3c.
- **Intro movie speed**: the movie loop keeps guest time at the wall clock (`catchUpToWall`, up to 4 fields per loop
  iteration) instead of at most one field. Cause and PC reproduction with a simulated slow host: [play.md](play.md)
  "Movie in real time" (old catch-up + 25 ms per iteration: 17-19 pictures/s and the sound behind, as on the
  console; new: guest time 60 VSyncs/s and sound in sync, 30 pictures/s with up to ~12 ms per iteration).
- **Blue blocks over the sky**: the Z-source shuffle (A <- Z[15:8]) samples the frame's depth with the depth detached
  from the destination framebuffer (candidate fix, [gs.md](gs.md) "Blue blocks over the sky on the Switch").

Console check (handheld, max clocks, as before; env.txt lines in brackets, remove them afterwards):
1. Intro movie (`GOW_MOVIE_NOW=1 GOW_MPEG_DIAG=1 GOW_MOVIE_DIAG=1`): `[MPEG:sync]` frame / wall_ms ~30 per s,
   `audio_produced` keeps pace with `audio_played`; `[gow2-movie] iter/s` ~30, `vsync/s` ~60. If iter/s stays below 30
   with vsync/s at 60, the loop's real work per picture is the limit (the `ms/s` columns say where).
2. Combat tutorial with Skip Cutscenes: the sky over the arena without the blue blocks (`s41.jpg` / `v01` views). If
   they are still there, the feedback loop was not the cause; next is a frame dump of the frame alpha around the
   A <- Z shuffle against the PC.
3. Regression: title, scenes, gameplay fps as in update 3c; save / load.

## Update 5: VU1 speed (2026-11-09, agent gow2-vu1sw): installed (console run below)
Ext `gow2-switch` 2d3fef9 + e372a07 on top of gow2-sw4's 9d69d94 (so update 5 also has update 4's GS / movie changes);
runner snapshot `/root/g2sw/inputs` as gow2-sw4 left it. Details: [vu1.md](vu1.md) "Switch VU1 speed".
- **What**: native blocks for the movie VU1 program's entry (no exact-engine steps left in the recordings); the vertex loops of 39f38df4, 93febeec, 6df5c750, the colDiv entries and 0f4641dd (`loop0f46`, now in the fast
  form) without gow2-vu1b's per-FMAC underflow test where a factor bound proves it cannot fire (FastOpsF), secondMatrix's
  exact fast path. Exact on all eight recordings, x86-64 and aarch64 harnesses.
- **Expected** (A57 estimate on the recordings, applied to update 3c's combat-tutorial mix): VU1 native time per 5 s
  ~3840 -> ~3190 ms, GSWorker ~97 % -> ~84 % at 33 fps, i.e. fights at ~36-38 fps if the VU1 thread stays the limit (not
  50: see status.md).
- **Console checks** (handheld, max clocks, combat tutorial as in "Update 3 console run"): `[vu1nat-run]` per family us per
  run (39f38df4 18.4 -> ~14, kind21 34 -> ~24, 93febeec 8.8 -> ~7.1, kind11 11.9 -> ~10), the new `interp steps N exact
  runs M` fields (expected 0 / 0 everywhere: gameplay, title and the intro movie, whose VU1 program now has native blocks from its entry 0x400), `[gsw-split] job_ms`,
  `[gs-hw-present] full` per 5 s, and the pictures (no geometry changes expected).
- Package: `port/switch/out/update_sw5/atmosphere/contents/0100D0D0600C0000/exefs/` (`main` 48 820 921 bytes, md5
  505de6bf3527f0363e89d27204b763c2, + `main.npdm`; ELF built from gow2-switch e372a07 + the refreshed native blocks), copy
  `atmosphere` to the SD root (replaces update 4's exefs: update 5 contains it).

## Update 5 console run (2026-11-09, agent gow2-console3): works; installed: update 5
Handheld, max clocks (env.txt `GOW_EMC_MHZ=max GOW_GPU_MHZ=max GOW_PERF_DIAG=1`, CPU 1785), bot as Pro Controller
(`pad pro`), account "Claude". Update 5's `main` (md5 505de6bf...) copied over 3c's exefs and read back (same md5).
Logs / shots in `port/switch/logs/console3/` (not in git; `runN_log.txt`, frame dump `rtdump3/`). Runs: 1 movie diag
(`GOW_MOVIE_NOW=1 GOW_MPEG_DIAG=1 GOW_MOVIE_DIAG=1`, no pnach, through to the combat tutorial), 2 Skip Cutscenes +
`GOW_GS_HW_ZSHUF_DETACH=0` + draw dump, 3 Skip Cutscenes + frame dump, 4 full intro without pnach + `GOW_DEBUG_SAVE=200`,
5 relaunch + Load. fps = `[gs-hw-present] full` / 5 s, GSWorker = `[gsw-split] job_ms` / 5000, EE / IOP = `[gow-perf]`
ee_ms / iop_ms per 5 s.

| phase | update 5 | update 3c (console2) |
|---|---|---|
| title | 55-59 fps, GSWorker 94 %, VU1 3650 ms, EE 60 % | 54-58, 95 % |
| intro movie | **29.7 pictures/s** (3750 pictures in 126.4 s), `[gow2-movie]` iter/s 29-30.5, vsync/s 59.4-60.5; sound in sync: `audio_played - audio_produced` constant at 22 491 frames (~0.47 s of queue) from the first picture to the last, PTS 120.2 s at wall 121.3 s; EE 92-94 %, IOP 6-9 % | 16-18 pictures/s (0.55x), sound behind |
| in-engine scenes | 38-56 fps, GSWorker 85-97 % | 39-49 / 32-35 |
| combat tutorial / fights | avg 33.7-37.4 per run (windows 25-56; heavy moments 25-28), GSWorker 96-98 %, EE 67-80 %, IOP 10-13 % | avg 33.4-34.7 (28-55) |
| save (GOW_DEBUG_SAVE) | format card + save, "Save Complete"; during the card write the IOP thread is 95 % busy and the picture runs at 2-7 fps for ~15 s (3c did the same) | same |
| load | title > Load lists the save, loads into the combat tutorial | same |
| full intro without pnach | New Game -> scenes -> movie -> scenes -> combat tutorial with no input (~5 min including the save menu stop), no crash | |

**VU1** (`[vu1nat-run]`, every window of all five runs): `interp steps 0 exact runs 0` everywhere (title, movie, scenes,
gameplay; 237 windows). Per-run cost on the A57 (3c -> update 5): 39f38df4 18.3 -> 15.3-16.6 us (estimate ~14),
kind21 33.5 -> 19.2-22 us (est. ~24), 93febeec 7.2-9.9 -> 6.0-7.7 us (est. ~7.1), kind11 11.6-14.3 -> 6.9-10.8 us
(est. ~10), 6df5c750 42.7 -> 39.5-42 us, part (particles) 70-80 us unchanged. But the VU1 thread stays the limit: per 5 s
in fights native families 3200-3750 ms + "other entries" 500-1000 ms (~68 us per run, non-family programs; 3c had the
same ~700 ms) + `recompiled` misc 60-90 ms (`declined 7d8 / f28 / 1ed0`), plus VIF 570-850 ms, so GSWorker is still
96-98 % busy and fights gain only ~1-3 fps (the lower per-run cost is spent on more frames). No `[gs-dk] no deko3d build`
line in any run.

**Blue blocks over the sky: still there** with update 5 (update 4's depth detach), and unchanged with
`GOW_GS_HW_ZSHUF_DETACH=0` (run 2): the detach is not the fix. Frame dump of run 3 (`GOW_GS_HW_DUMPAT=140
GOW_GS_HW_DUMPALL=1 GOW_GS_HW_DUMPMAX=400 GOW_GS_HW_RTDUMPFBP=8 GOW_GS_HW_RTDUMPRANGE=25-40`; the dumps land in
the SD root, `sdmc:/gs_hw_rt8_p*_b*.ppm/.pgm`, 1 MB per batch, deleted afterwards; FTP needs ~1-3 s between
transfers or sys-ftpd resets the connection) - details in [gs.md](gs.md) "Blue blocks over the sky on the Switch":
the frame's alpha is uniform (0x80) up to the batch before the T8H pass, and after the Z-source shuffle + T8H-through-
CLUT pass (`tbp=100 tpsm=27 cbp=2b00 fbmsk=ffffff`) it is 35-42 in 4 x 8 px units over the sky, with smooth
in-unit gradients in some units, where the PC gives ~0.

Console left: home menu, nothing running; update 5 exefs installed (best working build: everything 3c did, plus the
movie at full speed); icon package installed (v65536), NSP deleted; test env.txt, gow2.pnach, the frame dumps and the
test card (`play.mcd` + `play.mcd.bak` of account "Claude") deleted; sphaira's config.ini byte-identical to before;
GoW1 files untouched. Bot pad type resets at reboot.

## Update fps1 (2026-11-09, agent gow2-fps; console-tested, installed inside update sky5: see below)
Ext `gow2-switch` c74f51b (18a6087 memory card + c74f51b VU1, on top of gow2-sky's 9c49384), runner snapshot unchanged.
- **VU1** ([vu1.md](vu1.md) "Switch fights"): ad23e1a7 (the fights' "other entries") as a native family, FMAC tests on
  their DEST lanes only (maddcM), kCullClip deferred range checks. A57 estimate -14..-23 % on 39f38df4 / 6df5c750 /
  93febeec / colDiv, -46 % on ad23e1a7. Expected fights ~36-42 fps (update 5: 31-38), VU1 thread still the limit.
- **Memory card** ([play.md](play.md) "How the card file is written"): written behind the IOP by a writer thread;
  the save should no longer drop to 2-7 fps. `GOW_MC_SYNC=1` = old write-through (A/B).
- Package: `port/switch/out/update_fps1/atmosphere/contents/0100D0D0600C0000/exefs/` (`main` 48 833 518 bytes, md5
  e3895e1f898eb82f29d3dcf773c87688, + `main.npdm`); copy `atmosphere` to the SD root (contains update 5 and gow2-sky's
  GS commits up to 9c49384).
- Console checks (handheld, max clocks, combat tutorial as in "Update 5 console run"): `[vu1nat-run]` us per family
  (39f38df4 ~15.9 -> ~12, 6df5c750 ~40 -> ~32, kind34 = ad23e1a7 new, "other entries" ~12 k -> ~1 k runs), interp / exact
  0, `[gsw-split] job_ms`, fps; a save (GOW_DEBUG_SAVE): fps during the write, `[SIO2] card file written behind the IOP`,
  then load it (and a second session's save: `play.mcd.bak` = the card before it).

## Sky-block console runs (2026-11-09, agent gow2-sky): fixed later by update sky5 (below)
Handheld, max clocks, Skip Cutscenes pnach, account "Claude", bot `pad pro`; launch = HOME tile A, account picker
DRIGHT x4 + A, title A (cross is A), then A every ~9 s to the combat tutorial. Logs / dumps / shots in
`port/switch/logs/sky1`, `sky4` (not in git). Test packages (not installed now): `port/switch/out/update_sky1..4`
(ext `gow2-switch` 2b895f6 / 9c49384 / 09a0fbf / 8091863). Every variant still showed the blocks: Zcull invalidation,
write-after-read wait for uploads (never triggered), full texture barrier, `GOW_GS_HW_UBER=1`, `GOW_VU1_NATIVE=0
GOW_VU1_HLE=0`, texelFetch in the reinterpreting fetch (worse; reverted). Findings: [gs.md](gs.md) "Console dumps
between the two passes". The SD dumps of `GOW_GS_HW_RTDUMP*` land in the SD root and take ~1 min per 10 batches to
write; with `GOW_GS_HW_DUMPAT` set the frame counters shift (the z dump and the batch dumps then come from different
frames). Console left: home menu, update 5 exefs (md5 505de6bf..., read back), env.txt / pnach / dumps deleted, no
card for "Claude" (only `user.txt`), GoW1 untouched.

## Update fps1 + sky5 console run (2026-11-09, agent gow2-console4): both work; installed: update sky5
Handheld, max clocks (`GOW_EMC_MHZ=max GOW_GPU_MHZ=max GOW_PERF_DIAG=1`), account "Claude", bot `pad pro`. Logs and
shots in `port/switch/logs/fps1sky/` (not in git). fps = `[gs-hw-present] full` / 5 s; "fight windows" = GSWorker
(`[gsw-split] job_ms`) >= 95 %.
- **fps1** (main md5 e3895e1f..., read back): fights avg **34.3 fps** (28-49, 34 windows; update 5: 33.3-36.6), title
  56-59, GSWorker still 96-98 % in fights. `[vu1nat-run]`: interp / exact 0 everywhere; "other entries" ~800 runs /
  ~50 ms per 5 s (update 5: ~10 k / 660-740 ms), 6df5c750 ~33 us (update 5 ~40), 93febeec ~7, 39f38df4 ~15 (unchanged,
  estimate was ~12). But the VU1 thread's total is the same (`[gsw-split]` fight avg vu_ms 4125 vs 4175, vif_ms 713
  vs 674 per 5 s): the per-run savings did not turn into frames; VU1 + VIF on core 2 stay the limit.
- **Save**: format + save at t=241-269 s ran at 50-58 fps (update 5: 2-7 fps for ~15 s), `[SIO2] card file written
  behind the IOP: 4 batches, 193 pages, 561 ms`. Relaunch -> Load listed and loaded the save; a second save (slot 2)
  ran at 50-59 fps and left `play.mcd.bak` byte-equal (md5) to the card after the first session; the card's
  directory holds both `BASCUS-97481GOWII` saves.
- **Movie** (`GOW_MOVIE_NOW=1`, New Game + difficulty): 29.6-30.1 pictures/s, vsync/s 60, `audio_produced -
  audio_played` constant (26 333 frames) from picture 0 to 2100: in sync.
- **Sky5** = ext `gow2-switch` 3f25bc1 (fps1 + gow2-sky's switches, all off + the reinterpretTexel fix, [gs.md](gs.md)
  "Fix: no integer division in reinterpretTexel"); package `port/switch/out/update_sky5/` (main md5
  7c3820bdafbbb01d725d44c4e33e53d1). Combat tutorial with Skip Cutscenes: **no blue blocks** (same views as before),
  fights avg 34.7 fps, no `[gs-dk] no deko3d build` line.

Console left: home menu, nothing running; update sky5 exefs installed (read back); test env.txt, gow2.pnach and the
test card (`play.mcd` + `.bak` of "Claude") deleted (only `user.txt` left); GoW1 untouched.

## Fight-time investigation (2026-11-09, agent gow2-fine): no fix; installed: update sky5 (unchanged)
Handheld, max clocks, Skip Cutscenes pnach, account "Claude", bot `pad pro`, combat tutorial with the bot attacking (Y / X).
Logs, profiles and run notes are in `port/switch/logs/fine1/` (not in git). Findings: [vu1.md](vu1.md) "Where the
fight's VU1 thread goes".
| run | build | env | fights (avg fps per 5 s window) |
|---|---|---|---|
| 1 | sky5 | `GOW_PC_SAMPLE=1000 GOW_PC_SAMPLE_THREADS=GSWorker,GameThread` | 30.6 (the sampler costs ~10 %) |
| 2 | sky5 | sampler on GSWorker with `GOW_PC_SAMPLE_LR=5a063c0-5a065ec` (callers of memcpy / memmove) | not used for fps |
| 3 | update_fine1 (ext 508b738 + f1f029a) | `GOW_GSW_FINE=1` | 34.4 (27-46) |
| 4 | update_fine2 (+ 438998f) | `GOW_GSW_FINE=1` | 34.0 |

update_fine2 (`port/switch/out/update_fine2/`, main md5 0c016cd383537a0911ca5c177380dc2a) is sky5 plus the off-by-default
timing. It is not installed because sky5 is the console-verified build. The ELFs for the profiles are in WSL:
`/root/elf_g2sky5.elf` and `/root/elf_g2fine2.elf`. Profile with GoW1's
`tools/switch_pcprof.py <pcs> <elf> [first_ms last_ms]` (NM / ADDR2LINE = devkitA64) and `tools/switch/pcprof_inline.py`.

Console left: home menu, nothing running. Update sky5 exefs is reinstalled (md5 7c3820bd..., read back). The test
env.txt, gow2.pnach and pcs files are deleted. "Claude" has no card (only `user.txt`). GoW1 is untouched.

## Fight-lever console runs (2026-11-09, agent gow2-lev): no gain; installed: update sky5 (unchanged)
Handheld, max clocks, Skip Cutscenes pnach, account "Claude", bot `pad pro`, combat tutorial with the bot attacking.
Each run: `tools/switch/g2run.sh <out dir> <dir>/env.txt [A s] [fight s]` from the GoW1 repo root (GoW1's
`tools/switch_lib.sh`: env.txt over FTP, launch with the test user, A every 9 s for 75 s, then Y / X / A for 150 s,
close, pull `log.txt`); summary: `python -I tools/switch/fightsum.py <log>...` (fight windows = GSWorker >= 95 %).
Logs and env files in `port/switch/logs/lev1/` (not in git); results and analysis in [vu1.md](vu1.md) "Fight levers".
- r1-r3: update_fine2 (base, `GOW_VIF_PREFETCH=2048`, `GOW_VIF_PREFETCH=0`): prefetch 512 stays.
- r4-r6: update_pd1 (`port/switch/out/update_pd1/`, ext e9a77dd, main md5 3bace3b7a46cab22979972565d443331, ELF
  `/root/elf_g2pd1.elf`): the VIF1 pre-decoder in check mode (exact), on (VIF 2.0 -> 5.6 us per run, fights 31.5 fps),
  off (as fine2). Reverted in the branch (7372dc0); update_pd1 is not installed.

Console left: home menu, nothing running; update sky5 exefs reinstalled (md5 7c3820bd..., read back); test env.txt
and gow2.pnach deleted; "Claude" has no card (only `user.txt`); GoW1 untouched. Handed to agent gow2-btn afterwards.

## Button icons (2026-11-09, agent gow2-btn): Switch letters instead of PlayStation symbols; installed: update_icons1
On the Switch every prompt shows the button that performs the action (the runtime's `ps2_pad.cpp`: A = Cross,
B = Circle, X = Square, Y = Triangle, L / R / ZL / ZR = L1 / R1 / L2 / R2, LS / RS = L3 / R3). The PC build keeps the
PlayStation symbols. `GOW_PAD_ICONS=ps` in env.txt turns the icons off. `GOW_PAD_POSITIONAL=1` swaps A/B and X/Y
in the pad mapping, and then the icons are wrong: no overlay exists for that layout.

**Where the symbols live** (same design as GoW1, GoW1 docs/settings.md "Button icons"): they are Flash sprites in
FLP_HUDA (R_PERMA.WAD) and FLP_ShellA (R_SHELLA.WAD). The font has no button glyphs, and the message tags
`[XButton]` draw those sprites. Each sprite is drawn as follows:
- XButton / CircleButton / SquareButton / TriangleButton: a dark disc body plus an untextured flat-colour symbol mesh.
- XBtn / CircleBtn / SquareBtn / TriangleBtn (the QTE prompts): glow quads plus a three-colour symbol mesh.
- L1 / R1 / L2 / R2 / L3 / R3: a body plus a dynamic label. A frame script sets the label text:
  `push "/:StaticTextL1"; push "L1"; setVariable`.

Because the symbols have no texture, replacing them by texture hash at GS upload cannot work.

**Data patch** (`tools/pad_icons/gow2_pad_icons.py`; GoW II FLP / mesh / WAD readers in `tools/pad_icons/flp2.py`,
formats from mogaika/god_of_war_browser; the parser reaches the string table exactly in both FLPs):
- **Letter textures.** Four 64x64 8-bit letter textures (white letter, dark outline, drawn like GoW1's) and one shared
  palette are added as GFX_/PAL_/TXR_PAD_A/B/X/Y chunks in front of the MDL group. The settings match FLP_HUDA's own
  64x64 textures: encoding 2 (linear PSMT8H), LOD -128 / 72.0, flags 0x5d0000.
- **Texture references.** In GoW II an FLP material names its texture by **index into the go<flp> object's group**
  (entry 1 + index; gohuda, goshella). Four size-0 references are therefore appended at the end of that group.
- **Symbol meshes.** Each symbol mesh reference now points at the mesh's centred full-UV +-960 quad, with the letter
  texture as its material.
- **Transformations.** Each key frame that draws a symbol gets a transformation: its old one times the fit of the quad
  onto the button body. Equal transformations are stored once.
- **Shoulder labels.** The label scripts' value strings are redirected to new strings "L", "R", "ZL", "ZR", "LS",
  "RS". The old strings are shared with sprite names, so they stay as they are.
- **Size.** FLP_HUDA grows by 296 bytes (8 symbols, 30 key frames, 14 transformations) and FLP_ShellA by 30 bytes.
- **Matching symbols to letters.** A symbol colour gets its letter from the sprites named after the button. The QTE
  symbols have different colours from the menu ones.

**Delivery: disc overlay `en_en_nx`** (`tools/pad_icons/make_overlay.py disc <out>`; output kept in
`port/switch/out/lang_nx/`, not in git):
- **Contents.** `R_PERMA_nx.WAD`, `R_SHELLA_nx.WAD`, `GODOFWAR_nx.toc` and `en_en_nx.layout`.
- **New TOC words.** The patched WADs are larger than their disc slots, so they move past the end of the disc in
  PART2's range. The TOC word is pak * 10,000,000 + sector, so the new words are 10,000,000 + 2,082,693 and the
  sectors after it.
- **Runtime changes** (ext `gow2-switch` 5ce83d2). (1) `iop_ioman.cpp`: a file that the overlay replaces is also
  replaced for ioman opens, because GoW II's SMPD reads GODOFWAR.TOC with ioman open/read, not by sectors, so
  disc_source alone never served the patched TOC. The change is generic and does nothing without an overlay; the PC
  `gow2` branch does not have it yet. (2) `pickLanguage()`: when the console language has no overlay (GoW II is USA
  only) and env.txt sets no `GOW_TEXT`, it falls back to `lang/en_en_nx.layout`, then `lang/en_en.layout`. GoW1
  always finds its own language first, so nothing changes there.
- **On the console.** The four files are in `sdmc:/switch/gow2/lang/` (not in the RomFS, so a code-only update is
  enough). A build without the ioman change ignores them harmlessly, because the original TOC never points at the
  moved files.

**Checked on the PC.** The dist runner was run in the background from a private disc folder (hard links plus the
patched TOC, because the PC build lacks the ioman change); shots are in `port/switch/shots/pad_icons_pc/`. Results:
- title: "A = Select";
- Load: "A = Continue";
- Options: "Y = Back";
- combat tutorial: "Press X for Light Attack, Y for Heavy Attack, B to Grab";
- Power Up: L / R labels, "Press A", "A = Continue", "Y = Back", "A = Power Up".

**Console run** (handheld, update_icons1, account "Claude", screenshots and log in `port/switch/logs/icons1/`, not in
git):
- The log shows the whole chain: `language: system it, text en, voice en -> sdmc:/switch/gow2/lang/en_en_nx.layout`,
  `[ioman] overlay: cdrom0:\GODOFWAR.TOC -> ...GODOFWAR_nx.toc`, and both `_nx.WAD` overlay reads.
- Screens: `title.jpg` ("A = Select"), `difficulty.jpg` ("A = Select, Y = Back"), `load_nocard.jpg`
  ("A = Continue"), `tutorial.jpg` (X / Y / B) and `powerup.jpg` (L / R, A, Y).
- fps (`[gs-hw-present]`): title 55-58, scenes 30, combat tutorial 33-38, as update sky5.

**Package.** `port/switch/out/update_icons1/` (ext gow2-switch 5ce83d2 = gow2-lev's 7372dc0 + the two changes above;
`main` 48 848 833 bytes, md5 08099a9da0ab657cb3c89a50dd7f5e3e) is installed and read back.

**Not seen yet:**
- a QTE prompt (XBtn and the others; alignment computed like the menu buttons) on either platform;
- the save-point save menu, which uses the same FLP_ShellA buttons as Load.

**Not done:**
- the Options "Controller Display" picture (a texture of the PS2 pad);
- Start / Select, which have no sprite with a symbol in these FLPs;
- FMV pictures.

Console left: home menu, nothing running, test env.txt / gow2.pnach deleted, "Claude" has only `user.txt`, GoW1
untouched.

## Display anti-blur (2026-11-27, agent gow2-af; in the console default since update_sh24)
The game's output is the PS2 anti-flicker filter (PMODE 0x8023: each TV line = mean of two frame lines), right for an
interlaced CRT, a blur of text and thin detail on the Switch's progressive screen. Since gow2-af the present removes it
by default, as PCSX2's "PCRTC Anti-Blur" does ([native-render.md](native-render.md) section 26). The option is an
env.txt line (`sdmc:/switch/gow2/env.txt`, the same user-facing settings file as every other `GOW_*` switch; there
is no in-game or overlay menu for runtime settings): `GOW_DISPLAY_ANTIBLUR=0` brings the PS2's blended output back,
no line or `=1` = blend removed. It changes only the final output merge (render targets and all checks are the same);
the console log shows `[gs-hw] display anti-blur: ... -> one circuit at dbx 0 dby 0` when it is active. No shader
change: the deko3d table stays as it is.
Console (agent gpu-sh24, update_sh24, handheld): menu / HUD text visibly sharper than the blended output, fps the same
(the present draws one circuit), a 10-shot burst during camera moves over the window railings showed the same edge
stepping as the blended output and no extra shimmer (shots ~1 s apart: frame-rate shimmer is not visible in them).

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
- **deko3d variant keys**: GoW1's 67 + 12 GoW II keys (title screen + combat tutorial / first fights on the PC);
  later scenes may still log `[gs-dk] no deko3d build of draw variant key=...` (uber used, slower, correct): add them.
- **VU1 coverage**: native blocks exist only for the captured micro memories (title, intro movie, early scenes,
  combat tutorial); other scenes run the compiled programs (much slower on the A57). Update 5 prints `interp steps` / `exact runs` in `[vu1nat-run]`:
  any non-zero value in a later scene marks VU1 work outside the native code (capture it, regenerate the blocks).
- **Memory**: GoW II's runner is larger (6585 functions); the NRO/NSO size and heap headroom on the 4 GB console
  were not checked beyond a successful link.
- **kx1 divergence**: the Switch branch has GoW1's kx1 fixes, the PC branch `gow2` not yet: a PC/Switch behaviour
  difference in memory card, MPEG end-of-program or callback stacks may come from that.
- **Debug deko3d** (gpu-dk, 2026-11-22): `PS2X_DK_DEBUG=ON bash switch/build.sh` (port/mile/build_sw.sh passes the env
  through `WSLENV=PS2X_DK_DEBUG`) links `libdeko3dd`; messages go to `sdmc:/switch/gow2/dk_debug.txt` (fetch + remove:
  `port/mile/dkfetch.sh`). Never let the debug library's own error fallback run: it opens the system error applet, which
  crashed and left the console on an Atmosphère fatal screen (only a physical POWER press clears it; FTP and the bot
  still answer, so scripts "restore" fine while the screen stays fatal). gs_dk.cpp's callback aborts by itself since
  then. Check the screen (`switch_bot.py shot`) after any debug-build crash. Details: native-render.md section 28.
- **uam pitfall** (gpu-dk2, 2026-11-22): no early `return` in a shader's main. uam (nouveau codegen) compiles it as
  PRET + RET to the exit block, and in the large GPU mesh vertex stage that block was lost (PRET target 0, no EXIT): the
  GPU ran the stage forever ("GPU timeout"). `tools/switch/dk_shaders.py` rejects such output (`pret_check`). A game that
  crashed leaves "software closed because of an error" + OK on screen; dismiss it before the next launch (the launch
  script's tile guess breaks): `port/mile/dkrun.sh` takes a screenshot after each debug run.
- **Shared-tree merge**: GoW1's tree does not have the GoW II changes; whoever merges must re-run GoW1's console
  checks (see above).

## Body A/B console runs (2026-11-09, agent gow2-body): installed update_body3
Handheld, max clocks, as "Fight-lever console runs"; logs `port/switch/logs/body1/` (a1 icons1, b1 body1, c1 body2,
ab1 body3 with `GOW_BODY_AB=1`, 75 s + 300 s fight). Packages in `port/switch/out/`: update_body1 (ext f6e8b95), body2
(39dc17d, kCullClip change only), **body3** (ext gow2-switch 9fd06aa = gow2-icons 5ce83d2 + both body changes
+ the A/B switch; main md5 ef30c692a790f55411efe6ac93376f35, ELF `/root/elf_g2body3.elf`). Results in [vu1.md](vu1.md)
"Fight bodies". Console left: home menu, update_body3 exefs installed (read back), test env.txt / gow2.pnach deleted,
the test user has only `user.txt`, `lang/` overlay kept, GoW1 untouched.
## Fight bodies 2 console runs (2026-11-11, agents gow2-perf5 / perf6): installed update_perf7
Handheld, max clocks, as "Body A/B console runs" (`tools/switch/g2run.sh <out> <env> 75 300`, Skip Cutscenes pnach,
test user, bot `pad pro`); logs `port/switch/logs/perf5/` (not in git): ab1 = update_perf5 (574f16e, lambdas out of line,
A/B not fair), ab2 = update_perf6 (8318f0e, `GOW_BODY_AB=1`), fps7 = update_perf7 (no A/B). Results in [vu1.md](vu1.md)
"Fight bodies 2". **Installed: update_perf7** (`port/switch/out/update_perf7/`, ext gow2-switch 5a982d6, main md5
76129d827900bb37a0fe9829c8929920, read back; ELF `/root/elf_g2perf7.elf`): body3 + the lit / skin / wind chunk checks,
fights 32.4 fps avg (27.4-39.8). Console left: home menu, test env.txt / gow2.pnach deleted, test user only `user.txt`,
`lang/` overlay kept, GoW1 untouched.
## Two VU1 workers (agent gow2-vu1par, 2026-11-11): not built, no console run
Splitting a frame's VU1 runs between core 2 and the free core 3 was checked on a PC recording of 6000 consecutive fight
runs first ([vu1.md](vu1.md) "Two VU1 workers"): runs read VU memory that earlier runs wrote (90 % of runs; at
distances 1, 2, 3 and beyond), so no split keeps the runs independent without per-run cross-core state traffic.
The console was not used; the installed update is unchanged by this agent.

## EE time in fights (2026-11-11, agent gow2-ee): installed update_ee2
**What the EE thread (GameThread, core 1: EE + inline IOP) does in a fight.** Console PC profiles (`GOW_PC_SAMPLE=1000`,
`GOW_PC_SAMPLE_THREADS=GameThread`, combat tutorial; sky5 `fine1/run1_pcs_GameThread.txt` and ee1 `ee1/pcs1/`),
share of the thread in the fight windows:
| | sky5 (before) | update_ee1 |
|---|---|---|
| recompiled game code (flat: top function sub_00170DB8 2.6 %, the next < 1.2 %) | 34 % | 35 % |
| **spin in vid::WaitForDMAComplete 0x186E08** (waits for the GS FINISH flag, i.e. the GS worker) | **21 %** | 0 |
| spin in the vid VSync wait 0x186D38 | ~0 | 1.5 % (fixed in ee2) |
| waits (`svcWaitProcessWideKeyAtomic` in processDueDeadlines = guest_wait) | 15 % | 24-39 % |
| inline IOP (native IRX chunks, SoundEngine::step, import dispatch) | 11.5 % | 12.5 % |
| VIF1 chain copy (memmove 4.3, appendGuestBytes 1.7, sendDmaChain 1.0) | 7 % | 6.8 % |
| dispatchGuestBranch + scheduler | 5.3 % | 5.4 % |
| malloc / free / Rb_tree / mutexes | 3 % | 3 % |
So **`ee_ms` (the `[gow-perf]` EE time) was ~29 % spin**: the game busy-polls the FINISH flag 0x2D8104 (set to 2 by the
FINISH handler 0x18A278) every 20000 iterations of a countdown loop, one checkpoint per iteration. That is waiting for
the GSWorker, not compute.

**Changes** (`port/overrides/gow2_overrides.cpp`, ext gow2-switch d7086cb):
- `gow2VidWaitDmaComplete` (0x186E08) and `gow2VidWaitVSyncBody` (0x186D38, called by `gow2VsyncWait`): the generated
  code with GoW1's `gowCountdownSkip` at the countdown back edges (`gow2CountdownSkip`): the iterations the checkpoint
  fast path would pass anyway are taken at once (`EeScheduler::advanceQuietRepeated`), so the next full checkpoint or
  the loop exit comes at the same guest cycle with the same registers, timers and IOP state (exact by construction,
  as in GoW1); the EE then sleeps at the next scheduler deadline instead of spinning to it. Registered for the entry
  and every resume PC. `GOW_DMAWAIT_SKIP=0` (env.txt) restores the generated code (both waits). If the recompiler
  output changes, regenerate both copies.
- IOP import dispatch (ps2xIOP `iop_emulator.cpp`, `iop_imports.{h,cpp}`): the library of a decoded import call is
  looked up once (`IopImportCall::libraryId`) instead of a case-insensitive compare against up to 19 names per call, and
  `IopImportRegistry::resolve` is cached per call with a registry generation (bumped on every export-table change).
  Same dispatch order and targets; removed `iequals` / `tolower` / `findLibrary` (~0.6 % of the thread) from the profile.

**Console runs** (handheld, max clocks, `tools/switch/g2run.sh <out> <env> 75 300`, Skip Cutscenes pnach, test user,
bot `pad pro`; logs `port/switch/logs/ee1/`, not in git; `python -I tools/switch/eesum.py <log>` = EE / IOP / guest_wait
ms per frame in the fight windows, `fightsum.py` for the worker):
| run | build / env | fight fps | ee ms/frame | iop | ee+iop | guest_wait | worker ms/frame |
|---|---|---|---|---|---|---|---|
| perf5/fps7 | update_perf7 (before) | 32.4 | 23.4 | 3.65 | 27.0 | 3.9 | 30.0 |
| fps1 | update_ee1 (DMA wait skip + IOP) | 35.2 | 15.3 | 3.56 | 18.8 | 9.5 | 27.5 |
| pcs1 | update_ee1 + sampler | 35.7 | 15.9 | 3.68 | 19.6 | 8.5 | - |
| fps2 | update_ee2 (+ VSync wait skip) | 34.1 | 15.9 | 3.85 | 19.8 | 9.8 | 28.4 |
| off2 | update_ee2, `GOW_DMAWAIT_SKIP=0` | 32.7 | 23.1 | 3.53 | 26.7 | 4.3 | 29.7 |
- Same-build A/B (fps2 / off2): **ee_ms per frame 23.1 -> 15.9 (-31 %)**; the time moved to guest_wait (sleep).
- Fight fps follows the GSWorker (fps ~ 1000 / worker ms per frame in every run; runs per frame vary 1988-2229 with the
  scene), so these changes do not move fight fps by themselves: the worker is still the limit.
- **Real EE-thread compute** is now what ee_ms + iop_ms show: ~19-20 ms per frame at 33-35 fps (game code ~10 ms, IOP
  ~3.6, chain copy ~1.9, dispatch ~1.5, the rest runtime). At 50 fps that fits 20 ms only just (the IOP's share is
  per second, so per frame it falls to ~2.4 ms). Core 1 now idles ~9-10 ms per frame in fights.
- Installed: **update_ee2** (`port/switch/out/update_ee2/`, main md5 dedd201e22b672f4460626d1877005b3, read back; ELF
  `/root/elf_g2ee2.elf`; update_ee1 = b4996fa6..., `/root/elf_g2ee1.elf`). Console left: home menu, test env.txt and
  gow2.pnach deleted, test user only `user.txt`, `lang/` overlay kept, GoW1 untouched.

**Not done / next EE levers** (only worth it once the EE limits): the IOP to core 3 (`GOW_IOP_THREAD=1
GOW_CORE_IopRun=3`, ~3.5 ms per frame off core 1; GoW1 docs/iop-thread.md); the VIF1 chain copy (~600 MB per 5 s,
memory-bound memmove; the per-tag overhead is only ~0.1 ms per frame); dispatchGuestBranch (30 % of it is the
function-table load miss, ~27 % the crash-diagnostic ring / history stores); malloc / free callers (needs a
`GOW_PC_SAMPLE_LR` run). Game code is flat: no function is worth a native rewrite (top 100 functions = 22 % of the
thread, the largest 2.6 %).

## GPU time in fights (2026-11-11, agent gow2-gpu): installed update_ee2 (unchanged)
One run, handheld, max clocks, `tools/switch/g2run.sh <out> <env> 75 300` with env.txt `GOW_PERF_DIAG=1
GOW_DK_GPU_TIME=1` + Skip Cutscenes pnach (`port/switch/logs/gpu1/t1/`, not in git): fights 35.0 fps (29.6-40.8),
worker 27.6 ms per frame, **GPU busy 1832 ms per 5 s (~10.5 ms per frame: draws 7.9, shuffles 1.8)**. The GPU is not
the limit in fights; see [gpu-vu1.md](history/gpu-vu1.md) for what that allows.

## GPU-path cost model (2026-11-11, agent gow2-gpu2): installed update_ee2 (unchanged)
One A/B run, handheld, max clocks, `g2run.sh <out> <env> 75 300` with env.txt `GOW_PERF_DIAG=1 GOW_GSW_FINE=1
GOW_VSKIP=a` + Skip Cutscenes pnach, build update_vskip1 (ext gow2-switch 3a88cdc, test only, not kept installed); log
`port/switch/logs/gpu2/ab1/` (not in git). In the skip windows characters and most geometry vanish by design. Result:
~8.8 ms per frame less worker time (see [gpu-vu1.md](history/gpu-vu1.md) "Step 1"). Afterwards update_ee2 was reinstalled (read
back), the test env.txt and gow2.pnach were deleted, no saves were made, `lang/` was kept, and the console was left on the
home menu.

## IOP thread on core 3 in fights (2026-11-11, agent gow2-gpu4): not a win, stays off
Same build (installed update_ee2), handheld, max clocks, `g2run.sh <out> <env> 75 300`, Skip Cutscenes pnach, four runs
alternating A (default: IOP inline on the EE thread) / B (`GOW_IOP_THREAD=1 GOW_CORE_IopRun=3 GOW_IOP_THREAD_STATS=1`);
logs `port/switch/logs/iop1/` (not in git), `eesum.py` / `fightsum.py`:
| run | fight fps | ee ms/frame | iop on the EE | ee+iop | worker ms/frame | worker post us/run |
|---|---|---|---|---|---|---|
| A1 | 32.3 | 16.51 | 3.97 | 20.48 | 30.02 | 0.288 |
| B1 | 32.0 | 16.60 | 1.53 | 18.14 | 30.09 | 0.429 |
| A2 | 32.9 | 16.22 | 3.90 | 20.12 | 29.44 | 0.273 |
| B2 | 34.8 | 15.80 | 1.58 | 17.38 | 27.54 | 0.460 |
- The EE thread does ~2.4 ms per frame less IOP work, but fight fps does not move (the VU1 worker is the limit; B2's
  lower worker ms is its scene: 1980 runs per frame against ~2170).
- The IopRun thread falls behind on core 3 (it shares the core with GSStage and ChainCopy, both above it): in the fight
  windows the EE waits **1.0-1.4 s per 5 s** for the IOP's lead (`[IOP:thread] lead_waits`), i.e. 6-8 ms per frame of
  EE stall that today hides in guest_wait but would cost fps once the EE is the limit. The worker's per-run "post"
  (packets into the GS stage, on core 3) grows by ~0.15 us per run (~+0.3 ms per frame on the limiting thread).
- Sound kept playing (`GOW_SND_CLIPSTATS`: the same voice counts and peaks in A and B windows). Save not tested (the
  lever is not kept).
- Verdict: no gain now, a cost on the worker and on the EE's slack: **`GOW_IOP_THREAD` stays 0 on the Switch**. Worth a
  retry only with a free core (e.g. if the GS stage moves) or a cheaper lead handshake.

## GPU positions for 39f38df4 (2026-11-11, agent gow2-gpu4): test packages only, update_ee2 stays installed
[gpu-vu1.md](history/gpu-vu1.md) "Step 4". Built from ext branch gow2-gpu4 with separate WSL folders (`SRC=/root/src-gow2-gpu4
BUILD_DIR=/root/gow2-gpu4-build BRANCH=gow2-gpu4 tools/switch/build_switch.sh`; ELFs `/root/elf_g2gpu4a/b/c.elf`),
deko3d table regenerated in the branch. Packages `port/switch/out/update_gpu4a` (md5 85577519...), `update_gpu4b`
(dfa01fe7...), `update_gpu4c` (3d11c657...), local only, none installed. Console runs: `port/switch/logs/gpu4/bench.sh
<update> <run>:<env dir> ...` (from the GoW1 repo root; takes `port/switch/console.lock`, installs the test update and
the Skip Cutscenes pnach, runs `g2run.sh` per env, and on exit / interrupt reinstalls update_ee2, reads it back by md5,
deletes the test env.txt and gow2.pnach and removes the lock). `TRANSFER=ftp` when the FTP check right after an
earlier session's read-back answers late (it then falls back to MTP and the run aborts before installing anything).
Result: exact (0 of 12 M checked vertex invocations) but only ~0.6 ms per frame off the worker: not kept. After the
runs: update_ee2 reinstalled (read back: dedd201e...), test env.txt / gow2.pnach deleted, `lang/` kept, no saves made,
GoW1 untouched, console on the home menu.

## Native VU1 console run (2026-11-11, agent gow2-nat): update_nat1 built, not installed
update_nat1 (`port/switch/out/update_nat1/`, main md5 6037a24a..., ELF `/root/elf_g2nat1.elf`) = ext gow2-switch
cb358fe: 3ee45362 / 5d7679c3 as families (vu1.md "Native VU1 (gow2-nat)"); without gow2-iopn's merge 68ad9d4. One
fight run (handheld, max clocks, `GOW_PERF_DIAG=1 GOW_GSW_FINE=1`, Skip Cutscenes; `port/switch/logs/nat1/bench.sh
update_nat1 r1:envnat`, log `port/switch/logs/nat1/r1/`, not in git):
- "other entries" (runs on the generated blocks that are not a34398dc) **0 in every window** (update_ee2 fights:
  700-1000 runs, 43-70 ms per 5 s); the new kinds on the console: kind34 (3ee45362) 33 445 runs x 14.9 us, kind35
  (5d7679c3) 15 675 runs x 33.9 us (the blocks: ~55 us per run).
- Still on the blocks ("recompiled"): a34398dc, 880-1000 runs, 64-99 ms per 5 s in fight windows.
- Fights 35.4 fps avg (28.2-47.0), 1963 VU1 runs per frame, worker 27.24 ms per frame (VU1 23.05 + VIF 4.19), per run
  pre 0.32 / state 0.15 / body 10.52 / post 0.27 us: inside update_ee2's fight range (32.7-35.2 fps, 27.5-30 ms).
- No crash; the fight renders as before (screenshot `r1/fight_start.jpg`); the bot ran into "You are dead" at the end.
- Console left: update_ee2 (read back dedd201e...), test env.txt / gow2.pnach deleted, `lang/` kept, no saves made,
  GoW1 untouched, lock removed.

## Default update_def3 (2026-11-11, agent gow2-nat2): installed
update_def3 (`port/switch/out/update_def3/`, **main md5 9b70562d18a175adcafe6cb379518497**, npdm f5ea5ffb..., ELF
`/root/elf_g2def3.elf`) = ext gow2-switch **01c1071**: gow2-iopn's native pad / card / LIBSD (merge 68ad9d4) + gow2-nat's
3ee45362 / 5d7679c3 families (cb358fe) + the MSVC fix. Built with `tools/switch/build_switch.sh` (runner snapshot as
before, no SNAP). Console check (handheld, max clocks, test user, test card copy `GOW_MC0=sdmc:/switch/gow2/iopn_test.mcd`
= gow2-iopn's PC card with one save in slot 1; script `port/switch/logs/def3/console.sh`, logs `port/switch/logs/def3/c1/`,
not in git). The users' `switch/gow2/users/*/` folders held only `user.txt` (no `play.mcd` yet); copied to
`port/switch/saves_backup_g2/2026-11-11_def3/` first anyway.
- **Title / intro movie** (run M: `GOW_MOVIE_NOW=1`, no pnach): title menu, New Game, the movie plays 3750 pictures in
  125.6 s (29.9 / s; update 5: 3750 in 126.4 s), `[gow2-movie]` iter/s 29.6-30.2, sound level 3400-6900 and
  `[audio-stats]` missing = 0 in every movie window. Two windows with ~0.45 s missing: boot (as always) and the
  movie -> game cut (the movie's ~0.47 s audio queue drains; screen black).
- **Gameplay + save** (run 1, Skip Cutscenes): New Game -> debug save menu -> slot 2 -> **Save Complete** (states
  17 -> 19 -> 20 -> 11); the card read back: 152 bytes changed. One ~0.45 s audio gap at the New Game load
  (states 3 -> 4 -> 9 -> 11), as in update_iopn1's runs.
- **Fight** (run 1, 150 s of bot attacks): **33.9 fps avg (30.0-38.6)**, iop_ms 660-830 per 5 s, no crash; VU1
  `recompiled` 650-780 runs / 51-60 ms per 5 s (a34398dc, declined at 0x07d8 / 0x0f28: fixed in update_nat2, below).
- **Load** (run 2): fresh boot, title, Load -> slot 2 -> gameplay (states 3 -> 5 -> 6 -> 9 -> 11).
- **Installed** as the default (`port/switch/logs/def3/install.sh update_def3`; main and npdm read back, md5 equal).
  Test env.txt / gow2.pnach / test card deleted, `lang/` kept, GoW1 untouched, lock removed.

## Default update_nat2 (2026-11-11, agent gow2-nat2): installed (replaces update_def3 the same day)
update_nat2 (`port/switch/out/update_nat2/`, **main md5 4be51d587319280c1157ca49402176de**, npdm f5ea5ffb..., ELF
`/root/elf_g2nat2.elf`) = ext gow2-switch **b87dfda** = update_def3 + the particle program a34398dc on npart (9efb300)
+ the movie program d501c4d9 as nmovie (b87dfda) (vu1.md "Native VU1 2"). Same console check as update_def3
(`console.sh update_nat2 .../c2`, restore to update_def3 first):
- Movie: 3750 pictures in 125.5 s, sound, missing = 0 during the movie (gaps only at boot and at the movie -> game cut).
- Save into slot 2 of the card copy: Save Complete (17 -> 19 -> 20 -> 11), 154 bytes changed; load from a fresh boot
  into gameplay (3 -> 5 -> 6 -> 9 -> 11).
- Fight: **33.1 fps avg (27.4-38.4)** (update_def3 33.9, 30.0-38.6: the same range).
- **VU1 entirely on hand-written families**: `recompiled 0 runs + other entries 0 runs` and `not offered 0` in every
  5 s window of all three runs (update_def3: 650-780 recompiled particle runs per 5 s in fights; the movie entry was
  "not offered"), no `[vu1nat-unknown]` line. Particle runs ("part") ~62 us each on the console.
- Installed (`install.sh update_nat2`, main + npdm read back equal). Test files deleted, `lang/` kept, lock removed.

## Default update_def5 (2026-11-11, agent gow2-iopn3): installed (replaces update_nat2)
update_def5 (`port/switch/out/update_def5/`, **main md5 b5be6f6bf6d2600e38e0bd687b5b53f1**, npdm f5ea5ffb...) = ext
**gow2-def5 1c5ced0** = update_nat2's tree (gow2-switch fa50046's first parent b87dfda) + gow2-iop 8729116: 989snd /
SMPD per-frame paths in C++ and the IOP audio clock with the inline watchdog (iop-native.md "989snd / SMPD native
pieces", "Audio clock"). gow2-def5 leaves out gow2-switch's later packet-path commits (6a15051, c944900: another
agent's, not console-checked as a default); gow2-switch itself carries the same IOP merges (fa50046, 1ea2d19, 01359a7).
Build: `BRANCH=gow2-def5 SRC=/root/src-gow2-iop BUILD_DIR=/root/gow2-iop-build INPUTS=/root/g2sw/inputs-snd JOBS=2`.
Check (`port/iopnat/console_snd2.sh update_def5 port/iopnat/con_def5`, restore to update_nat2 first, then
`port/iopnat/install.sh update_def5`, main + npdm read back equal):
- Movie: 3750 pictures in 125.8 s with sound; **no audible gap at the movie -> game cut or the New Game load**
  (`missing_audible` 0 in every window; update_nat2: ~0.37 s and ~0.3 s). The boot window's underrun is before the
  first sound (inaudible).
- Save into slot 2 of the card copy: Save Complete (17 -> 19 -> 20 -> 11); load from a fresh boot into gameplay.
- Fight 32.5 fps avg (29.6-40.4; update_nat2 33.1), iop_ms 733 per 5 s (+~15 %: the watchdog mode runs every IOP
  batch, no idle deferral). `interpreted=0` everywhere.
- Test files deleted, `lang/` kept, lock removed.

## Default update_def6 (2026-11-12, agent gow2-iopn4): installed (replaces update_def5)
update_def6 (`port/switch/out/update_def6/`, **main md5 a17e4581b6d012bfa61c80e127857457**, npdm f5ea5ffb...) = ext
**gow2-def6 632a3cd** = gow2-def5 + gow2-iop 3c25439 / 758c781 (SMPD fn 0b's object methods, 989snd #38 on type-4
sounds and the stream channel step 0x1324c in C++: iop-native.md "SMPD fn 0b methods and the stream channel step").
Build: `port/iopnat/build_sw.sh gow2-def6 update_def6` (WSL; = build_switch.sh with `SRC=/root/src-gow2-iop
BUILD_DIR=/root/gow2-iop-build INPUTS=/root/g2sw/inputs-snd2 JOBS=2`, then make_update.sh). inputs-snd2 = inputs-snd
with the regenerated `iopn_989nomid_irx_26100.cpp` (new override stub at 0x1324c).
Check (`port/iopnat/console_snd3.sh update_def6 port/iopnat/con_def6`, `DEFAULT_UPDATE=update_def5`, then
`port/iopnat/install2.sh update_def6`, main + npdm read back equal):
- Movie: 3758 pictures served, ended, `missing_audible` 0 in every window.
- Save into slot 2 of the card copy: Save Complete; load from a fresh boot into gameplay (fight on screen).
- Fight 34.6 fps avg (28.2-40.6, 26 windows of `[gs-hw-present] full` / 5; update_def5's run counted the same way:
  31.4, 28.6-37.6), iop_ms 711 per 5 s (update_def5 734). `interpreted=0` and `missing_audible` 0 everywhere.
- Test files deleted, `lang/` kept, lock removed.

## Default update_pktt3 (2026-11-12, agent gow2-pktt): installed (replaces update_def6 and update_pkt3b)
update_pktt3 (`port/switch/out/update_pktt3/`, **main md5 e79e36c61e48bbaddc3e0e7b9d35e35c**, npdm f5ea5ffb...) = ext
**gow2-switch ad32f8f** (tree identical to branch gow2-pktt3 b83242c, which it was built from) = the packet path with
the typed decoders on and the SIMD UNPACK (vu1.md "Native packet path 4") + gow2-iop 758c781 (update_def6's IOP work).
It ends the split default of 2026-11-12 (update_pkt3b had the packet path without the IOP work, update_def6 the IOP
work without the packet path). Build: `port/vu1pktt/build_sw.sh update_pktt3` with `BRANCH=gow2-pktt3
INPUTS=/root/g2sw/inputs-snd2` (default SRC / BUILD_DIR, JOBS=2). Before the install the console had update_def6
(md5 read back under the lock).
Check (`port/vu1pktt/console_pktt.sh update_pktt3 port/vu1pktt/con_3 "1 M 2"`, handheld, max clocks, card copy; then
`port/vu1pktt/install.sh update_pktt3`, main + npdm read back equal):
- Fight 38.0 fps avg (32.6-42.4, 35 windows; fightsum.py), vu 10.8 us / run, vif 2.27 us, worker 25.3 ms / frame;
  0 declined VU1 runs in every session; `missing_audible` 0 everywhere.
- Movie: 3758 pictures served, ended, with sound. Save into slot 2 of the card copy: Save Complete; Load from a fresh
  boot into gameplay.
- Test files deleted, `lang/` kept, lock removed. Scripts that restore a default restore **update_pktt3**.

## Native texture store / default update_gstex4 (2026-11-12, agent gow2-gstex): installed (replaces update_pktt3)
update_gstex4 (`port/switch/out/update_gstex4/`, **main md5 b4bfef3504d94829f1f027be92341a39**, npdm f5ea5ffb...,
ELF `/root/elf_gstx.elf`) = ext **gow2-gstex 5ef0fb3** = gow2-switch ad32f8f (= update_pktt3) + the native texture store
(no GS memory image: [gs.md](gs.md) "Native texture store"). Merged into gow2-switch as d74f6b5 (on b720b48).
Build: `tools/switch/build_private.sh gstx gow2-gstex` (build_switch.sh in copies of /root/src-gow2 and
/root/gow2-switch-build bind-mounted in a private mount namespace, JOBS 2), then make_update.sh with
`ELF=/root/elf_gstx.elf`. Check (`port/switch/logs/gstex/console.sh update_gstex4 port/switch/logs/gstex/c3 "1 M 2"`,
handheld, max clocks, test card copy; the script reads the installed main first and restores exactly that:
update_pktt3, read back e79e36c6...):
- Movie: 3750 pictures in 125.5 s with sound (`missing_audible` 0 in all 37 windows); title menu as before.
- Save into slot 2 of the card copy: Save Complete (17 -> 19 -> 20 -> 11); load from a fresh boot into gameplay
  (3 -> 5 -> 6 -> 9 -> 11).
- Fight: **35.9 fps avg (29.8-40.2)**, update_pktt3's run counted the same way 37.4 (32.6-40.8; its handoff: 38.0).
  GS thread per 5 s: tex_ms 229 (pktt3 191), clut_ms 211 (213), gs_ms 2844 (2595): the store's upload bookkeeping and
  translation cost ~5 % of the GS thread; perf regression accepted (native first).
- Earlier builds on the way (same check, all passed functionally): update_gstex2 (pkt3b base) fight 34.5 fps with
  tex_ms 1001 / clut_ms 680 (per-cell fingerprints over unpacked pixels, per-entry CLUT reads), update_gstex3 33.0 fps
  (CLUT fixed, tex_ms 996); fixed in gstex4 by packed records and per-record fingerprints.
- Installed (`port/switch/logs/gstex/install.sh update_gstex4`, main + npdm read back equal). Test env.txt / pnach /
  test card deleted, `lang/` kept, GoW1 untouched, lock removed.

## Default update_iopn5 (2026-11-12, agent gow2-iopn5): installed (replaces update_gstex4)
update_iopn5 (`port/switch/out/update_iopn5/`, **main md5 6ada03ed0d53822e38ac809979b5a82a**, npdm f5ea5ffb...) = ext
branch gow2-def10 753ac8d = gow2-switch 49ac341 (update_gstex4's native texture store + gow2-clip's typed decoders up
to kinds 8-17) + gow2-iop e9f21fb (989snd's whole tick 0x108c4 and cmd 0x5a native: [iop-native.md](iop-native.md)
"989snd's tick 0x108c4 as one native call"). Build: `port/iopnat/build_sw5.sh gow2-def10 update_iopn5` (SRC
/root/src-gow2-iop, BUILD_DIR /root/gow2-iop-build, INPUTS /root/g2sw/inputs-iopn5 = inputs with the regenerated iopn
files; `/root/g2sw/inputs/iopn` now holds the same files). gow2-iop e9f21fb is merged into gow2-switch 02ca8f2.
Check (`port/iopnat/console_snd4.sh update_iopn5 port/iopnat/con_iopn5 "M 1 2"`, handheld, max clocks, card copy;
then `port/iopnat/install5.sh update_iopn5`, main + npdm read back equal): movie 3758 pictures with sound, Save
Complete, fight 38.1 fps avg (31.0-42.2, 34 windows), Load into gameplay, `interpreted=0` and `missing_audible=0` in
every window. Test files deleted, `lang/` kept, lock removed. Scripts that restore a default restore **update_iopn5**.

## Default update_iopn7 (2026-11-12, agent gow2-iopn7): installed (replaces update_iopn6c)
update_iopn7 (`port/switch/out/update_iopn7/`, **main md5 60762070dc65cb73289efc3720872ece**, npdm f5ea5ffb...) =
**gow2-switch 88a7b01** (765992f + gow2-iop 25108ac: grain 4, SMPD fn 0c / 1c / 1d / 1f, cmds 0x0b / 0x64 / 0x4e:
[iop-native.md](iop-native.md)). Build: `port/iopn7/build_sw7.sh` (INPUTS=/root/g2sw/inputs-iopn6, whose iopn/ got
the regenerated 989nomid file with the stubs 0544 / 05bc / 05e0, as `/root/g2sw/inputs/iopn`). Check
(`port/iopn7/console_snd7.sh`, handheld, max clocks, card copy): movie with sound, Save Complete, fight 39.4 fps in an
A/B with update_iopn6c (36.8 in the same session), Load into gameplay, `interpreted=0` / `missing_audible=0`; installed
with `port/iopn7/cleanup7.sh update_iopn7` (main + npdm read back equal, test files deleted, `lang/` kept). Scripts
that restore a default restore **update_iopn7**.

## Default update_iopn6c (2026-11-12, agent gow2-iopn6): installed (replaces update_iopn5)
update_iopn6c (`port/switch/out/update_iopn6c/`, **main md5 7194066c3fcef2523680b99096e5c981**, npdm f5ea5ffb...) =
**gow2-switch 765992f** (gow2-clip's 7ebed7f + gow2-iop 6095c38: 989snd's tick with all its fallbacks native, the
batch 0x4d as one native call, cmds 0x09 / 0x0a, SMPD fn 0a / 13: [iop-native.md](iop-native.md)); update_iopn5's
source 753ac8d is an ancestor. Build: `port/iopnat/build_sw6.sh` with BRANCH=gow2-switch
INPUTS=/root/g2sw/inputs-iopn6 (content-identical to `/root/g2sw/inputs`, whose iopn/ now holds the regenerated IOP
files with the 989nomid stubs 04ec / 0518 / 177c; old ones in `inputs/iopn.pre-gow2-iopn6`). Check
(`port/iopnat/console_snd6.sh update_iopn6c port/iopnat/con_iopn6c`, handheld, max clocks, card copy; then
`port/iopnat/install6.sh update_iopn6c`, main + npdm read back equal): movie 3758 pictures with sound, Save Complete,
fight 39.0 fps avg (33.0-58.0, 34 windows; update_iopn5 39.0 by the same measure), Load into gameplay,
`interpreted=0` and `missing_audible=0` in every window. Test files deleted, `lang/` kept, lock removed. Scripts that
restore a default restore **update_iopn6c**.

## Paired fight fps: alternate the order (ABBA)
`port/hw/console_hw.sh` runs the phases in the order given. `Pb` (the default) after a test phase reinstalls the
default first (main md5 checked against the CURRENT_DEFAULT line, gow2-iopn24), so `Pb 1b` and `1b Pb` give both
orders without touching the default. A phase given twice gets its own run dir (`runPb`, `runPb_2`, `run1b_2`, ...),
so `Pb 1b 1b Pb` keeps all four logs (gow2-iopn28). Compare over at least two pairs in each order (ABBA), with
`tools/switch/fightsum.py`.
**The fight is not the same scene twice.** The pad-script fight's content varies from run to run: VU1 runs per frame
1790-2080 and VU us per run 10.6-11.8 (both depend on what is on screen), fight fps 34-40 with the same build. A
2 fps difference over four pairs is within that. For a build-dependent cost on the GSWorker core use the
content-matched segment: profsum.py's `## gameplay t=35-60s` (the same menu-to-gameplay path every run, runs/f
1450-1480), VU us per run = `vu` ms/f * 1000 / `runs/f` (`tools/switch/gpvu.sh <run dirs>`); its run-to-run spread is
about +-0.5 %.
gpvu.sh (gow2-nat25) prints, per run dir, the gameplay segment's VU and VIF us per run and the GSWorker job ms per frame, the
fight's fps / VU us (fightsum.py), and the fight segment's (profsum t=105-330 s) VU / VIF us per run and worker ms/f; `stream
wait` = the worker waiting inside a job for the EE / chain copier to publish more of a streamed chain (`stream_wait_ms` in
`[gsw-split]`, builds from gow2-nat25 on; part of `vif`).
Example (gow2-iopn23 / iopn24, 2026-11-13, update_iopn23 = native IOP pieces vs update_nat23b): 4 fight pairs 35.0 /
36.6 / 38.5 / 36.0 vs 38.9 / 38.8 / 40.5 / 36.6 (VU us per run +4.5 %) looked like contention, but two more pairs with
all three new IOP natives switched off (env.txt EXTRA_ENV, so the IOP code is the default's) gave 36.4 / 34.2 vs 35.4
/ 40.4 (runs per frame 2026 / 2082 vs 2019 / 1791): the same gap and spread without the native code. In the
content-matched gameplay segment VU us per run was 10.30-10.34 (iopn23) vs 10.24-10.40 (nat23b) and GameThread's
ee + iop ms/f equal: no measurable cost of the IOP code on the worker core (the native IOP code runs inline on
GameThread, core 1; it starts no host thread).
