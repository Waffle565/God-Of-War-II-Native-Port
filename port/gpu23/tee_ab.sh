#!/usr/bin/env bash
# gow2-gpu23 (copy of gpu18, from gpu16): tee runs over the fight window (shots every 50 presents 6000-12000, no trace). usage: tee_ab.sh <name> [ENV=V]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
S=$(seq -s, 6000 50 12000)
E="GOW_GPU_MESH=1 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_TEE_SHOTS=$S"
for r in "$@"; do
  X="${EXTRA:-}"
  bash port/gpu23/run.sh "$r" 430 $E $X > /dev/null 2>&1
  echo "== $r"; python port/gpu13/teediff.py port/gpu23/runs/$r port/gpu23/shots/$r 2>&1 | awk '$5 != "0.0000" {print $1, $5}' | head -40
  echo "stale: $(grep -c 'stale ring' port/gpu23/runs/$r/run.log)"; rm -f port/gpu23/runs/$r/*.ppm
done
