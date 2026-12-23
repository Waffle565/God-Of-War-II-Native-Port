#!/bin/bash
# gow2-wprof console session (handheld, FTP, runtime default clocks = max: CPU 1785 / EMC 1600 / GPU 460.8; no clock
# lines in env.txt). Test build update_comb9 (5cd0ba7e); the default is put back (CURRENT_DEFAULT re-read, md5 read back)
# by port/comb8/console_hw_c8.sh. One lock hold (SESS_TOKEN scheme of port/comb9/sess.sh); started only after the
# coordinator's go, takes the lock after gow2-pgo2's hold (queue below).
#   w1: fight phases 1x 1y 1x = sampler 1000 Hz on GSWorker only, sampler thread on core 3 (idle core: less disturbance
#       than the default core 0 = GS thread) | GOW_GSW_FINE=1 split counters | sampler again (repeatability, samples)
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
# coordinator 2026-12-23: after gow2-snd, then gow2-pgo2 m3 (lock token "gow2-pgo ..."): wait until a holder matching
# QAFTER (default "pgo") was seen and is gone and the lock then stayed free QGAP s (default 180) in a row; MAXW s
# (default 36000 = 10 h) without that -> exit, not run (waiter of port/comb9/sess.sh)
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
seen=0; gone=-1; free0=-1; last=""
while :; do
  [ "$(el)" -ge "${MAXW:-36000}" ] && { echo "$(date +%T) QUEUE TIMEOUT after $(el) s: not started"; exit 1; }
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  [[ "$h" =~ ${QAFTER:-pgo} ]] && { seen=1; gone=-1; }
  if [ $seen = 1 ] && [ $gone -lt 0 ] && ! [[ "$h" =~ ${QAFTER:-pgo} ]]; then gone=$(el); echo "$(date +%T) ${QAFTER:-pgo} gone"; fi
  if [ -z "$h" ]; then [ $free0 -lt 0 ] && free0=$(el); else free0=-1; fi
  if [ $gone -ge 0 ] && [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge "${QGAP:-180}" ]; then echo "$(date +%T) lock free ${QGAP:-180} s after ${QAFTER:-pgo}: go"; break; fi
  sleep 5
done
lock_take "$L" "gow2-wprof $(date '+%Y-%m-%d %H:%M') (session w1)" >/dev/null || { echo "lock taken by someone else"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh" CLOCK_ENV=
S="GOW_PC_SAMPLE=1000 GOW_PC_SAMPLE_THREADS=GSWorker GOW_PC_SAMPLE_CORE=3"
UPD=update_comb9 bash port/wprof/runcon.sh w1 "1x 1y 1x" "" "$S" "GOW_GSW_FINE=1"
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
