#!/bin/bash
# gow2-partgpu: particle-heavy level tees (fullcheck start cards) with step C, after gapseq_e
cd "$(dirname "$0")/../.."
until grep -q "ALL_DONE" <(sed -n '/s3 done/,$p' port/partgpu/gapseq_e.out) && ! pgrep -f "gapseq.sh 6 2 1 m 3 5" >/dev/null; do sleep 30; done
cp port/partgpu/bin3/ps2EntryRunner.exe port/fullcheck/bin_pg/
export PC_LOCK_POLL=3 FCBIN="$PWD/port/fullcheck/bin_pg" TEE_SECS=200
for L in BOG80 RHOD50 PEGA50; do python -u port/partgpu/lrun.py lt_$L $L tee GOW_GPU_MESH_PARTC=1; done
echo LTEE_DONE
