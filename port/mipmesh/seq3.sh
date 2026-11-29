#!/bin/bash
# gow2-mipmesh: family 8 mip batches (ATLAS220 / ATLAS240 from the census): check run + tees on bin3
cd "$(dirname "$0")/../.."
export PC_LOCK_POLL=3 FCBIN="$PWD/port/fullcheck/bin_mip3" TEE_SECS=200
until grep -q SEQ2_DONE port/mipmesh/seq2.out; do sleep 30; done
python -u port/mipmesh/lrun.py k3_ATLAS220 ATLAS220 run GOW_GS_HW_MIPMESH_CHK=1
python -u port/mipmesh/lrun.py t3_ATLAS220_r0 ATLAS220 tee
python -u port/mipmesh/lrun.py t3_ATLAS220_r1 ATLAS220 tee GOW_GS_HW_RAWCPU=1
python -u port/mipmesh/lrun.py k3_ATLAS240 ATLAS240 run GOW_GS_HW_MIPMESH_CHK=1
echo SEQ3_DONE
