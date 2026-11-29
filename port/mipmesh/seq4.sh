#!/bin/bash
# gow2-mipmesh: particle program census for the task-2 scoping (fight, GOW_VU1PKT_PARTCENSUS=1, bin3, Switch mesh mask)
cd "$(dirname "$0")/../.."
until grep -q SEQ3_DONE port/mipmesh/seq3.out; do sleep 30; done
source port/hw/pc_lock.sh; PC_LOCK_POLL=3 pc_lock_wait "gow2-mipmesh (partcensus)" 14400 || exit 1; trap pc_lock_release EXIT
BIN="$PWD/port/mipmesh/bin3" bash port/gen/run.sh mipm_pc1 330 GOW_GPU_MESH=0x3FFF35 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64 GOW_VU1PKT_PARTCENSUS=1
grep -a "vu1pkt-part-census" port/gen/runs/mipm_pc1/run.log | tail -6 | cut -c1-400
echo SEQ4_DONE
