#!/usr/bin/env bash
# gpu-sh14: PC checks of ext gow2-sh (copy of port/sh10/checks1.sh, bin port/sh14/$PCBIN): s1 chain-stream + CHECK / KEYCHK / VSTATE, s2 VCHK=3 + SETCHK, s3 tee RAWCPU=1, s5 VCHK=4, s6 tee; menu: port/pcsx2cmp/menucheck.sh
# (bad must be 0) + CHECK / KEYCHK / VSTATE + trace, s2 VCHK=3 + SETCHK, s3 tee RAWCPU=1. Max 1 PC instance (waits).
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/sh14/${PCBIN:-bin}"
waitfree() { while powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\" | Where-Object { \$_.ExecutablePath -like '*\port\sh14\bin*' }).Count) { exit 0 } else { exit 1 }"; do sleep 20; done; } # only this tool's runners (gpu-sh10)
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64"
S=${ONLY:-12356}
case $S in *1*) waitfree
bash port/gen/run.sh sh14${TAG:-a}1 330 GOW_GPU_MESH=$M GOW_CHAIN_INPLACE_STREAM=2 GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 PS2X_GS_WORKER_TRACE=200 $C; echo s1 done
grep -E "chain-stream-check|chain-inplace\]|keychk\]|gpu-mesh-check\]|check verts" port/gen/runs/sh14${TAG:-a}1/run.log | tail -6 | cut -c1-250; grep -E "vstate\]" port/gen/runs/sh14${TAG:-a}1/run.log | tail -2 | cut -c1-250
grep "gow2-fps" port/gen/runs/sh14${TAG:-a}1/run.log | tail -2;; esac
case $S in *2*) waitfree
bash port/gen/run.sh sh14${TAG:-a}2 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_RAWKEY=2 $C; echo s2 done
grep "gs-hw-vchk\]" port/gen/runs/sh14${TAG:-a}2/run.log | tail -2; grep -E "setchk" port/gen/runs/sh14${TAG:-a}2/run.log | tail -2;; esac
case $S in *3*) waitfree; bash port/gen/tee.sh tee_sh14${TAG:-a}3 $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64; echo s3 done;; esac
case $S in *4*) waitfree; bash port/gen/tee.sh tee_sh14${TAG:-a}4 $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1; echo s4 done;; esac
case $S in *5*) waitfree
bash port/gen/run.sh sh14${TAG:-a}5 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 GOW_GPU_MESH_VCHK_AT=150 $C; echo s5 done
grep "gs-hw-vchk4\]" port/gen/runs/sh14${TAG:-a}5/run.log | tail -2 | cut -c1-250;; esac
case $S in *6*) waitfree; bash port/gen/tee.sh tee_sh14${TAG:-a}6 $M GOW_EE_PACE_STEPS=64; echo s6 done;; esac
case $S in *m*) waitfree; rm -rf port/pcsx2cmp/bin_sh14${TAG:-a}; mkdir -p port/pcsx2cmp/bin_sh14${TAG:-a}; cp "$BIN"/ps2EntryRunner.exe port/pcsx2cmp/bin_sh14${TAG:-a}/
  bash port/pcsx2cmp/menucheck.sh bin_sh14${TAG:-a}; echo sm done;; esac
grep -aoE "tab peak [0-9]+ full [0-9]+ rehomed [0-9]+ .records [0-9]+." port/gen/runs/sh14${TAG:-a}1/run.log 2>/dev/null | tail -3
echo ALL_DONE
