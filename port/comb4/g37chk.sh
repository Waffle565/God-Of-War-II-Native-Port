#!/usr/bin/env bash
# gow2-comb4: grain 37 checks (port/comb4/g37chk.py) on port/fullcheck/bin_fix2, native then shadow; summary lines.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" FCBIN="$PWD/port/fullcheck/bin_fix2"
python -u port/comb4/g37chk.py g37_PEGA10; sleep 30
python -u port/comb4/g37chk.py g37sh_PEGA10 GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1
for r in g37_PEGA10 g37sh_PEGA10; do echo "== $r"; L=port/comb4/runs/$r/run.log
  grep -a "gow2-warp\] arrived" $L | tail -1; grep -a "snd989-batch\] batches" $L | tail -1 | cut -c1-120; grep -a "stops:" $L | tail -1
  grep -ao "irx_reached=[0-9]*" $L | sort | uniq -c | head; grep -aiE "mismatch" $L | tail -3 | cut -c1-220
  grep -aE "snd989-shadow|989snd-shadow" $L | tail -2 | cut -c1-300; grep -a "snd989-declines" $L | tail -1 | cut -c1-400; done
echo G37_DONE
