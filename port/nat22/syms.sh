#!/bin/bash
# gow2-nat22: out-of-line copies of the typed pieces in two pkbench builds (size, name). usage (WSL root): syms.sh [regex]
for b in pkbench_pkx22base pkbench_pkx22; do echo "== $b"
  nm -C --size-sort /root/vu1h/$b | grep -E "${1:-wind::pass|windTag|windA|tclip::strip|polyClip|unlit11Tag|outTag|runUnlit}" | awk '{s=strtonum("0x"$1); $1=""; $2=""; print s, $0}' | grep -v "guard|lambda|_FUN|operator" | cut -c1-140
done
