#!/bin/bash
# perf-comb11: PC check of the combined branch on the bench: the console capture con_spir38 replayed K=3 with the Switch
# settings + GOW_GPU_IMGHASH=1 (image hash per present), all flags off / on (=1) / check (CULLSOA=2 + SETUP_STAGE=2 + the
# cuts). hash_bad 0 in every pass, chk bad 0, off-vs-on images identical (port/gpucut/imgcmp_con.py). RAM rule: holds the
# heavy build lock (no WSL / PC build meanwhile), waits while any ps2EntryRunner.exe is alive or free RAM < 6 GB.
cd "$(dirname "$0")/../.."
source port/hw/build_lock.sh
build_lock_wait "perf-comb11 (PC replay check)" 14400 || exit 1
trap build_lock_release EXIT
SW="GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 GOW_GPU_IMGHASH=1"
CUTS="GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1"
for v in ${VARS:-"off:" "on:GOW_VU1_CULLSOA=1 GOW_GS_SETUP_STAGE=1 $CUTS" "chk:GOW_VU1_CULLSOA=2 GOW_GS_SETUP_STAGE=2 $CUTS"}; do
  t=${v%%:*}; e=${v#*:}
  while tasklist 2>/dev/null | grep -qi ps2EntryRunner; do sleep 20; done
  while tasklist 2>/dev/null | grep -qi BeamNG; do echo "BeamNG running $(date +%T): wait"; sleep 600; done
  ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r")
  [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
  echo "=== $t ($e) $(date +%T)"
  GSWB_CAP=con_spir38.gswb GSWB_REP_SECS=${SECS:-220} GSWB_TAG=_$t GSWB_REP_ENV="$SW $e" python -I -u port/comb11/pchash.py rep || { echo "STOP rc $?"; exit 1; }
done
echo PCHASH_DONE
