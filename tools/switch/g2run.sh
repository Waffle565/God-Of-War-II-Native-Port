#!/bin/bash
# One GoW II console fight run (agent gow2-lev, docs/switch.md "Fight-lever console runs"): env.txt, launch with the
# test user, A every 9 s to the combat tutorial, bot attacks (Y / X / A), close, pull log.txt.
# usage: g2run.sh <out dir> <dir>/env.txt [A secs, 75] [fight secs, 150]
# run from the GoW1 repo root (tools/switch_lib.sh); env file = env.txt lines for sdmc:/switch/gow2/env.txt
set -u
OUT=$1; ENVF=$2; ASECS=${3:-75}; FSECS=${4:-150}
source tools/switch_lib.sh
exec > >(python -I "/c/Users/lovas/Claude/God Of War II/port/hw/redact_run.py") 2>&1  # privacy (gow2-iopn33): console address / FTP login never in the output
GAME_TID=0100D0D0600C0000
mkdir -p "$OUT"
sw_transfer >/dev/null; sw_ready "$OUT"
F put "$ENVF" switch/gow2 >/dev/null || { echo "env put failed"; exit 1; }
B pad pro >/dev/null
sw_launch "$OUT" || exit 1
t0=$(date +%s)
while [ $(( $(date +%s) - t0 )) -lt $ASECS ]; do B click A >/dev/null; sleep 9; done
B shot "$OUT/fight_start.jpg" >/dev/null
t0=$(date +%s); k=0
while [ $(( $(date +%s) - t0 )) -lt $FSECS ]; do
  k=$((k+1))
  case $((k % 6)) in 0) B click A >/dev/null ;; 1|3) B click Y >/dev/null ;; *) B click X >/dev/null ;; esac
  sleep 1
done
B shot "$OUT/fight_end.jpg" >/dev/null
sw_close "$OUT"
sleep 2
F get switch/gow2/log.txt "$OUT/log.txt" >/dev/null || echo "log not pulled"
ls -la "$OUT/log.txt"
