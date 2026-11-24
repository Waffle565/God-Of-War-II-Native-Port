#!/usr/bin/env bash
# gow2-cmp3: tee run with every present compared in the process (GOW_GPU_MESH_TEE_PRESCMP) over 6000-12000; only differing
# shots are written. usage: tee.sh <bin dir> <name> [ENV=V ...]   (runs in port/gen/runs/<name>, max 1 PC instance)
cd "$(dirname "$0")/../.."
B=$1; r=$2; shift 2
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
while powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; do sleep 20; done
BIN="$PWD/$B" bash port/gen/run.sh "$r" ${SECS:-430} GOW_GPU_MESH=${MESH:-0x3FFF35} GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE=1 \
  GOW_GPU_MESH_TEE_SHOTS=${RANGE:-6000-12000} GOW_GPU_MESH_TEE_PRESCMP=1 GOW_EE_PACE_STEPS=64 "$@" > /dev/null 2>&1
D=port/gen/runs/$r
echo "== $r: differing presents $(grep -c '^\[tee-pres\] p=' $D/run.log), auto windows $(grep -c 'auto trace' $D/run.log), tee-pix $(grep -c '^\[tee-pix\]' $D/run.log)"
grep '^\[tee-pres\]' $D/run.log | head -40 | cut -c1-200
