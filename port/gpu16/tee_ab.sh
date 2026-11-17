#!/usr/bin/env bash
# gow2-gpu16: tee runs over the fight window (shots every 100 presents 6000-14000, no trace): t4 = ring 64 MB (PC default), t5 = ring 8 MB (the console's)
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
S=$(seq -s, 6000 100 14000)
E="GOW_GPU_MESH=1 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_TEE_SHOTS=$S"
for r in "$@"; do
  case $r in t4) X="";; t5) X="GOW_GPU_MESH_RING_MB=8";; *) X="$r"; esac
  bash port/gpu16/run.sh "$r" 430 $E $X > /dev/null 2>&1
  echo "== $r"; python port/gpu13/teediff.py port/gpu16/runs/$r port/gpu16/shots/$r 2>&1 | awk '$5 != "0.0000" {print $1, $5}' | head -40
  echo "stale: $(grep -c 'stale ring' port/gpu16/runs/$r/run.log)"; rm -f port/gpu16/runs/$r/*.ppm
done
