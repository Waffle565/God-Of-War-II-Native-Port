#!/bin/bash
# gow2-mipmesh: first PC proof of the GPU mip path (bin_mip2): check-mode runs, then level tees with and without RAWCPU
cd "$(dirname "$0")/../.."
export FCBIN="$PWD/port/fullcheck/bin_mip2" PC_LOCK_POLL=3
python -u port/mipmesh/lrun.py k_PEGA50 PEGA50 run GOW_GS_HW_MIPMESH=1 GOW_GS_HW_MIPMESH_CHK=1
python -u port/mipmesh/lrun.py k_BOG80 BOG80 run GOW_GS_HW_MIPMESH=1 GOW_GS_HW_MIPMESH_CHK=1
python -u port/mipmesh/lrun.py t_PEGA50_r0 PEGA50 tee GOW_GS_HW_MIPMESH=1
python -u port/mipmesh/lrun.py t_BOG80_r0 BOG80 tee GOW_GS_HW_MIPMESH=1
python -u port/mipmesh/lrun.py t_PEGA50_r1 PEGA50 tee GOW_GS_HW_MIPMESH=1 GOW_GS_HW_RAWCPU=1
python -u port/mipmesh/lrun.py t_BOG80_r1 BOG80 tee GOW_GS_HW_MIPMESH=1 GOW_GS_HW_RAWCPU=1
echo SEQ1_DONE
