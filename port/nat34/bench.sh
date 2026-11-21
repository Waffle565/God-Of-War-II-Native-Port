#!/bin/bash
# gow2-nat34: pkbench typed totals with the memo bits alternated. usage (WSL root): bench.sh <rec> <bits...>
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$1.vifr"; shift
for m in "$@"; do echo "memo $m: $(GOW_VU1_MEMO33=$m /root/vu1h/pkbench_pkx34 "$R" 6000 3 2>/dev/null | grep total)"; done
