#!/bin/bash
# compare a WSL inputs dir with the PC sources (iopn from ext/PS2Recomp-iop, runner from port/output + overrides)
G2="/mnt/c/Users/lovas/Claude/God Of War II"
IN=${1:-/root/g2sw/inputs-iopn6}
for f in "$IN"/iopn/*.cpp; do b=$(basename "$f"); cmp -s "$f" "$G2/ext/PS2Recomp-iop/ps2xIOP/src/native/$b" && echo "same $b" || echo "DIFF $b"; done
n=0; d=0; for f in "$G2"/port/output/*.cpp; do b=$(basename "$f"); n=$((n+1)); cmp -s "$f" "$IN/runner/$b" || { d=$((d+1)); [ $d -le 5 ] && echo "runner DIFF $b"; }; done; echo "runner: $d of $n differ"
cmp -s "$G2/port/output/ps2_recompiled_functions.h" "$IN/include/ps2_recompiled_functions.h" && echo "include same" || echo "include DIFF"
ls "$IN/vu1pregen"
