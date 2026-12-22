#!/usr/bin/env bash
# gow2-c3: check-mode stages 2 / 5 again on bin2 (aeedcd2: setstage check keyed by the command's seq), then fullcheck
# --quick of bin2 (GOW_GS_SETUP_STAGE=1 GOW_GS_SETLAST_STAGE=1) in a private copy of the suite (port/c3/fc: fullcheck.py /
# inventory.py / cards copied, its own state.json / runs / shots; the shared port/fullcheck/state.json is not touched;
# runner dir port/fullcheck/bin_c3 so run_port.sh's process match finds it; PCSX2 reference runs go to port/pcsx2cmp/runs).
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/c3/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
PCBIN=bin2 TAG=b S2="${S2:-2 5}" S1=" " QUICK=0 bash port/c3/seq1.sh
rm -rf port/fullcheck/bin_c3; mkdir -p port/fullcheck/bin_c3; cp port/c3/bin2/ps2EntryRunner.exe port/fullcheck/bin_c3/
GOW_GS_SETUP_STAGE=1 GOW_GS_SETLAST_STAGE=1 FCBIN="$PWD/port/fullcheck/bin_c3" nice -n 19 python -u port/c3/fc/fullcheck.py run --quick --redo
python -u port/c3/fc/fullcheck.py report
echo SEQ2_DONE
