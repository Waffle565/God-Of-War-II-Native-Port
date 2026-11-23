#!/usr/bin/env bash
# gpu-sh5: PC exactness of ext gow2-sh 639aaca (+ pro in place, path A on the named SetA, RAWKEY default 2; + one index pass, Skin / Lit straight into the pool, Cont by pointer, KeyTab successor prefetch, lazy FPCR): c1 CHECK + KEYCHK +
# VSTATE (default), c2 the same with GOW_GPU_MESH_RAWKEY=2, c3 VCHK=3 + SETCHK, c4 VCHK=4. Max 1 PC instance (waits).
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/sh/bin3"
waitfree() { while powershell -NoProfile -c "if (Get-Process ps2EntryRunner -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }"; do sleep 20; done; }
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
S=${ONLY:-1234}
ck() { grep -E "keychk\]|gpu-mesh-check\]|unlit-defer\]|check verts" port/gen/runs/$1/run.log | tail -8 | cut -c1-300
  grep -E "vstate\]" port/gen/runs/$1/run.log | tail -2 | cut -c1-300; grep -E "unlit\] runs|coldiv\] runs|^\[gpu-mesh\] runs" port/gen/runs/$1/run.log | tail -3 | cut -c1-200; }
case $S in *1*) waitfree
bash port/gen/run.sh sh51 330 GOW_GPU_MESH=$M GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo c1 done; ck sh51;; esac
case $S in *2*) waitfree
bash port/gen/run.sh sh52 330 GOW_GPU_MESH=$M GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 GOW_GPU_MESH_RAWKEY=2 $C; echo c2 done; ck sh52;; esac
case $S in *3*) waitfree
bash port/gen/run.sh sh53 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_RAWKEY=2 $C; echo c3 done
grep "gs-hw-vchk\]" port/gen/runs/sh53/run.log | tail -2; grep -E "setchk" port/gen/runs/sh53/run.log | tail -2;; esac
case $S in *4*) waitfree
bash port/gen/run.sh sh54 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 GOW_GPU_MESH_RAWKEY=2 $C; echo c4 done
grep "gs-hw-vchk4\]" port/gen/runs/sh54/run.log | grep -v "key\b" | tail -2;; esac
case $S in *5*) waitfree; BIN="$PWD/port/sh/bin3" bash port/gen/tee.sh tee_s5c $M GOW_GS_HW_RAWCPU=1; echo c5 done;; esac
echo ALL_DONE
