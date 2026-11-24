#!/usr/bin/env bash
# gow2-cmp4: after e2: e3 = class B with every raw batch on the CPU (GOW_GS_HW_RAWCPU=1, bin8, GPUHASH)
cd "$(dirname "$0")/../.."
until grep -q "^E2DONE" port/cmp3/e2.out 2>/dev/null; do sleep 20; done
bash port/cmp3/tee.sh port/cmp3/bin8 c4_e3 GOW_GPU_MESH_TEE_GPUHASH=1 GOW_GS_HW_RAWCPU=1 > port/cmp3/e3.out 2>&1
python port/cmp3/hashdep.py port/gen/runs/c4_e3/run.log >> port/cmp3/e3.out
echo E3DONE >> port/cmp3/e3.out
