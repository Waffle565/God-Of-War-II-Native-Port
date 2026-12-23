#!/usr/bin/env bash
# gow2-iopnat4: does gow2-iopnat3's PC exe (port/iopnat3/bin, md5 7c6863e9) pass level:ATLAS250? shchk.py run (fullcheck's
# card / warp / judge, pc_lock per run, background window, no audio out, no host pad); state.json untouched.
# Output port/iopnat4/chk0.out; run dir port/comb4/runs/i4a_level_ATLAS250.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1 PS2X_IOP_NATIVE_STATS=1
F=port/fullcheck
rm -rf $F/bin_iopnat4a; mkdir -p $F/bin_iopnat4a; cp port/iopnat3/bin/ps2EntryRunner.exe $F/bin_iopnat4a/
export FCBIN="$PWD/$F/bin_iopnat4a"
python -u port/comb4/shchk.py i4a '^level:ATLAS250$' GOW_SMPD_LOADER_LOG=1 > port/iopnat4/chk0.out 2>&1
rm -rf $F/bin_iopnat4a
echo CHK0_DONE >> port/iopnat4/chk0.out
