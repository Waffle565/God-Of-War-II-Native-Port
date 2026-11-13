#!/bin/bash
# gow2-nat28: base / candidate memo off / candidate memo on, interleaved (typed ms per recording)
B='/mnt/c/Users/lovas/Claude/God Of War II/port/nat28/bench.sh'; export PKB_TYPED_ONLY=1
for i in $(seq ${1:-2}); do
  echo "base $(bash "$B" pkbench_pkx28base 5 | grep -oE 'typed [0-9.]+' | tr '\n' ' ')"
  echo "off  $(GOW_VU1_GRPMEMO=0 bash "$B" pkbench_pkx28 5 | grep -oE 'typed [0-9.]+' | tr '\n' ' ')"
  echo "on   $(bash "$B" pkbench_pkx28 5 | grep -oE 'typed [0-9.]+' | tr '\n' ' ')"
done
