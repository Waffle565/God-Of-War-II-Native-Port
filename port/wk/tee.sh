#!/usr/bin/env bash
# gpu-wk gow2-wk (copy of port/wk/tee.sh): tee run over the fight window (shots every 50 presents
# 6000-12000). usage: tee.sh <name> <GOW_GPU_MESH value> [ENV=V ...]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
r=$1; m=$2; shift 2
S=${SHOTS:-$(seq -s, 6000 50 12000)}
bash port/wk/run.sh "$r" ${SECS:-430} GOW_GPU_MESH=$m GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_TEE_SHOTS=$S "$@" > /dev/null 2>&1
echo "== $r"; python port/gpu13/teediff.py port/wk/runs/$r port/wk/shots/$r > port/wk/runs/$r/teediff.txt 2>&1
echo "shots $(grep -c max port/wk/runs/$r/teediff.txt) nonzero $(awk '$5 != "0.0000"' port/wk/runs/$r/teediff.txt | grep -c max) noshot $(grep -c 'no tee' port/wk/runs/$r/teediff.txt)"
awk '$5 != "0.0000"' port/wk/runs/$r/teediff.txt | head -10
echo "stale: $(grep -c 'stale ring' port/wk/runs/$r/run.log)"; rm -f port/wk/runs/$r/*.ppm
