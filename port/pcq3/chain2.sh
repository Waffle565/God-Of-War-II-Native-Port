#!/usr/bin/env bash
# gow2-pcq3 (2026-12-23): after port/pcq3/chain.sh (CHAIN_DONE in port/pcq3/chain.out): rerun on bin_comb8 every item of
# comb8's full suite (port/comb8/full_state.json, written by comb8's pcq.sh at its end) whose status is UNREACHED or CRASH,
# except BOG80/85/87 (chain.sh step a). Reason: 11:50-13:30 the PC ran 2-3 game runs + MSVC builds; boots took 40-50 s
# instead of ~18 and the 108 s card routes timed out (UNREACHED states [0, 8, 1, 3]). state.json backed up / restored.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
F=port/fullcheck; O=port/pcq3
until grep -q CHAIN_DONE $O/chain.out 2>/dev/null; do sleep 60; done
RE=$(python - <<'PY'
import json, re
d = json.load(open('port/comb8/full_state.json')); it = d['items'] if 'items' in d else d
ids = sorted(k for k, v in it.items() if v.get('status') in ('UNREACHED', 'CRASH') and not re.match(r'level:BOG8[057]$', k))
print('^(' + '|'.join(re.escape(i) for i in ids) + ')$' if ids else '')
PY
)
echo "rerun: $RE"
[ -z "$RE" ] && { echo CHAIN2_DONE; exit 0; }
cp $F/state.json $O/state_before_rr.json
rm -rf $F/bin_c8bog; mkdir -p $F/bin_c8bog; cp port/comb8/bin/ps2EntryRunner.exe $F/bin_c8bog/
FCBIN="$PWD/$F/bin_c8bog" nice -n 19 python -u $F/fullcheck.py run --redo --only "$RE" > $O/rerun.out 2>&1
python -u $F/fullcheck.py report > /dev/null; cp $F/report.md $O/rerun_report.md; cp $F/state.json $O/rerun_state.json
cp $O/state_before_rr.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
echo CHAIN2_DONE
