#!/usr/bin/env bash
# gow2-partgpu: short debug run (PC lock), usage: dbg.sh <name> <secs> [ENV=V ...]
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/partgpu/${PCBIN:-bin}"
export cfree=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d '\r')
df() { printf 'Filesystem 1G-blocks Used Available Use%% Mounted\nC: 0 0 %sG 0%% /c\n' "$cfree"; }; export -f df
source port/hw/pc_lock.sh; pc_lock_wait "gow2-partgpu (dbg)" 14400 || exit 1; trap pc_lock_release EXIT
n=$1; s=$2; shift 2
bash port/gen/run.sh $n $s GOW_GPU_MESH=0x3FFF35 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 GOW_EE_PACE_STEPS=64 "$@"
echo DBG_DONE
