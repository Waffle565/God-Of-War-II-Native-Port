#!/bin/bash
# gow2-iopnat console session (coordinator rule 2026-12-22: one lock per session): waits for the lock (5 s poll, after
# AFTER_AGENT's turn when set: its holder seen and gone), takes it once, runs con1's c4 then con2's d1 d2 d3 with
# port/iopnat/console_hw_sess.sh (no per-run take / release), releases it at the end (also on exit / TERM).
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
if [ -n "${AFTER_AGENT:-}" ]; then
  seen=0; t=0
  while [ $t -lt 10800 ]; do
    case "$(cat "$L" 2>/dev/null)" in "$AFTER_AGENT"*) seen=1 ;; *) [ $seen = 1 ] && break ;; esac
    sleep 5; t=$((t + 5))
  done
  echo "after $AFTER_AGENT: seen $seen at $(date '+%H:%M')"
fi
until lock_take "$L" "gow2-iopnat $(date '+%Y-%m-%d %H:%M') (session c4 d1 d2 d3)" >/dev/null; do sleep 5; done
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/iopnat/console_hw_sess.sh" CLOCK_ENV=
C=$PWD/port/fullcheck/cards
UPD=update_iopnat1 LOAD_STAY=120 MIG_SRC="$C/st_RHOD50.ps2" bash port/iopnat/runcon.sh c4 "3" "GOW_NATIVE_SMPD_7958=0"
echo CON1_DONE > port/iopnat/con1.done
UPD=update_iopnat2 LOAD_STAY=120 MIG_SRC="$C/st_RHOD50.ps2" bash port/iopnat/runcon.sh d1 "3 1b"
UPD=update_iopnat2 LOAD_STAY=120 MIG_SRC="$C/st_ZEUS10.ps2" bash port/iopnat/runcon.sh d2 "3"
UPD=update_iopnat2 bash port/iopnat/runcon.sh d3 "M"
echo CON2_DONE > port/iopnat/con2.done
echo "session done $(date '+%H:%M')"
