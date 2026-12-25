#!/usr/bin/env bash
# gow2-comb4: PC checks of the native SMPD 0x7958 (bin_fix = ext gow2-comb4 608fd31): Load from the BOG80 / RHOD50 start
# cards with PS2X_IOP_NATIVE_STATS=1 (989snd batches to IRX must be 0, "smpd7958" reached), then the 989snd shadow
# (GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1: the IRX code runs, every 0x4c sub-command predicted natively + compared).
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH"
F="/d/Claude Archive/GoW-Archive/gow2/port/fullcheck/bin_fix" # moved to D: 2026-12-25 (docs/storage.md)
for L in BOG80 RHOD50; do FCBIN="$F" python -u port/comb4/lrun.py fix_$L $L run PS2X_IOP_NATIVE_STATS=1; sleep 30; done
for L in BOG80 RHOD50; do FCBIN="$F" python -u port/comb4/lrun.py fixsh_$L $L run GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 PS2X_IOP_NATIVE_STATS=1; sleep 30; done
for r in fix_BOG80 fix_RHOD50 fixsh_BOG80 fixsh_RHOD50; do echo "== $r"; L=port/comb4/runs/$r/run.log
  grep -a "gow2-save\] t=" $L | tail -1; grep -a "snd989-batch\] batches" $L | tail -1 | cut -c1-120; grep -a "stops:" $L | tail -1
  grep -ao "smpd7958[^;]*" $L | sort | uniq -c | head -3; grep -aiE "mismatch|shadow\].*(bad|differ)" $L | tail -3 | cut -c1-220
  grep -aE "989snd-shadow|snd989-shadow" $L | tail -2 | cut -c1-260; done
echo FIXCHK_DONE
