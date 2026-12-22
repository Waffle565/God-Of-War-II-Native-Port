#!/usr/bin/env bash
# gow2-vu1vis: QUEUED PC checks (PC game runs paused by the user 2026-12-22: run only after the coordinator's go).
# Needs port/vu1vis/bin/ps2EntryRunner.exe = ext gow2-vu1vis built by port/vu1vis/pcbuild.sh (PS2X_ORACLES=ON, the PC
# default: the oracle build must stay exact; the branch's PC-side changes are prints + #if PS2X_ORACLES no-ops).
# 1. comb4's checks one stage at a time (port/comb4/gapseq.sh + checks.sh, runs port/gen/runs/c4v*): fight tees RAWCPU=1
#    (3) / without (6), VCHK=3 + SETCHK (2), VCHK=4 (5), menu tee (m). Expected as comb4: tees 0 differing, bad 0.
# 2. level tees PEGA50 / BOG80 (200 s).
# 3. fullcheck --quick + the two declining items of the 2026-11-28 suite (ATLAS235, PEGA35): VU1DECL judge on the PC
#    (state.json backed up and restored; results port/vu1vis/quick_state.json / quick_report.md).
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
GAP_MAX=${GAP_MAX:-240} TAG=v PCBIN=../vu1vis/bin bash port/comb4/gapseq.sh "3 6 2 5 m"
rm -rf port/fullcheck/bin_vu1vis; mkdir -p port/fullcheck/bin_vu1vis; cp port/vu1vis/bin/ps2EntryRunner.exe port/fullcheck/bin_vu1vis/
for L in PEGA50 BOG80; do
  TEE_SECS=200 FCBIN="$PWD/port/fullcheck/bin_vu1vis" nice -n 19 python -u port/comb4/lrun.py v_tee_$L $L tee; sleep 120
done
F=port/fullcheck
cp $F/state.json port/vu1vis/state_before.json
FCBIN="$PWD/$F/bin_vu1vis" nice -n 19 python -u $F/fullcheck.py run --quick --redo
FCBIN="$PWD/$F/bin_vu1vis" nice -n 19 python -u $F/fullcheck.py run --only '(level:ATLAS235|level:PEGA35|level:RHOD50|boss:Zeus_Blade_of_Olympus)$' --redo
python -u $F/fullcheck.py report
cp $F/state.json port/vu1vis/quick_state.json; cp $F/report.md port/vu1vis/quick_report.md
cp port/vu1vis/state_before.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
echo PCCHECKS_DONE
