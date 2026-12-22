#!/bin/bash
# gow2-iopnat: coordinator order (2026-12-22): gow2-rz first. Start con1.sh only after a gow2-rz lock holder has come
# and gone (or after 3 h at most).
cd "$(dirname "$0")/../.."
L=port/switch/console.lock; seen=0; t=0
while [ $t -lt 10800 ]; do
  h=$(cat "$L" 2>/dev/null)
  case "$h" in gow2-rz*) seen=1 ;; *) [ $seen = 1 ] && break ;; esac
  sleep 5; t=$((t + 5))
done
echo "gate open at $(date '+%H:%M') (rz seen $seen)"
bash port/iopnat/con1.sh
