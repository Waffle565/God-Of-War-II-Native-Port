#!/usr/bin/env bash
# gow2-cmp4: after t9: e1 = class B with the fail-pass reuse off (GOW_GPU_MESH_FREUSE=0: pass draw = the family's plain stage)
cd "$(dirname "$0")/../.."
until grep -q "^T9DONE" port/cmp3/t9.out 2>/dev/null; do sleep 20; done
bash port/cmp3/tee.sh port/cmp3/bin8 c4_e1 GOW_GPU_MESH_TEE_GPUHASH=1 GOW_GPU_MESH_FREUSE=0 > port/cmp3/e1.out 2>&1
python port/cmp3/hashdep.py port/gen/runs/c4_e1/run.log >> port/cmp3/e1.out
echo E1DONE >> port/cmp3/e1.out
