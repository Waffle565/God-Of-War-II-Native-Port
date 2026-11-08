# Status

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

## Next steps (handoff)
1. **Runner build on PC** (`ext/PS2Recomp`, branch `gow2`): the runner globs `ps2xRuntime/src/runner/*.cpp`;
   generated code is copied in by `tools/sync_runner.sh` (copied from GoW1; it **deletes** runner .cpp files not in
   `port/output` / `port/overrides` — read it before running). GoW1's `gow_overrides.cpp` is in the runner: replace
   it with an empty GoW II overrides file (`port/overrides/gow2_overrides.cpp`) and fix the link errors where the
   runtime calls into it (e.g. `gowFrameClock`, see `ee_scheduler.h` comments). Configure options: copy from GoW1's
   build-and-run.md (PS2X_* flags; VU1 pregenerated / microcode dirs off at first). Check free RAM >= 6 GB first.
2. **IOP**: `ps2xIOP/src/native/iopn_*` are generated from GoW1's IRX (gitignored, absent here). Regenerate with
   `tools/iop/iopn_gen.py` from `disc/*.IRX` (989NOMID, SMPD and LIBSD differ from GoW1; the pad / card chain is
   identical and native C++ in GoW1). Read GoW1 docs/native-port.md and docs/iop-thread.md first.
3. Boot to the first `[guest-branch:missing-target]` / IOP stall; fix generically, GoW II hooks only in the new
   overrides file. Port GoW1 hooks only when the GoW II run shows it needs them (addresses via `port/sdk_map.csv`
   for SDK code; game code must be found again).
4. TOC/SMPD: confirm the TOC format (docs/disc.md) against the SMPD reads.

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
