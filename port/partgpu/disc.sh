#!/usr/bin/env bash
# gow2-partgpu: tee crash discrimination, PARTC off vs on (bin3), 120 s each
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/partgpu/${PCBIN:-bin3}" PC_LOCK_POLL=2
export cfree=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d '\r')
df() { printf 'Filesystem 1G-blocks Used Available Use%% Mounted\nC: 0 0 %sG 0%% /c\n' "$cfree"; }; export -f df
source port/hw/pc_lock.sh; pc_lock_wait "gow2-partgpu (disc)" 14400 || exit 1; trap pc_lock_release EXIT
T="GOW_GPU_MESH=0x3FFF35 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_TEE_SHOTS=6000 GOW_EE_PACE_STEPS=64"
bash port/gen/run.sh pgdisc0 120 $T; echo "off: $(grep -a gow2-fps port/gen/runs/pgdisc0/run.log | tail -1)"
bash port/gen/run.sh pgdisc1 120 $T GOW_GPU_MESH_PARTC=1; echo "on: $(grep -a gow2-fps port/gen/runs/pgdisc1/run.log | tail -1)"
echo DISC_DONE
