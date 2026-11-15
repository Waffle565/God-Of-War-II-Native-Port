#!/bin/bash
# gow2-gpu6: OUTPOISON replay (WSL root) on a recording; usage: op.sh <rec prefix (Windows repo-relative)> <kinds> <out name>
# kinds: comma list of nrun kinds or "all"; output port/gpu6/op_<out>.log
G2='/mnt/c/Users/lovas/Claude/God Of War II'
P="$G2/$1"
GOW_VU1N_REPLAY_PAR=1 GOW_VU1N_REPLAY_PAR_MASK="$P.mask" GOW_VU1N_REPLAY_PAR_OUTPOISON="$2" GOW_VU1N_REPLAY_PAR_OUTPOISON_HDR=${HDR:-own} \
  /root/vu1h/h_gpu6 "$P.rec" 1 > "$G2/port/gpu6/op_$3.log" 2>&1
grep -E "^\[vu1n-op\]" "$G2/port/gpu6/op_$3.log" | head -60
