# Frozen source audit (what the Switch build really compiles)

Audit by agent frozen-audit, 2026-12-26, PC / WSL only (no console, no build). Trigger: docs/fullcheck.md "Warp on
the Switch": the GOW_WARP hook was never in a Switch build, because the Switch recipe takes the runner from a frozen
snapshot. This file lists every source that ends up in the installed default (update_irxfix, exefs main md5
61d8e6a8b52b548b1a7a4ed4e1b94b2c), where it comes from, how it differs from what the PC full check (fc10) ran, and
whether a difference is a missing fix.

## How the Switch build gathers its sources
`port/irxfix/build_bg.sh` -> `tools/switch/build_private.sh` -> `tools/switch/build_switch.sh` with
`INPUTS=/root/g2sw/inputs-ee2`, `BRANCH=gow2-irxfix`:
1. `git archive gow2-irxfix` (ext/PS2Recomp) into a stage: the whole runtime, IOP hand-written natives, switch/,
   deko3d. Current at build time (6947872).
2. `cp -a $INPUTS/runner/.` over the stage's `ps2xRuntime/src/runner/`: **frozen** (6653 files, written
   2026-11-16 06:37): gow2_overrides.cpp, register_functions.cpp, gow_gs_replay.h, gow_pad2_packet.h, the 6585
   generated EE functions `sub_*.cpp`, `gow2_ee_native.inc`, `ee1xf_all.inc`, 60 `ee2plain_*.inc`.
3. `tools/iop/iopn_sync.sh copy`: the generated IRX code (iopn_*.cpp) is **regenerated from this repo** and the
   build stops on any difference (log line `iopn: 9 files = generated (key ...)`). Not frozen.
4. `$INPUTS/include/ps2_recompiled_{functions,stubs}.h` over both header places: **frozen** (2026-11-08).
5. `VU1_PREGEN=$INPUTS/vu1pregen`: the compiled VU1 code `vu1_generado/programa*.cpp` (2026-11-08 19:28) and
   `vu1n_generado/vu1n_part*.cpp` (2026-11-09 18:08): **frozen**.
6. PGO profile /root/pgo-data (two worker sources only): build data, not source.
`port/overrides/` is never read by the Switch build. The PC build (`port/comb10/pcbuild.sh`) uses the worktree's own
runner folder (git-ignored) and copies port/overrides/gow2_overrides.cpp into it.

The PC full check ran `port/fullcheck/bin_fc10` (md5 138e34cf, built 2026-12-24 01:26 from ext/PS2Recomp-comb10
3bffa1f). The irxfix fixes were checked on their own PC exe (ext/PS2Recomp-irxfix, docs/fullcheck.md IRXCODE row).

## Differences (frozen snapshot inputs-ee2 vs PC sources)
Method: md5 of every runner file, CR/LF-normalised `diff`, `git log` / `git cherry` on the ext branches, strings in
the fc10 exe. "Fair" = matters for the 2027-01-14 fair (hang / crash / visible error a visitor could meet).

| Part | Switch (update_irxfix) | PC fc10 / port/overrides | Difference, date, commit | Missing fix (hang / crash / visible)? | Full check relied on it? | Fair |
|---|---|---|---|---|---|---|
| ext runtime, GS / deko3d, IOP hand-written natives (incl. `iop_native_snd989_set.cpp`) | git archive gow2-irxfix 6947872 (current) | comb10 3bffa1f (ancestor of 6947872) | Switch is a superset. Branches with commits not in gow2-irxfix: gow2-full (its 4 fixes are in as cherry-picks 8465f64 / eb8f615 / 4c54dc7 / 99d7b3c), gow2-irxpwr2 (power meter, thermal stop, governor: test, off by default), gow2 (2026-11-09: ntx 3939fd6 and Z-shuffle detach 4cd3890 are in as bfd503c / 9d69d94; the rest are sky diagnostics and a texelFetch change with its revert) | none | - | no |
| generated IRX code iopn_*.cpp | regenerated from this repo at build, checked | same generator | none (not frozen) | none | - | no |
| runner/gow2_overrides.cpp | snapshot 2026-11-16 = port/overrides at 7e454d3 (2026-11-12) + `#include "gow2_ee_native.inc"` | port/overrides 6981d05 | missing **f2d6004** (2026-11-23) GOW_RAMDUMP (test RAM dump for PCSX2 compares) and **6981d05** (2026-11-28) GOW_WARP / GOW_MOVIE (test warp / movie hook); port/overrides has no other commit after 2026-11-12 | none: both test-only | **yes**: every level / boss item reached by GOW_WARP (without it UNREACHED); GOW_RAMDUMP only for PCSX2 compares | no for visitors (menu / saves path). It only means no warp test on the console (test package update_irxwarp1, docs/fullcheck.md) |
| generated EE code sub_*.cpp (6585) | register-locals + direct-call output of the gow2-ee2 recompiler (port/ee2/gen_rl3.sh, 2026-11-16) | plain output | same plain code: /root/g2sw/inputs-iop's plain files = PS2Recomp-comb10 / -irxfix runner files, **0 of 6585 differ** (CR/LF-normalised). Recompiler / port/recomp.toml changes after 2026-11-16: none (all on 11-16 = the RL transform itself) | none | **no**: fc10 ran the plain code, so the full check does not cover the RL transform. Covered by check mode (60 hottest functions, 0 mismatches, docs/ee-native.md) and every console run since update_ee2b | coverage gap only |
| EE natives (gow2_ee_native.inc: 0x27CB48, 0x27CC00, 0x18ADD0; ee1xf_all.inc; 60 ee2plain oracles) | on by default (GOW_EE_NATIVE=1) | **absent** in the fc10 exe (`[ee-native] GOW_EE_NATIVE` string count 0) and in the irxfix PC exe (port/overrides has no include) | port/ee1 sources unchanged 2026-11-16 .. 2026-12-24; the later changes (eenat lots, eenat-PERF, dry.h) are new work, in no default (PC default off) | none | **no**: Switch-only code | coverage gap only (on the console since update_ee1b / ee2b) |
| headers ps2_recompiled_{functions,stubs}.h | $INPUTS/include (md5 ed3394eb / 1f83439b) | comb10's runner: the same md5 | none | none | - | no |
| register_functions.cpp, gow_gs_replay.h, gow_pad2_packet.h | snapshot | comb10 | identical md5 | none | - | no |
| compiled VU1 code (vu1pregen) | programa*.cpp 2026-11-08, vu1n_part*.cpp 2026-11-09 18:08 | **not built on the PC** (CMakeCache: PS2X_VU1_MICROCODE_DIR empty = interpreter + native packet path) | generators tools/vu1/vu1n_gen.py / generar_vu1.cpp / port/vu1n_heads.txt unchanged since 471dd91 (2026-11-09 18:12, movie-entry head; parts written 4 min earlier, so made with it as far as times show; not regenerated here: the VU1 captures are not in the tree) | none known | **no**: Switch-only code | coverage gap only (movie / fight phases of every console check run it) |

Not sources but also Switch-only, so equally outside the PC full check: the deko3d renderer (PC uses GL), the
Switch-only defaults the fc10 run set by env (GOW_CD_NATIVE / VU1PKT_PARTKEYS / PARTEEXP), the PGO build.

**Result: no fix for a hang, crash or visible error is missing from the installed default because of the frozen
snapshot.** The only missing pieces are the two test hooks. What the PC full check cannot vouch for is the
Switch-only code: register-locals EE code, the EE natives, the compiled VU1 code and deko3d; for those the console
runs are the only evidence.

## Binary check of the installed default (update_irxfix)
- `/root/elf_update_irxfix.elf` (2026-12-24 18:11) -> `elf2nso` -> md5 **61d8e6a8b52b548b1a7a4ed4e1b94b2c**, the same as
  port/switch/out/update_irxfix/.../exefs/main and the CURRENT_DEFAULT line: the ELF is the installed program.
- Strings in the package's own NSO (`python -I tools/switch/nso_strings.py <exefs/main> ...`, LZ4-decompressed
  .rodata) and in the ELF's .rodata, both counts equal:

| String | From | Count |
|---|---|---|
| `unloadBank11 error 0x14` | b2878a4 (SMPD 0x4ac8 bank 0 / -1, error 0x14 path) | 1 |
| `smpdFn00 stream evict` / `smpdFn00 stream evict: none` | b2878a4 (0x5584 stream eviction, STREAMER KILL) | 1 / 1 |
| `smpdOpenByName out of buffers` | 6947872 (0x5584 no stream to end -> STREAMER ERROR OUT OF BUFFERS, -2) | 1 |
| `[ee-native] GOW_EE_NATIVE` | snapshot's gow2_ee_native.inc | 1 |
| `GOW_GS_HW_RTCLAMP`, `GOW_CD_NATIVE` | c28daa0 (RT CLAMP), comb10 Switch default | 1, 1 |
| `gow2-warp] request`, `GOW_RAMDUMP` | 6981d05, f2d6004 (test hooks) | 0, 0 |

So irxfix's own fixes are in the installed program; the warp / RAM-dump test hooks are not, as expected.

## Build guard (since 2026-12-26)
`tools/switch/build_switch.sh` runs `tools/switch/inputs_guard.sh check "$INPUTS"` right after the snapshot exists
check, before anything is copied; a mismatch stops the build (so every recipe on top of it, build_private.sh and
the port/*/build_sw.sh scripts, is covered).
1. **Manifest**: `tools/switch/manifests/<snapshot name>.md5` = md5 of every file under runner/, include/, vu1pregen/
   (inputs-ee2: 6673 files, written 2026-12-26 from the snapshot audited above). Changed, extra or missing files stop
   the build. Not covered: iopn*/ (regenerated and checked by iopn_sync.sh) and runner/gow2_overrides.cpp (check 2).
   A snapshot without a manifest is not built (today only inputs-ee2 has one; the older inputs / inputs-een1 / -hw /
   -iop / -iopn6 snapshots need `inputs_guard.sh write` after a check before they can be built again).
2. **gow2_overrides.cpp**: must equal `port/overrides/gow2_overrides.cpp` at the base commit in
   `tools/switch/manifests/<name>.overrides` (inputs-ee2: 7e454d3) + that file's `tail` lines (the EE-native include,
   3 lines), CR/LF-normalised, + the patches listed in `GOW2_OVR_PATCHES` applied in order. Allowed differences are
   exactly these: the include tail (always) and the patches the build script names (the warp test builds:
   `GOW2_OVR_PATCHES=port/irxwarp/warp_hook.patch`, set in port/irxwarp/build_sw.sh and port/irxp1/build_sw.sh).
   Anything else (e.g. port/overrides' later GOW_RAMDUMP commit f2d6004, which is not in the snapshot) stops the build.
Tested on an overlay of inputs-ee2: unpatched OK; warp-patched without the patch named FAIL, with it OK; one changed
sub_*.cpp FAIL; an extra and a missing file FAIL. Found on the way: plain `patch` left a `gow2_overrides.cpp.orig`
in the runner overlay of update_irxwarp1 (fuzz backup, harmless, not compiled); the warp recipes now use
`patch --no-backup-if-mismatch`. Not implemented: comparing the plain EE code the RL output was made from with the
ext runner (item 3 of the earlier plan).
