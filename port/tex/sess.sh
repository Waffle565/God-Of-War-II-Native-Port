#!/bin/bash
# gow2-tex console session (one lock per session, coordinator rule 2026-12-22): waits until the AFTER_AGENT holder (default
# gow2-rz: matches gow2-rz2 too) has been seen and gone, or WAIT_MAX s (default 4 h), then takes the lock once (5 s poll) and runs, with
# port/tex/console_hw_sess.sh (max clocks = the package's own, CLOCK_ENV unset -> its max lines):
#   t1  check: 1b = GOW_GS_TEXBK=2 (old path + verification, [gs-texbk] check counters); PH1="1b 1x" adds 1x = TEXBK=1
#   t2  fps: same package, 1b = GOW_GS_TEXBK=0 (old path) vs 1x = GOW_GS_TEXBK=1, PH (default 3 rounds alternating)
#   t3  tie-break (STEPS="t3"): 2 more rounds (PH3)
# releases it at the end (also on exit / TERM).
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
AFTER_AGENT=${AFTER_AGENT-gow2-rz}
if [ -n "$AFTER_AGENT" ]; then
  seen=0; t=0; q=0
  while [ $t -lt ${WAIT_MAX:-14400} ]; do
    # (gone = not its token for QUIET s in a row: per-run lockers leave seconds-long gaps between their runs)
    case "$(cat "$L" 2>/dev/null)" in "$AFTER_AGENT"*) seen=1; q=0 ;; *) [ $seen = 1 ] && q=$((q + 5)) && [ $q -ge ${QUIET:-180} ] && break ;; esac
    sleep 5; t=$((t + 5))
  done
  echo "after $AFTER_AGENT: seen $seen at $(date '+%H:%M')"
fi
until lock_take "$L" "gow2-tex $(date '+%Y-%m-%d %H:%M') (session ${STEPS:-t1 t2})" >/dev/null; do sleep 5; done
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/tex/console_hw_sess.sh"
U=${UPD:-update_tex1}
for s in ${STEPS:-t1 t2}; do
  case $s in
  t1) UPD=$U bash port/tex/runcon.sh ${PFX:-}t1 "${PH1:-1b}" "GOW_GS_TEXBK=2" "GOW_GS_TEXBK=1" ;;
  t2) UPD=$U bash port/tex/runcon.sh ${PFX:-}t2 "${PH:-1b 1x 1x 1b 1b 1x}" "GOW_GS_TEXBK=0" "GOW_GS_TEXBK=1" ;;
  t3) UPD=$U bash port/tex/runcon.sh ${PFX:-}t3 "${PH3:-1x 1b 1b 1x}" "GOW_GS_TEXBK=0" "GOW_GS_TEXBK=1" ;;
  esac
  echo "$s done $(date '+%H:%M')"
done
echo "session done $(date '+%H:%M')"
