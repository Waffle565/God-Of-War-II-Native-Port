#!/usr/bin/env bash
# gpu-sh17: a sequence of PC runs under one PC lock. usage: seq.sh "<name> ENV=.. ENV=.." ["<name> ..."] ...
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/sh17/${PCBIN:-bin}"
source port/hw/pc_lock.sh
pc_lock_wait "gpu-sh17 (seq $*)" || exit 1; trap pc_lock_release EXIT
for spec in "$@"; do
  set -- $spec; N=$1; shift
  bash port/gen/run.sh $N ${SECS:-330} GOW_GPU_MESH=0x3FFF35 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64 GOW_VU1PKT_STATS=1 "$@"
  echo RUN_DONE $N
done
echo SEQ_DONE
