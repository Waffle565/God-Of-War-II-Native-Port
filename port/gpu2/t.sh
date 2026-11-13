#!/bin/bash
# gow2-gpu2: pktcheck GOW_GPU_VTX=1 summary + w/xyz lane split per DBG value. usage: t.sh "<recs>" "<dbg values>" [VAR=val ...]
recs=$1; dbgs=$2; shift 2
G='/mnt/c/Users/lovas/Claude/God Of War II/port'
for r in $recs; do for d in $dbgs; do
  echo "== $r DBG=$d"
  bash "$G/gpu2/dbg.sh" $r "xx" GOW_GPU_VTX=1 GOW_GPU_VTX_DBG=$d "$@" | grep -v '^0$'
  bash "$G/gpu1/pk4.sh" $r GOW_GPU_VTX=1 GOW_GPU_VTX_DBG=$d "$@" | tail -1
done; done
