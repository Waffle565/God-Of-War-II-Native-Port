#!/bin/bash
# compare the Switch build inputs with the repo / ext branch
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root/g2sw
for d in inputs-iopn6 inputs-hw; do
  cmp -s $d/runner/gow2_overrides.cpp "$G2/port/overrides/gow2_overrides.cpp" && echo "$d overrides = repo" || echo "$d overrides DIFFER"
  n=0; for f in $d/iopn/*.cpp; do b=$(basename "$f"); git -C "$G2/ext/PS2Recomp-iop" show gow2-switch:ps2xIOP/src/native/$b 2>/dev/null | cmp -s - "$f" || { echo "$d iopn differs: $b"; n=$((n+1)); }; done; echo "$d iopn differing: $n"
done
diff -rq inputs-iopn6/runner inputs-hw/runner | head -5
diff -rq inputs-iopn6/vu1pregen inputs-hw/vu1pregen | head -3
