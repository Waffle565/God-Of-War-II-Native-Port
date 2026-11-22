#!/usr/bin/env bash
# gpu-wk: after a change: <pfx>w1 / <pfx>w2 GSWorker time, <pfx>c1 CHECK + KEYCHK + VSTATE (mask 0x3FFF35, the prof.sh env)
cd "$(dirname "$0")/../.."
P="bash port/wk/prof.sh"; X=${1:-x}
$P ${X}w1 time; echo ${X}w1 done
$P ${X}w2 time; echo ${X}w2 done
$P ${X}c1 time GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1; echo ${X}c1 done
python port/gen/intsum.py port/wk/runs/${X}c1/run.log | head -40
grep "keychk" port/wk/runs/${X}c1/run.log | tail -3
echo ALL_DONE
