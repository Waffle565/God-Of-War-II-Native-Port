#!/bin/bash
# gow2-gpu14: full check of $UPD: f1 max clocks "M M 1 2 3 1b Pb Pb 1b", then f2 default clocks "1b Pb Pb 1b"
G2="/c/Users/lovas/Claude/God Of War II"
trap 'echo "fullcheck stopped"' EXIT INT TERM
MAXMIN=240 bash "$G2/port/gpu14/waitrun.sh" ${F1:-f1} "M M 1 2 3 1b Pb Pb 1b" "GOW_PERF_DIAG=1"
MAXMIN=240 bash "$G2/port/gpu14/waitrun.sh" ${F2:-f2} "1b Pb Pb 1b" "GOW_PERF_DIAG=1 GOW_EMC_MHZ=0 GOW_GPU_MHZ=0"
