#!/usr/bin/env bash
# gpu-sh2: PC exactness of the pool segments + publishing waitConsumed (ext gow2-sh 5b5ba6c: + stage publish, segment submits): same as checks2.sh
# f1 VCHK=3 (real per-family compiles vs the CPU model) + SETCHK, f2 VCHK=4 (draw programs as drawn, per run), f3 tee RAWCPU=1.
# Waits until no other ps2EntryRunner runs (max 1 PC instance).
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/sh/bin"
waitfree() { while powershell -NoProfile -c "if (Get-Process ps2EntryRunner -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }"; do sleep 20; done; }
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
waitfree
bash port/gen/run.sh sh10 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo f1 done
grep "gs-hw-vchk\]" port/gen/runs/sh10/run.log | tail -3
grep "gs-hw-mesh\]" port/gen/runs/sh10/run.log | tail -1
waitfree
bash port/gen/run.sh sh11 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 $C; echo f2 done
grep "gs-hw-vchk4\]" port/gen/runs/sh11/run.log | grep -v "key\b" | tail -3
grep -c "vchk4\] key" port/gen/runs/sh11/run.log
waitfree
bash port/gen/tee.sh sh12 $M GOW_GS_HW_RAWCPU=1; echo f3 done
echo ALL_DONE
