#!/usr/bin/env bash
# gow2-comb4: update_comb6's code on the PC (port/fullcheck/bin_fix3 = ext gow2-comb4 (6d5635c + grains 23/28/29/40/42/43): comb5 + native 989snd
# grain 37) - the quick items whose sound differs: PEGA10 (the grain 37 warp), PEGA50, RHOD50, Colossus (grain 40), Zeus_Blade; state.json
# backed up, results to port/comb4/quick6_state.json, state.json restored. (bin_fix3 differs from bin_fix only in the IOP.)
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
F=port/fullcheck
cp $F/state.json port/comb4/state_before3.json
FCBIN="/d/Claude Archive/GoW-Archive/gow2/port/fullcheck/bin_fix3" nice -n 19 python -u $F/fullcheck.py run --redo --only '^(level:PEGA10|level:PEGA50|level:RHOD50|boss:Colossus_of_Rhodes|boss:Zeus_Blade_of_Olympus)$'
cp $F/state.json port/comb4/quick6_state.json
cp port/comb4/state_before3.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
echo SEQ3_DONE
