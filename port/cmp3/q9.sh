#!/usr/bin/env bash
# gow2-cmp4: after allchecks (menu8.out ALLDONE): t9 = class-B experiment GOW_GPU_MESH_OPAQUEUV=1 on bin9 (GPUHASH, every present)
cd "$(dirname "$0")/../.."
until grep -q "^ALLDONE" port/cmp3/menu8.out 2>/dev/null; do sleep 20; done
bash port/cmp3/tee.sh port/cmp3/bin9 c3_t9 GOW_GPU_MESH_TEE_GPUHASH=1 GOW_GPU_MESH_OPAQUEUV=1 > port/cmp3/t9.out 2>&1
python port/cmp3/hashcls.py port/gen/runs/c3_t9/run.log | grep -v "^p=\|^  [ms] " >> port/cmp3/t9.out
echo T9DONE >> port/cmp3/t9.out
