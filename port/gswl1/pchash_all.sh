#!/bin/bash
# perf-gswl1: PC check of lot 1a / 1b on the bench: the console capture replayed K=3 with the Switch settings, flags off,
# on (=1, the shipping form) and in check mode (=2: [gs-lot1-ring] / [gs-setstage-chk] word compares). hash_bad 0 required.
cd "$(dirname "$0")/../.."
SW="GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1"
for v in "off:" "on:GOW_GS_SETUP_STAGE=1 GOW_GS_LOT1_RING=1" "chk:GOW_GS_SETUP_STAGE=2 GOW_GS_LOT1_RING=2"; do
  t=${v%%:*}; e=${v#*:}
  echo "=== $t ($e) $(date +%T)"
  GSWB_CAP=con_spir38.gswb GSWB_REP_SECS=200 GSWB_TAG=_$t GSWB_REP_ENV="$SW $e" python -I -u port/gswl1/pchash.py rep || { echo "STOP rc $?"; exit 1; }
done
echo PCHASH_DONE
