#!/usr/bin/env bash
# gow2-cmp3 (copy of port/sh10/checks1.sh): PC checks of ext gow2-cmp (bin dir: BIN=port/cmp3/binN). Steps as there; 6 and 7 = tee without RAWCPU (two runs).
# (bad must be 0) + CHECK / KEYCHK / VSTATE + trace, s2 VCHK=3 + SETCHK, s3 tee RAWCPU=1. Max 1 PC instance (waits).
cd "$(dirname "$0")/../.."
export BIN="$PWD/${BIN:-port/cmp3/bin7}"
waitfree() { while powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; do sleep 20; done; } # any runner (max 1 PC instance)
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64"
S=${ONLY:-1235667}
case $S in *1*) waitfree
bash port/gen/run.sh c3k1 330 GOW_GPU_MESH=$M GOW_CHAIN_INPLACE_STREAM=2 GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 PS2X_GS_WORKER_TRACE=200 $C; echo s1 done
grep -E "chain-stream-check|chain-inplace\]|keychk\]|gpu-mesh-check\]|check verts" port/gen/runs/c3k1/run.log | tail -6 | cut -c1-250; grep -E "vstate\]" port/gen/runs/c3k1/run.log | tail -2 | cut -c1-250
grep "gow2-fps" port/gen/runs/c3k1/run.log | tail -2;; esac
case $S in *2*) waitfree
bash port/gen/run.sh c3k2 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_RAWKEY=2 $C; echo s2 done
grep "gs-hw-vchk\]" port/gen/runs/c3k2/run.log | tail -2; grep -E "setchk" port/gen/runs/c3k2/run.log | tail -2;; esac
case $S in *3*) waitfree; bash port/gen/tee.sh tee_c3k3 $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64; echo s3 done;; esac
case $S in *4*) waitfree; bash port/gen/tee.sh tee_c3k4 $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1; echo s4 done;; esac
case $S in *5*) waitfree
bash port/gen/run.sh c3k5 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 GOW_GPU_MESH_VCHK_AT=150 $C; echo s5 done
grep "gs-hw-vchk4\]" port/gen/runs/c3k5/run.log | tail -2 | cut -c1-250;; esac
case $S in *6*) waitfree; bash port/gen/tee.sh tee_c3k6 $M GOW_EE_PACE_STEPS=64; echo s6 done;; esac
case $S in *7*) waitfree; bash port/gen/tee.sh tee_c3k7 $M GOW_EE_PACE_STEPS=64; echo s7 done;; esac
echo ALL_DONE
