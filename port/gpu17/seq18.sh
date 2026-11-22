#!/usr/bin/env bash
# gpu-k18: the VCHK run, the tees and the timing A/B in a row (one instance at a time)
cd "$(dirname "$0")"
bash run.sh v1 330 GOW_GPU_MESH=0x38FF35 GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 > /dev/null 2>&1
bash tee.sh ta 0x80000 > runs/ta.txt 2>&1
bash tee.sh tb 0x300000 > runs/tb.txt 2>&1
bash tee.sh tc 0x38FF35 > runs/tc.txt 2>&1
for r in "ka 0xFF35" "kb 0x38FF35"; do set -- $r; bash run.sh $1 330 GOW_GPU_MESH=$2 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_VU1PKT_KINDTIME=1 > /dev/null 2>&1; done
echo SEQ_DONE > runs/seq18.done
