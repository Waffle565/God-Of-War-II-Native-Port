#!/usr/bin/env bash
# gpu-sh3: PC exactness of ext gow2-sh 0f00a99+ (key table kept across pool segments, pool 2^19 with draw-relative slots,
# uMeshSlot0): s1 CHECK + KEYCHK + VSTATE, s2 VCHK=3 (real per-family compiles) + SETCHK, s3 VCHK=4 (draw programs as
# drawn), s4 tee RAWCPU=1, s5 timing pass (switches 0: hit counts, segment changes). Max 1 PC instance (waits).
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/sh/bin"
waitfree() { while powershell -NoProfile -c "if (Get-Process ps2EntryRunner -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }"; do sleep 20; done; }
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
S=${ONLY:-12345}
case $S in *5*) waitfree
bash port/gen/run.sh sh15 300 GOW_GPU_MESH=$M PS2X_GS_WORKER=1 $C; echo s5 done
grep -E "^\[gpu-mesh\] runs|gpu-mesh-unlit\] runs|gpu-mesh-coldiv\] runs|gs-hw-mesh\] (gpu|direct)" port/gen/runs/sh15/run.log | tail -5 | cut -c1-260;; esac
case $S in *1*) waitfree
bash port/gen/run.sh sh13 330 GOW_GPU_MESH=$M GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo s1 done
grep -E "keychk\]|gpu-mesh-check\]" port/gen/runs/sh13/run.log | tail -6 | cut -c1-260
grep -E "vstate\]" port/gen/runs/sh13/run.log | tail -3 | cut -c1-260;; esac
case $S in *2*) waitfree
bash port/gen/run.sh sh14 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo s2 done
grep "gs-hw-vchk\]" port/gen/runs/sh14/run.log | tail -3
grep "gs-hw-mesh\] gpu" port/gen/runs/sh14/run.log | tail -1 | cut -c1-300;; esac
case $S in *3*) waitfree
bash port/gen/run.sh sh16 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 $C; echo s3 done
grep "gs-hw-vchk4\]" port/gen/runs/sh16/run.log | grep -v "key\b" | tail -3
grep -c "vchk4\] key" port/gen/runs/sh16/run.log;; esac
case $S in *4*) waitfree
bash port/gen/tee.sh sh17 $M GOW_GS_HW_RAWCPU=1; echo s4 done;; esac
echo ALL_DONE
