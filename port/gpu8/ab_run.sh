#!/bin/bash
# gow2-gpu8: console A/B mesh off (1b) / on (1x) on one build, waits for the console lock first.
# usage: ab_run.sh <update> <out dir> [phases]
G2="/c/Users/lovas/Claude/God Of War II"
while [ -f "$G2/port/switch/console.lock" ]; do sleep 30; done
cd "/c/Users/lovas/Claude/God Of War" || exit 1
AGENT=gow2-gpu8 CARD_SRC="$G2/port/hw/con1/hw_test.mcd" MIG_SRC="$G2/port/hw/con1/hw_mig.mcd" \
  EXTRA_ENV="${XE1:-GOW_DK_GPU_TIME=1}" EXTRA_ENV2="${XE2:-GOW_GPU_MESH=1 GOW_DK_GPU_TIME=1}" EXTRA_ENV3="${XE3:-}" \
  bash "$G2/port/gpu7/console_hw.sh" "$1" "$2" "${3:-1b 1x 1x 1b}"
echo AB_DONE rc=$?
