#!/usr/bin/env bash
# gow2-c3: fullcheck --quick of bin2 (both flags on) in the private copy port/c3/fc (fullcheck.py / inventory.py with ROOT /
# cmp2 paths one level deeper, cards + inventory.json copied; own state.json / runs / shots; the shared
# port/fullcheck/state.json is not touched), runner port/fullcheck/bin_c3 (run_port.sh's process match), PCSX2 references
# to port/pcsx2cmp/runs as the suite does.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/c3/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
GOW_GS_SETUP_STAGE=1 GOW_GS_SETLAST_STAGE=1 FCBIN="$PWD/port/fullcheck/bin_c3" nice -n 19 python -u port/c3/fc/fullcheck.py run --quick --redo
python -u port/c3/fc/fullcheck.py report
echo SEQ3_DONE
