#!/usr/bin/env bash
# gow2-meshcpu: paths from port/spr3 renamed (runs mc*, tees tee_mc*)
# gow2-meshcpu: copy of port/spr2/checks.sh (exe port/meshcpu/bin, runs s3*, tees tee_s3*)
# gpu-spr2 (copy of port/sh18/checks.sh, + stage p = family 16 sprites / lines VCHK=3 with GOW_GPU_MESH_PRIMTEST=400, part2 s1b; stages 7 8 = two more tees without RAWCPU, 9 = tee RAWCPU=1 with GOW_VU1_CULLSKIP=0 GOW_VU1_STRIPSKIP=0, only on ONLY=9): PC checks of the merged gow2-sh
# (bad must be 0) + CHECK / KEYCHK / VSTATE + trace, s2 VCHK=3 + SETCHK, s3 tee RAWCPU=1. Max 1 PC instance (waits).
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/meshcpu/${PCBIN:-bin}"
source port/hw/pc_lock.sh; pc_lock_wait "gow2-meshcpu (checks ${ONLY:-all})" 14400 || exit 1; trap pc_lock_release EXIT; waitfree() { :; }
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64"
S=${ONLY:-1235678m}
case $S in *1*) waitfree
bash port/gen/run.sh mc${TAG:-a}1 330 GOW_GPU_MESH=$M GOW_CHAIN_INPLACE_STREAM=2 GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 PS2X_GS_WORKER_TRACE=200 $C; echo s1 done
grep -E "chain-stream-check|chain-inplace\]|keychk\]|gpu-mesh-check\]|check verts" port/gen/runs/mc${TAG:-a}1/run.log | tail -6 | cut -c1-250; grep -E "vstate\]" port/gen/runs/mc${TAG:-a}1/run.log | tail -2 | cut -c1-250
grep "gow2-fps" port/gen/runs/mc${TAG:-a}1/run.log | tail -2;; esac
case $S in *K*) waitfree
bash port/gen/run.sh mc${TAG:-a}K 330 GOW_GPU_MESH=$M GOW_VU1_CULLSKIP=2 GOW_VU1_STRIPSKIP=2 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 $C; echo sK done
grep -aE "cullskip\]|stripskip\]|skip-chk\]" port/gen/runs/mc${TAG:-a}K/run.log | tail -4 | cut -c1-250;; esac
case $S in *2*) waitfree
bash port/gen/run.sh mc${TAG:-a}2 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_RAWKEY=2 $C; echo s2 done
grep "gs-hw-vchk\]" port/gen/runs/mc${TAG:-a}2/run.log | tail -2; grep -E "setchk" port/gen/runs/mc${TAG:-a}2/run.log | tail -2;; esac
case $S in *3*) waitfree; bash port/gen/tee.sh tee_mc${TAG:-a}3 $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64; echo s3 done;; esac
case $S in *4*) waitfree; bash port/gen/tee.sh tee_mc${TAG:-a}4 $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1; echo s4 done;; esac
case $S in *5*) waitfree
bash port/gen/run.sh mc${TAG:-a}5 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 GOW_GPU_MESH_VCHK_AT=150 $C; echo s5 done
grep "gs-hw-vchk4\]" port/gen/runs/mc${TAG:-a}5/run.log | tail -2 | cut -c1-250;; esac
case $S in *6*) waitfree; bash port/gen/tee.sh tee_mc${TAG:-a}6 $M GOW_EE_PACE_STEPS=64; echo s6 done;; esac
case $S in *7*) waitfree; bash port/gen/tee.sh tee_mc${TAG:-a}7 $M GOW_EE_PACE_STEPS=64; echo s7 done;; esac
case $S in *8*) waitfree; bash port/gen/tee.sh tee_mc${TAG:-a}8 $M GOW_EE_PACE_STEPS=64; echo s8 done;; esac
case $S in *9*) waitfree; bash port/gen/tee.sh tee_mc${TAG:-a}9 $M GOW_GS_HW_RAWCPU=1 GOW_VU1_CULLSKIP=0 GOW_VU1_STRIPSKIP=0 GOW_EE_PACE_STEPS=64; echo s9 done;; esac
case $S in *p*) waitfree
bash port/gen/run.sh mc${TAG:-a}p 400 GOW_GPU_MESH=0x10000 GOW_GPU_MESH_PRIMTEST=400 GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1; echo sp done
grep "gs-hw-vchk\]" port/gen/runs/mc${TAG:-a}p/run.log | tail -3 | cut -c1-300; grep -o "sprite / line gpu.*" port/gen/runs/mc${TAG:-a}p/run.log | tail -1;; esac
case $S in *m*) waitfree; rm -rf port/pcsx2cmp/bin_mcspr${TAG:-a}; mkdir -p port/pcsx2cmp/bin_mcspr${TAG:-a}; cp "$BIN"/ps2EntryRunner.exe port/pcsx2cmp/bin_mcspr${TAG:-a}/
  bash port/pcsx2cmp/menucheck.sh bin_mcspr${TAG:-a}; echo sm done;; esac
grep -aoE "tab peak [0-9]+ full [0-9]+ rehomed [0-9]+ .records [0-9]+." port/gen/runs/mc${TAG:-a}1/run.log 2>/dev/null | tail -3
echo ALL_DONE
