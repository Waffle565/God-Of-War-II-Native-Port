#!/usr/bin/env bash
# gow2-pcq3 (2026-12-23): PC steps that share port/fullcheck/state.json + runs/, run one after the other once comb8's
# full suite (port/comb8/pcq.sh ONLY="5 6", gow2-pcq2) has written PCQ_DONE to port/comb8/pcq_b.out:
#  a. BOG80 / BOG85 / BOG87 rerun on bin_comb8 (falsely killed in the suite by the old run_port.sh cross-kill, fixed 34164d1)
#  b. comb9 pcq.sh step 5 (fullcheck --redo of the 8 selected items on bin_comb9)
#  c. gow2-snd pcq.sh steps 1 2 (fullcheck --quick / movies with GOW_CD_NATIVE=2)
# Each step backs up / restores state.json. Outputs port/pcq3/*.out.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
F=port/fullcheck; O=port/pcq3
until grep -q PCQ_DONE port/comb8/pcq_b.out 2>/dev/null; do sleep 60; done
echo "comb8 suite done $(date +%T)"
cp $F/state.json $O/state_before_bog.json
rm -rf $F/bin_c8bog; mkdir -p $F/bin_c8bog; cp port/comb8/bin/ps2EntryRunner.exe $F/bin_c8bog/
FCBIN="$PWD/$F/bin_c8bog" nice -n 19 python -u $F/fullcheck.py run --redo --only '^level:BOG8[057]$' > $O/bog.out 2>&1
python -u $F/fullcheck.py report > /dev/null; cp $F/report.md $O/bog_report.md; cp $F/state.json $O/bog_state.json
cp $O/state_before_bog.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
echo "bog done $(date +%T)"
ONLY=5 bash port/comb9/pcq.sh > $O/comb9_5.log 2>&1; echo "comb9 step 5 done $(date +%T)"
ONLY="1 2" bash port/snd/pcq.sh > $O/snd.log 2>&1; echo "snd 1 2 done $(date +%T) exit $?"
echo CHAIN_DONE
