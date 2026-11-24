#!/usr/bin/env bash
# gpu-sh16: PC checks of ext gow2-sh with GOW_VU1_LAZY (copy of port/sh14/checks.sh, bin port/sh16/$PCBIN). Stages (ONLY):
#  1 chain-stream + CHECK / KEYCHK / VSTATE (lazy is off inside CHECK / VSTATE runs: the standard proof at the switch's 0)
#  K KEYCHK + chain-stream with GOW_VU1_LAZY=$LZ (the lazy keys checked against the materialized vertices)
#  2 VCHK=3 + SETCHK, 5 VCHK=4 (with LZ)
#  3 tee RAWCPU=1, 6 tee without RAWCPU (with LZ; LZ=2 = poison: a reader that skips the materialization shows)
#  m menucheck (LZ exported)
# Max 1 PC instance: waits for any ps2EntryRunner (other agents' included).
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/sh16/${PCBIN:-bin}"
waitfree() { while powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; do sleep 20; done; }
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64"
LZ=${LZ:-2}; T=${TAG:-a}
# the lazy path runs on in-place chains, i.e. with the GS worker (the Switch configuration): every lazy stage has it
W="PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1"; L="GOW_VU1_LAZY=$LZ $W"
S=${ONLY:-1K2356m}
lz() { grep -aE "vu1-lazy\]" "$1" | tail -2 | cut -c1-400; }
case $S in *1*) waitfree
bash port/gen/run.sh sh16${T}1 330 GOW_GPU_MESH=$M GOW_CHAIN_INPLACE_STREAM=2 GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 $C; echo s1 done
grep -aE "chain-stream-check|keychk\]|check verts" port/gen/runs/sh16${T}1/run.log | tail -6 | cut -c1-250; grep -aE "vstate\]" port/gen/runs/sh16${T}1/run.log | tail -2 | cut -c1-250;; esac
case $S in *K*) waitfree
bash port/gen/run.sh sh16${T}K 330 GOW_GPU_MESH=$M GOW_CHAIN_INPLACE_STREAM=2 GOW_GPU_MESH_KEYCHK=1 $L $C; echo sK done
grep -aE "chain-stream-check|keychk\]" port/gen/runs/sh16${T}K/run.log | tail -6 | cut -c1-250; lz port/gen/runs/sh16${T}K/run.log;; esac
case $S in *2*) waitfree
bash port/gen/run.sh sh16${T}2 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_RAWKEY=2 $L $C; echo s2 done
grep -a "gs-hw-vchk\]" port/gen/runs/sh16${T}2/run.log | tail -2; grep -aE "setchk" port/gen/runs/sh16${T}2/run.log | tail -2; lz port/gen/runs/sh16${T}2/run.log;; esac
case $S in *3*) waitfree; bash port/gen/tee.sh tee_sh16${T}3 $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64 $L; echo s3 done; lz port/gen/runs/tee_sh16${T}3/run.log;; esac
case $S in *5*) waitfree
bash port/gen/run.sh sh16${T}5 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 GOW_GPU_MESH_VCHK_AT=150 $L $C; echo s5 done
grep -a "gs-hw-vchk4\]" port/gen/runs/sh16${T}5/run.log | tail -2 | cut -c1-250;; esac
case $S in *6*) waitfree; bash port/gen/tee.sh tee_sh16${T}6 $M GOW_EE_PACE_STEPS=64 $L; echo s6 done;; esac
case $S in *7*) waitfree; bash port/gen/tee.sh tee_sh16${T}7 $M GOW_EE_PACE_STEPS=64 $L; echo s7 done;; esac
case $S in *P*) waitfree # perf: the worker's job time per run in the fight window (PC: indicative only)
bash port/gen/run.sh sh16${T}P 330 GOW_GPU_MESH=$M PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 GOW_VU1_LAZY=$LZ GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64 GOW_PERF_DIAG=1; echo sP done
python port/sh16/split.py port/gen/runs/sh16${T}P/run.log; lz port/gen/runs/sh16${T}P/run.log;; esac
case $S in *m*) waitfree; rm -rf port/pcsx2cmp/bin_sh16${T}; mkdir -p port/pcsx2cmp/bin_sh16${T}; cp "$BIN"/ps2EntryRunner.exe port/pcsx2cmp/bin_sh16${T}/
  GOW_VU1_LAZY=$LZ PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 bash port/pcsx2cmp/menucheck.sh bin_sh16${T}; echo sm done;; esac
echo ALL_DONE
