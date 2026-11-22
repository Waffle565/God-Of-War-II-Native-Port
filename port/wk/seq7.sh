#!/usr/bin/env bash
# gpu-wk2: base references (bin_base = gow2-mile 56b7632 merged state): k7 KCHECK (mesh off), c7 CHECK + KEYCHK + VSTATE
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/wk/bin_base"
P="bash port/wk/prof.sh"
MASK=0 $P k7 time GOW_VU1PKT_KCHECK=1; echo k7 done; grep -a "differs" port/wk/runs/k7/run.log | cut -c1-200 | sort | uniq -c | head
$P c7 time GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1; echo c7 done
python port/gen/intsum.py port/wk/runs/c7/run.log | head -12
echo ALL_DONE
