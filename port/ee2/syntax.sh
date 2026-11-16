#!/bin/bash
# gow2-ee2: host g++ -fsyntax-only of some register-locals files against the gow2-ee2 runtime headers (quick check)
E="/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-ee2/ps2xRuntime"
I=/root/g2sw/inputs-iop/include
for f in "$@"; do
  g++ -std=c++20 -fsyntax-only -msse4.1 -I"$E/include" -I"$E/src/lib/Kernel" -I"$E/../ps2xIOP/include" -I"$E/../ps2xIOP/include/ps2x/.." -I$I -I/root/ee2-out-${RLDIR:-rl2} /root/ee2-out-${RLDIR:-rl2}/$f 2>&1 | grep -E "error" | head -5
  echo "checked $f"
done
