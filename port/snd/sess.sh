#!/bin/bash
# gow2-snd console session (handheld, FTP, runtime default clocks = no clock lines in env.txt; one lock hold for the
# whole session, SESS_TOKEN scheme of port/comb8/sess.sh). Coordinator queue 2026-12-23: gow2-pgo2 -> gow2-comb9 ->
# gow2-snd. Waits until a lock holder matching "comb9" has been seen and is gone, then until the lock has been free for
# FREE_S s (default 180). Hard limit MAXW s (default 36000 = 10 h) from the start: then it exits WITHOUT running.
#   s1: intro movie (Semo01, phase M) with GOW_CD_NATIVE=2 (check mode): [cd-native] check bad 0, movie audio stats
#   s2 / s3 / s4: Load from the menu on the RHOD50 / BOG80 / ZEUS10 start cards with GOW_CD_NATIVE=2
#   s5: 3 paired fight rounds update_snd1 with GOW_CD_NATIVE=1 (1b) vs update_comb8 (1c), alternating order
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
seen=0; gone=0; free0=-1; last=""
while :; do
  if [ "$(el)" -ge "${MAXW:-36000}" ]; then echo "$(date +%T) queue limit reached: exit without running"; exit 3; fi
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  case "$h" in *comb9*) seen=1 ;; esac
  if [ $seen = 1 ] && [ $gone = 0 ] && [[ "$h" != *comb9* ]]; then gone=1; echo "$(date +%T) comb9 gone"; fi
  if [ $gone = 1 ]; then
    if [ -z "$h" ]; then [ $free0 -lt 0 ] && free0=$(el); else free0=-1; fi
    if [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge "${FREE_S:-180}" ]; then echo "$(date +%T) lock free ${FREE_S:-180} s: go"; break; fi
  fi
  sleep 5
done
until lock_take "$L" "gow2-snd $(date '+%Y-%m-%d %H:%M') (session s1-s5)" >/dev/null; do sleep 5; done
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh" CLOCK_ENV=
C=$PWD/port/fullcheck/cards
U=${UPD:-update_snd1}
UPD=$U bash port/snd/runcon.sh s1 "M" GOW_CD_NATIVE=2
UPD=$U LOAD_STAY=60 MIG_SRC="$C/st_RHOD50.ps2" bash port/snd/runcon.sh s2 "3" GOW_CD_NATIVE=2
UPD=$U LOAD_STAY=60 MIG_SRC="$C/st_BOG80.ps2" bash port/snd/runcon.sh s3 "3" GOW_CD_NATIVE=2
UPD=$U LOAD_STAY=60 MIG_SRC="$C/st_ZEUS10.ps2" bash port/snd/runcon.sh s4 "3" GOW_CD_NATIVE=2
UPD=$U UPD2=${UPD2:-update_comb8} bash port/snd/runcon.sh s5 "1b 1c 1c 1b 1b 1c" GOW_CD_NATIVE=1
echo "session done $(date '+%H:%M')"
echo SESS_DONE
