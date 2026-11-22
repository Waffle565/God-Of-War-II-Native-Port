#!/usr/bin/env bash
# gpu-wk: new3 (gow2-wk HEAD): c3 CHECK + KEYCHK + VSTATE, v3 VCHK=4, t3 tee (full mask, RAWCPU=1), s3 samples, KINDTIME A/B vs base
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/wk/bin_new3"
P="bash port/wk/prof.sh"; M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
waitfree() { while tasklist //FI "IMAGENAME eq ps2EntryRunner.exe" | grep -q ps2EntryRunner; do sleep 5; done; }
$P c3 time GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1; echo c3 done
python port/gen/intsum.py port/wk/runs/c3/run.log | head -40
waitfree; bash port/wk/run.sh v3 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 $C; echo v3 done
grep "gs-hw-vchk4\]" port/wk/runs/v3/run.log | grep -v " key " | tail -3
waitfree; bash port/wk/tee.sh t3 $M GOW_GS_HW_RAWCPU=1; echo t3 done
$P s3 samp; echo s3 done
bash port/wk/kab.sh kb bin_base bin_new3 1
echo ALL_DONE
