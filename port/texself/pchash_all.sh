#!/bin/bash
# perf-texself (2026-12-28): copy of port/gpunext/pchash_all.sh (exe port/texself/$TS_BIN, default bin). VARS="tag:env;tag:env"
# Heavy build lock, PC gate, gradle wait, RAM >= 6 GB, below-normal priority (run it under start /belownormal).
cd "$(dirname "$0")/../.."
powershell -NoProfile -c "(Get-Process -Id $(cat /proc/$$/winpid)).PriorityClass = 'BelowNormal'" || true   # children inherit below-normal
source port/hw/build_lock.sh; source port/comb11/pcgate.sh ; source port/comb12/gradle_wait.sh
build_lock_wait "perf-texself (PC replay check)" 14400 || exit 1
trap build_lock_release EXIT
SW="GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 GOW_GPU_IMGHASH=1"
IFS=';' read -r -a ARMS <<< "${VARS:-off:;on:GOW_GPU_CUT_BARCHAIN=1}"   # arms separated by ;
for v in "${ARMS[@]}"; do
  t=${v%%:*}; e=${v#*:}
  while tasklist 2>/dev/null | grep -qi ps2EntryRunner; do sleep 20; done
  pc_gate; gradle_wait
  ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r")
  [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
  echo "=== $t ($e) $(date +%T)"
  GSWB_CAP=con_spir38.gswb GSWB_REP_SECS=${SECS:-220} GSWB_TAG=_$t GSWB_REP_ENV="$SW $e" python -I -u port/texself/pchash.py rep || { echo "STOP rc $?"; exit 1; }
done
echo PCHASH_DONE
