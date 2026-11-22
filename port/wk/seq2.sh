#!/usr/bin/env bash
# gpu-wk: new2 (gow2-wk fix3-fix5): s2 line samples (PDB = out/build), c2 CHECK + KEYCHK + VSTATE, then A/B vs base x2
cd "$(dirname "$0")/../.."
P="bash port/wk/prof.sh"
BIN="$PWD/port/wk/bin_new2" $P s2 samp; echo s2 done
BIN="$PWD/port/wk/bin_new2" $P c2 time GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1; echo c2 done
python port/gen/intsum.py port/wk/runs/c2/run.log | head -40
bash port/wk/ab.sh ab2 bin_base bin_new2 2
echo ALL_DONE
