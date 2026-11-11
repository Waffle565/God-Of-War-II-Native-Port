#!/bin/bash
# Two-worker VU1 split analysis (docs/vu1.md "Two VU1 workers"): runs a replay harness with GOW_VU1N_REPLAY_PAR.
# usage (WSL): parsim.sh <harness> <prefix of tools/vu1/vifr2rec.py output> <group sizes, e.g. 1,8,128> [mix ...]
#   mix 0: worker registers + worker memory, 1: serial registers + worker memory, 2: worker registers + serial memory
#   extra variables pass through: GOW_VU1N_REPLAY_PAR_VIFIMG=1, _DIST=1, _QW=1, _PERSIST=<lo-hi,...>
h=$1; p=$2; ns=$3; shift 3
[ $# -eq 0 ] && set -- 0
for m in "$@"; do
  echo "mix=$m"
  GOW_VU1N_REPLAY_PAR_MASK="$p.mask" GOW_VU1N_REPLAY_PAR_MIX=$m GOW_VU1N_REPLAY_PAR_RESYNC=1 GOW_VU1N_REPLAY_PAR=$ns \
    "$h" "$p.rec" 2>&1 | grep -E "vu1n-par" | cut -c1-4000
done
