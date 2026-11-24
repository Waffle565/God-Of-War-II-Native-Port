#!/usr/bin/env bash
# gpu-sh17: PC census run (GOW_VU1_CLIPCEN=1 + the families' stats), Switch-like configuration. usage: cen.sh <name> [ENV=..]
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/sh17/${PCBIN:-bin}"
source port/hw/pc_lock.sh
N=$1; shift
pc_lock_wait "gpu-sh17 ($N)" || exit 1; trap pc_lock_release EXIT
bash port/gen/run.sh $N 330 GOW_GPU_MESH=0x3FFF35 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64 GOW_VU1PKT_STATS=1 "$@"
echo RUN_DONE $N
