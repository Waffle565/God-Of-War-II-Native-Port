#!/usr/bin/env bash
# gpu-part2 gow2-part2 (copy of port/part2/tee.sh): tee run over the fight window (shots every 50 presents
# 6000-12000). usage: tee.sh <name> <GOW_GPU_MESH value> [ENV=V ...]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
r=$1; m=$2; shift 2
S=${SHOTS:-$(seq -s, 6000 50 12000)}
bash port/part2/run.sh "$r" ${SECS:-430} GOW_GPU_MESH=$m GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_TEE_SHOTS=$S "$@" > /dev/null 2>&1
echo "== $r"; python port/gpu13/teediff.py port/part2/runs/$r port/part2/shots/$r > port/part2/runs/$r/teediff.txt 2>&1
echo "shots $(grep -c max port/part2/runs/$r/teediff.txt) nonzero $(awk '$5 != "0.0000"' port/part2/runs/$r/teediff.txt | grep -c max) noshot $(grep -c 'no tee' port/part2/runs/$r/teediff.txt)"
awk '$5 != "0.0000"' port/part2/runs/$r/teediff.txt | head -10
echo "stale: $(grep -c 'stale ring' port/part2/runs/$r/run.log)"; rm -f port/part2/runs/$r/*.ppm
