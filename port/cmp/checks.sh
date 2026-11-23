#!/usr/bin/env bash
# pcsx2-fix: PC exactness of ext gow2-cmp (port/sh/checks9.sh's set on port/cmp/bin): c1 CHECK + KEYCHK + VSTATE, c3 VCHK=3 +
# SETCHK, c4 VCHK=4, c5 tee RAWCPU=1. Waits for any running ps2EntryRunner (max 1 PC instance).
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/cmp/bin"
waitfree() { while powershell -NoProfile -c "if (Get-Process ps2EntryRunner -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }"; do sleep 20; done; }
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
S=${ONLY:-1345}
ck() { grep -E "keychk\]|gpu-mesh-check\]|unlit-defer\]|check verts" port/cmp/runs/$1/run.log | tail -8 | cut -c1-300
  grep -E "vstate\]" port/cmp/runs/$1/run.log | tail -2 | cut -c1-300; }
case $S in *1*) waitfree
bash port/cmp/crun.sh ck1 330 GOW_GPU_MESH=$M GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo c1 done; ck ck1;; esac
case $S in *3*) waitfree
bash port/cmp/crun.sh ck3 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_RAWKEY=2 $C; echo c3 done
grep "gs-hw-vchk\]" port/cmp/runs/ck3/run.log | tail -2; grep -E "setchk" port/cmp/runs/ck3/run.log | tail -2 | cut -c1-200;; esac
case $S in *4*) waitfree
bash port/cmp/crun.sh ck4 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 GOW_GPU_MESH_RAWKEY=2 $C; echo c4 done
grep "gs-hw-vchk4\]" port/cmp/runs/ck4/run.log | grep -v "key\b" | tail -2;; esac
case $S in *5*) waitfree; bash port/cmp/tee.sh ck5 $M GOW_GS_HW_RAWCPU=1; echo c5 done;; esac
echo ALL_DONE
