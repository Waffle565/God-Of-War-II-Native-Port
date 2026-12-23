#!/bin/bash
# gow2-rz console session (coordinator rule 2026-12-22: one lock per session, <= ~1.5 h): waits for the lock (5 s poll;
# with AFTER_AGENT set, until that agent's holder has been seen and gone, at most AFTER_MAX s), takes it once, runs the
# session's runs with port/rz/console_hw_sess.sh (no per-run take / release), releases it at the end (also on TERM).
# usage: S=<1|2|3> [AFTER_AGENT=gow2-pgo] bash port/rz/sess.sh
#   S=1: q1 (check 1b native vs emulated + 1x A/A control) + p1a = max-clock fps pairs NATRZ=0/1, 2 rounds
#   S=2: p1c = max-clock round 3 + p2a = GPU 307.2 MHz pairs, 2 rounds
#   S=3: [p1d = max-clock tie-break phases PH3MAX] + p2c = GPU 307.2 MHz round 3 (+ PH3 tie-break phases if set)
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
if [ -n "${AFTER_AGENT:-}" ]; then
  seen=0; t=0
  while [ $t -lt ${AFTER_MAX:-14400} ]; do
    # released = not held by AFTER_AGENT for AFTER_GAP s in a row (its sessions may be several takes with short gaps)
    case "$(cat "$L" 2>/dev/null)" in "$AFTER_AGENT"*) seen=1; last=$t ;; *) [ $seen = 1 ] && [ $((t - last)) -ge ${AFTER_GAP:-180} ] && break ;; esac
    sleep 5; t=$((t + 5))
  done
  echo "after $AFTER_AGENT: seen $seen at $(date '+%H:%M')"
fi
until lock_take "$L" "gow2-rz $(date '+%Y-%m-%d %H:%M') (session S$S)" >/dev/null; do sleep ${POLL:-5}; done
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
echo "session S$S lock taken $(date '+%H:%M')"
unset CLOCK_ENV
export CONSOLE_HW="$PWD/port/rz/console_hw_sess.sh" UPD=${UPD:-update_rz5}
run() { for try in 1 2; do bash port/rz/runcon.sh "$@"; grep -q "game did not start" "port/rz/$1.log" || return 0; mv "port/rz/$1.log" "port/rz/$1_fail$try.log"; done; }
N0="GOW_GPU_MESH_NATRZ=0"; N1="GOW_GPU_MESH_NATRZ=1"; CHK="GOW_GPU_MESH_RZCHK=1"
LOW="GOW_EMC_MHZ=max GOW_GPU_MHZ=307.2"
case "$S" in
  1) run q1 "1b 1x" "$CHK" "$CHK GOW_GPU_MESH_RZCHK_AA=1"; echo "q1 done $(date '+%H:%M')"
     run p1a "1b 1x 1x 1b" "$N0" "$N1" ;;
  2) run p1c "1b 1x" "$N0" "$N1"; echo "p1c done $(date '+%H:%M')"
     export CLOCK_ENV="$LOW"; run p2a "1b 1x 1x 1b" "$N0" "$N1" ;;
  3) [ -n "${PH3MAX:-}" ] && { run p1d "$PH3MAX" "$N0" "$N1"; echo "p1d done $(date '+%H:%M')"; }
     export CLOCK_ENV="$LOW"; run p2c "1b 1x${PH3:+ $PH3}" "$N0" "$N1" ;;
esac
echo "session S$S done $(date '+%H:%M')"
