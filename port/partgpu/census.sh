#!/usr/bin/env bash
# gow2-partgpu step 1: particle census (GOW_VU1PKT_PARTCENSUS=2: phases + per-run signatures) on port/partgpu/${PCBIN:-bin}:
# fight (port/gen/run.sh default inputs, 330 s), menu (no inputs, 70 s), then level runs (fullcheck cards, lrun.py run 108 s)
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/partgpu/${PCBIN:-bin}"
C="GOW_GPU_MESH=0x3FFF35 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 GOW_EE_PACE_STEPS=64 GOW_VU1PKT_PARTCENSUS=2"
( source port/hw/pc_lock.sh; pc_lock_wait "gow2-partgpu (census)" 14400 || exit 1; trap pc_lock_release EXIT
  bash port/gen/run.sh pg_cen1 330 $C; echo fight done
  G0="2:lup*0.1" bash port/gen/run.sh pg_cenm 70 $C; echo menu done )
rm -rf port/fullcheck/bin_pg; mkdir -p port/fullcheck/bin_pg; cp "$BIN"/ps2EntryRunner.exe port/fullcheck/bin_pg/
for L in ${LEVELS:-RHOD50 BOG80 PEGA50}; do
  FCBIN="$PWD/port/fullcheck/bin_pg" python -u port/partgpu/lrun.py pg_cen_$L $L run $C; done
echo CENSUS_DONE
