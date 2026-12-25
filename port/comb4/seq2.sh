#!/usr/bin/env bash
# gow2-comb4: PC exactness of update_comb5's code (port/comb4/bin_fix = ext gow2-comb4 608fd31: comb4 + native SMPD
# 0x7958): fight tees RAWCPU (3) / without (6) via gapseq (PCBIN=bin_fix, TAG=f), then fullcheck --quick (now with
# RHOD50 / Zeus_Blade and the IRX-code check on every item) on port/fullcheck/bin_fix; state.json backed up, results
# copied to port/comb4/quick5_*, state.json restored.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
GAP_MAX=${GAP_MAX:-120} PCBIN=bin_fix TAG=f bash port/comb4/gapseq.sh "3 6"
F=port/fullcheck
cp $F/state.json port/comb4/state_before2.json
FCBIN="/d/Claude Archive/GoW-Archive/gow2/port/fullcheck/bin_fix" nice -n 19 python -u $F/fullcheck.py run --quick --redo
python -u $F/fullcheck.py report
cp $F/state.json port/comb4/quick5_state.json; cp $F/report.md port/comb4/quick5_report.md
cp port/comb4/state_before2.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
echo SEQ2_DONE
