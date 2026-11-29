#!/bin/bash
# gow2-mipmesh: PC proof of bin3 (GOW_GS_HW_MIPMESH default on): fight tees with / without RAWCPU, VCHK=3 / SETCHK, VCHK=4,
# menu check (port/mipmesh/checks.sh one stage at a time with gaps), then long level tees on PEGA50 / BOG80 and the check runs
cd "$(dirname "$0")/../.."
export PC_LOCK_POLL=3
mkdir -p port/fullcheck/bin_mip3 && cp port/mipmesh/bin3/ps2EntryRunner.exe port/fullcheck/bin_mip3/
PCBIN=bin3 TAG=c GAP_MAX=300 bash port/mipmesh/gapseq.sh "3 6 7 2 5 m"
export FCBIN="$PWD/port/fullcheck/bin_mip3" TEE_SECS=200
python -u port/mipmesh/lrun.py t3_PEGA50_r0 PEGA50 tee
python -u port/mipmesh/lrun.py t3_BOG80_r1 BOG80 tee GOW_GS_HW_RAWCPU=1
python -u port/mipmesh/lrun.py t3_BOG80_r0 BOG80 tee
python -u port/mipmesh/lrun.py t3_PEGA50_r1 PEGA50 tee GOW_GS_HW_RAWCPU=1
python -u port/mipmesh/lrun.py k3_BOG80 BOG80 run GOW_GS_HW_MIPMESH_CHK=1
echo SEQ2_DONE
