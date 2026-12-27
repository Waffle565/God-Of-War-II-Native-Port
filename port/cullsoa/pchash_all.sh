#!/bin/bash
# perf-cullsoa: PC check of GOW_VU1_CULLSOA on the bench: the console capture con_spir38 replayed K=3 with the Switch
# settings, flag off, on (=1) and check (=2: every SoA strip also run in full on copies, memory + pipe / registers compared;
# [cullsoa] / [stripsoa] lines). hash_bad 0 in every pass and chk bad 0 required. RAM rule: holds the heavy build lock (no
# WSL / PC build meanwhile) and waits while any ps2EntryRunner.exe is alive or free RAM < 6 GB.
cd "$(dirname "$0")/../.."
source port/hw/build_lock.sh
build_lock_wait "perf-cullsoa (PC replay check)" 14400 || exit 1
trap build_lock_release EXIT
SW="GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1"
for v in ${VARS:-"chk:GOW_VU1_CULLSOA=2" "off:" "on:GOW_VU1_CULLSOA=1"}; do
  t=${v%%:*}; e=${v#*:}
  while tasklist 2>/dev/null | grep -qi ps2EntryRunner; do sleep 20; done
  ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r")
  [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
  echo "=== $t ($e) $(date +%T)"
  GSWB_CAP=con_spir38.gswb GSWB_REP_SECS=200 GSWB_TAG=_$t GSWB_REP_ENV="$SW $e" python -I -u port/cullsoa/pchash.py rep || { echo "STOP rc $?"; exit 1; }
done
echo PCHASH_DONE
