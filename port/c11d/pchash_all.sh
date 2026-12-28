#!/bin/bash
# c11d (2026-12-28): copy of port/comb11/pchash_all.sh: comb11d (exe port/c11d/bin) with NO flag env ("d0", must equal comb11 ON) and with all four =0 ("d00", the env turns them off).
# settings + GOW_GPU_IMGHASH=1 (image hash per present), all flags off / on (=1) / check (CULLSOA=2 + SETUP_STAGE=2 + the
# cuts). hash_bad 0 in every pass, chk bad 0, off-vs-on images identical (port/gpucut/imgcmp_con.py). RAM rule: holds the
# heavy build lock (no WSL / PC build meanwhile), waits while any ps2EntryRunner.exe is alive or free RAM < 6 GB.
cd "$(dirname "$0")/../.."
source port/hw/build_lock.sh; source port/comb11/pcgate.sh
build_lock_wait "c11d (PC replay check)" 14400 || exit 1
trap build_lock_release EXIT
SW="GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 GOW_GPU_IMGHASH=1"
CUTS="GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1"
for v in ${VARS:-"d0:" "d00:GOW_VU1_CULLSOA=0 GOW_GS_SETUP_STAGE=0 GOW_GPU_CUT_ATNEVER=0 GOW_GPU_CUT_KEYS=0"}; do
  t=${v%%:*}; e=${v#*:}
  while tasklist 2>/dev/null | grep -qi ps2EntryRunner; do sleep 20; done
  pc_gate
  ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r")
  [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
  echo "=== $t ($e) $(date +%T)"
  GSWB_CAP=con_spir38.gswb GSWB_REP_SECS=${SECS:-220} GSWB_TAG=_$t GSWB_REP_ENV="$SW $e" python -I -u port/c11d/pchash.py rep || { echo "STOP rc $?"; exit 1; }
done
echo PCHASH_DONE
