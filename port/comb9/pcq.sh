#!/usr/bin/env bash
# gow2-comb9: THE merged PC check queue of the console candidate update_comb9 (ext gow2-comb9 = gow2-comb8 fb1ab6b +
# gow2-rz 9e6abd0 + GOW_GPU_MESH_NATRZ on by default on deko3d, 6dde917). It is port/comb8/pcq.sh (steps 1-7, same
# commands, same pass criteria: read them there) run on comb9's own PC exe; comb9 contains comb8, so this queue REPLACES
# comb8's (run one of the two, not both; if comb8's has already passed, only the steps marked "meaningful" below add
# anything).
# PC GAME RUNS ARE PAUSED BY THE USER (2026-12-22, desktop GPU lent out): run this only after the coordinator's go.
# Rules as comb8's: one PC game instance (port/hw/pc_lock.sh), minimized, GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1;
# port/fullcheck/state.json backed up to port/comb9/state_before.json and restored after steps 5 / 6.
#
# What NATRZ means on the PC: nothing. The native round-toward-zero stages exist only for deko3d (tools/switch/dksh_rz.py
# patches uam's Maxwell code; GL rounds every operation to nearest), so on GL the runtime keeps NATRZ OFF by default
# (6dde917: `#if defined(PS2X_DK)`), and no PC step checks the native stages: their exactness evidence is gow2-rz2's
# console check (GOW_GPU_MESH_RZCHK=1, 0 float mismatches over ~790 M vertices, A/A control; docs/optimize-plan.md s. 6).
# What gow2-rz DID change on the PC: the GL mesh vertex stage texts gained #ifdef MESH_NATIVE_RZ / MESH_RZCHK blocks
# (uRnOne, the RZ helpers, the check records) whose #else side is the old code, so with NATRZ off the preprocessed GL
# stages are the old ones; plus backend C++ that stays off on GL (RZCHK, NATRZ stage selection, the uRnOne set-up).
# So on the PC comb9 should behave exactly as comb8; the picture steps below confirm that.
# Per step, on the comb9 exe:
#  1. tees / VCHK=3 + SETCHK / VCHK=4 / menu tee: MEANINGFUL (gow2-rz's GL stage text / backend code must draw the same:
#     tees 0 / 121, menu 0 / 12, VCHK / SETCHK bad 0).
#  2. level tees PEGA50 / BOG80: MEANINGFUL (same reason, two more levels).
#  3. 989snd shadow, 4. SMPD shadow: IOP code identical to comb8's (gow2-rz touches only ps2xRuntime/src/lib/gs):
#     meaningful only once, here or in comb8's queue; nothing comb9-specific.
#  5. / 6. fullcheck --redo (selected items + the full suite): MEANINGFUL for the pictures (gow2-rz's GL side) and as the
#     judge of the combination (IRXCODE / VU1DECL / PASS or the known DIFFs); FCBIN port/fullcheck/bin_comb9.
#  7. NO_IRX forced decline on RHOD50: no comb9 NO_IRX exe is built (IOP identical): runs port/comb8/bin_noirx, i.e. the
#     same run as comb8's step 7: meaningful only once.
# Exe: port/comb9/bin/ps2EntryRunner.exe (`bash port/comb9/pcbuild.sh`: PS2X_IOP_IRX=ON, PS2X_ORACLES=ON, MSVC -m:1,
# out/build seeded from ext/PS2Recomp-comb8 by port/comb9/seed.sh), built from ext gow2-comb9 6dde917, md5 see
# port/comb9/bin.md5. Run 5 and 6 in the same invocation. A failing step: run the same step on port/comb8/bin (comb8's
# queue) to place it (comb8 passes -> gow2-rz's GL text; fails too -> comb8's sources).
# Outputs port/comb9/pcq_<step>.out; ONLY="1 2 ..." picks steps (default all, in order); runs port/comb4/runs/c9*,
# port/gen/runs/c4c9*.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
F=port/fullcheck; O=port/comb9
S=${ONLY:-1 2 3 4 5 6 7}
[ -f $O/bin/ps2EntryRunner.exe ] || { echo "no $O/bin/ps2EntryRunner.exe: bash port/comb9/pcbuild.sh first"; exit 1; }
rm -rf $F/bin_comb9; mkdir -p $F/bin_comb9; cp $O/bin/ps2EntryRunner.exe $F/bin_comb9/
export FCBIN="$PWD/$F/bin_comb9"
ITEMS5='^(level:PEGA10|level:PEGA50|level:RHOD50|boss:Colossus_of_Rhodes|boss:Zeus_Blade_of_Olympus|level:ATLAS235|level:PEGA35|tee:SPIR40)$'
has() { [[ " $S " == *" $1 "* ]]; }
[ -f $O/state_before.json ] || cp $F/state.json $O/state_before.json
has 1 && GAP_MAX=${GAP_MAX:-240} TAG=c9 PCBIN=../comb9/bin bash port/comb4/gapseq.sh "3 6 2 5 m" > $O/pcq_1.out 2>&1
if has 2; then for L in PEGA50 BOG80; do
  TEE_SECS=200 nice -n 19 python -u port/comb4/lrun.py c9_tee_$L $L tee; sleep 120
done > $O/pcq_2.out 2>&1; fi
has 3 && python -u port/comb4/shchk.py c9snd '^(level:PEGA10|level:PEGA50|level:RHOD50|level:RHOD10|level:ISLE10|boss:Colossus_of_Rhodes)$' \
  GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 > $O/pcq_3.out 2>&1
has 4 && python -u port/comb4/shchk.py c9smpd '^(level:PEGA50|level:RHOD50|level:RHOD10|level:ISLE10|boss:Colossus_of_Rhodes)$' \
  GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1 > $O/pcq_4.out 2>&1
has 5 && nice -n 19 python -u $F/fullcheck.py run --redo --only "$ITEMS5" > $O/pcq_5.out 2>&1
has 6 && nice -n 19 python -u $F/fullcheck.py run --redo --only "^(?!${ITEMS5#^})" > $O/pcq_6.out 2>&1
if has 5 || has 6; then
  python -u $F/fullcheck.py report > /dev/null
  cp $F/state.json $O/full_state.json; cp $F/report.md $O/full_report.md
  cp $O/state_before.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
fi
if has 7; then
  if [ -f port/comb8/bin_noirx/ps2EntryRunner.exe ]; then
    rm -rf $F/bin_comb9n; mkdir -p $F/bin_comb9n; cp port/comb8/bin_noirx/ps2EntryRunner.exe $F/bin_comb9n/
    FCBIN="$PWD/$F/bin_comb9n" nice -n 19 python -u port/comb4/lrun.py c9_noirx_RHOD50 RHOD50 run GOW_NATIVE_SMPD_7958=0 > $O/pcq_7.out 2>&1
    grep -a "IRX FAILSOFT\|game state 9 -> 11" port/comb4/runs/c9_noirx_RHOD50/run.log >> $O/pcq_7.out
  else echo "step 7: no port/comb8/bin_noirx (IRX=OFF BDIR=out/build_noirx OUTBIN=bin_noirx bash port/comb8/pcbuild.sh)" > $O/pcq_7.out; fi
fi
echo PCQ_DONE
