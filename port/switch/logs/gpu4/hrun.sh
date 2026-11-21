#!/bin/bash
# gow2-gpu4: the x86 self-test harness on the recordings (39f38df4 only)
D='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for r in "$@"; do
  echo "== $r"
  GOW_GPU_VU1=4 GOW_VU1N_REPLAY_FAMS=8 timeout 900 /root/vu1h/${H:-g2pos} "$D/$r.rec" 2>&1 | grep -E 'gpos-st|fam 3 \('
done
