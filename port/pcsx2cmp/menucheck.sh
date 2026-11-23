#!/usr/bin/env bash
# The load-menu route in the standard PC exactness checks (gpu-sh9, docs/pcsx2-compare.md "Menu check"): the pcsx2cmp card,
# title -> Load -> slot list -> "Load Complete" (backdrop braziers / columns: family 8 over raw layers), Switch default mesh
# configuration (portrun.sh). usage: menucheck.sh <runner dir under port/pcsx2cmp, e.g. bin_sh11> [stages, default 1234]
#   1 CHECK + KEYCHK + VSTATE   2 VCHK=3 + SETCHK   3 VCHK=4   4 tee (GPU mesh vs the CPU, menu presents) + brazier crop
# Prints the check lines; brazier mad vs the exact run L3 (~3.9 / ~1.0 = correct: the text overlay; the family-8 fault 6.2).
cd "$(dirname "$0")/../.."
export PORTBIN=$1; S=${2:-1234}; P=mc_$1
b() { grep "brazier" | sed "s/^/  /"; }
case $S in *1*) bash port/sh9/menu.sh ${P}_1 GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 | b
  L=port/pcsx2cmp/runs/${P}_1/run.log
  grep -E "check verts" $L | tail -1 | grep -oE "check verts [0-9]+ bad [0-9]+"; grep -E "gpu-mesh-check\]" $L | tail -2 | cut -c1-200
  grep "keychk\]" $L | tail -1; grep "gpu-mesh-vstate\] runs" $L | tail -1 | cut -c1-200;; esac
case $S in *2*) bash port/sh9/menu.sh ${P}_2 GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_SETCHK=1 | b
  L=port/pcsx2cmp/runs/${P}_2/run.log; grep "gs-hw-vchk\]" $L | tail -2; grep -i "setchk\]" $L | tail -1 | cut -c1-200;; esac
case $S in *3*) bash port/sh9/menu.sh ${P}_3 GOW_GPU_MESH_VCHK=4 | b
  grep "gs-hw-vchk4\]" port/pcsx2cmp/runs/${P}_3/run.log | tail -1 | cut -c1-200;; esac
case $S in *4*) SECS=75 bash port/sh9/menu.sh ${P}_4 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_TEE_SHOTS=$(seq -s, 2600 50 3400) | b
  D=port/pcsx2cmp/runs/${P}_4; python port/gpu13/teediff.py $D port/pcsx2cmp/shots/tee_$P > $D/teediff.txt 2>&1
  echo "  tee shots $(grep -c max $D/teediff.txt) nonzero $(awk '$5 != "0.0000"' $D/teediff.txt | grep -c max)"; awk '$5 != "0.0000"' $D/teediff.txt | head -5
  rm -f $D/*.ppm;; esac
echo MENU_DONE
