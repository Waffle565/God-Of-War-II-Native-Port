#!/usr/bin/env bash
# gow2-comb4: PC exactness of the combined candidate (port/comb4/bin = ext gow2-comb4 6a786ea = gow2-mipmesh 049f764 +
# gow2-ram 318391f). One stage at a time under port/hw/pc_lock.sh with gaps (gapseq): fight tees RAWCPU (3) / without (6),
# VCHK=3 + SETCHK (2), VCHK=4 (5), menu tee (m); level tees PEGA50 / BOG80 (lrun.py, 200 s); then fullcheck --quick +
# RHOD50 / Zeus_Blade_of_Olympus (state.json backed up, results copied to port/comb4/, state.json restored).
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
GAP_MAX=${GAP_MAX:-240} TAG=a bash port/comb4/gapseq.sh "3 6 2 5 m"
rm -rf port/fullcheck/bin_comb4; mkdir -p port/fullcheck/bin_comb4; cp port/comb4/bin/ps2EntryRunner.exe port/fullcheck/bin_comb4/
for L in PEGA50 BOG80; do
  TEE_SECS=200 FCBIN="$PWD/port/fullcheck/bin_comb4" nice -n 19 python -u port/comb4/lrun.py c4_tee_$L $L tee; sleep 120
done
F=port/fullcheck
cp $F/state.json port/comb4/state_before.json
FCBIN="$PWD/$F/bin_comb4" nice -n 19 python -u $F/fullcheck.py run --quick --redo
FCBIN="$PWD/$F/bin_comb4" nice -n 19 python -u $F/fullcheck.py run --only '(level:RHOD50|boss:Zeus_Blade_of_Olympus)$' --redo
python -u $F/fullcheck.py report
cp $F/state.json port/comb4/quick_state.json; cp $F/report.md port/comb4/quick_report.md
cp port/comb4/state_before.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
echo SEQ1_DONE
