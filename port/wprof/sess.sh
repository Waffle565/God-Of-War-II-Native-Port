#!/bin/bash
# gow2-wprof console session (handheld, FTP, runtime default clocks = max: CPU 1785 / EMC 1600 / GPU 460.8; no clock
# lines in env.txt). Test build update_comb9 (5cd0ba7e); the default is put back (CURRENT_DEFAULT re-read, md5 read back)
# by port/comb8/console_hw_c8.sh. One lock hold (SESS_TOKEN scheme of port/comb9/sess.sh); started only after the
# coordinator's go, takes the lock only when it is free.
#   w1: fight phases 1x 1y 1x = sampler 1000 Hz on GSWorker only, sampler thread on core 3 (idle core: less disturbance
#       than the default core 0 = GS thread) | GOW_GSW_FINE=1 split counters | sampler again (repeatability, samples)
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
t=0; while [ -f "$L" ] && [ $t -lt "${MAXW:-3600}" ]; do sleep 5; t=$((t + 5)); done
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
