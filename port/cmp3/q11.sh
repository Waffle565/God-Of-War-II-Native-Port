#!/usr/bin/env bash
# gow2-cmp4: after e1: e2 = every two-pass / counting mesh batch as CPU vertices (GOW_GPU_MESH_TWOPASSCPU=1, bin10)
cd "$(dirname "$0")/../.."
until grep -q "^E1DONE" port/cmp3/e1.out 2>/dev/null; do sleep 20; done
bash port/cmp3/tee.sh port/cmp3/bin10 c4_e2 GOW_GPU_MESH_TEE_GPUHASH=1 GOW_GPU_MESH_TWOPASSCPU=1 > port/cmp3/e2.out 2>&1
python port/cmp3/hashdep.py port/gen/runs/c4_e2/run.log >> port/cmp3/e2.out
echo E2DONE >> port/cmp3/e2.out
