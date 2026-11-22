#!/usr/bin/env bash
# gpu-wk2: new7 (meshu::tag branch-free shuffles): c9 CHECK + KEYCHK + VSTATE, v9 VCHK=4, ab9 GSWorker A/B x3, kb9 KINDTIME A/B
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/wk/bin_new7"
P="bash port/wk/prof.sh"; M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
waitfree() { while tasklist //FI "IMAGENAME eq ps2EntryRunner.exe" | grep -q ps2EntryRunner; do sleep 5; done; }
$P c9 time GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1; echo c9 done
python port/gen/intsum.py port/wk/runs/c9/run.log | head -12
waitfree; bash port/wk/run.sh v9 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 $C; echo v9 done
grep -a "gs-hw-vchk4\]" port/wk/runs/v9/run.log | grep -v " key " | tail -3
bash port/wk/ab.sh ab9 bin_base bin_new7 3
bash port/wk/kab.sh kb9 bin_base bin_new7 1
echo ALL_DONE
