#!/bin/bash
# gow2-shuf console session (handheld, FTP; one lock hold per session, SESS_TOKEN scheme of port/comb9/sess.sh; console
# script port/comb8/console_hw_c8.sh unchanged). Started only after the coordinator's go (no queue wait here: the lock
# must be free, else exit). update_shuf1 has GOW_GS_SHUFNAT off by default: env.txt turns it on.
#   S=1 (~80 min): g1 = GPU spans, same package: 1x GOW_GS_SHUFNAT=1 / 1y GOW_GS_SHUFNAT=0, both GOW_DK_GPU_TIME=1, max
#        clocks; f1 = 3 interleaved fight pairs update_shuf1 (SHUFNAT=1, 1b) vs update_comb9 (1c), max clocks (ABBAAB)
#   S=2 (~45 min): f2 = 2 pairs at GOW_GPU_MHZ=307.2 (EMC max), 1b 1c 1c 1b; g2 = one span run 1x (SHUFNAT=1, 307.2)
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
[ -f "$L" ] && { echo "console locked: $(cut -d' ' -f1 "$L")"; exit 1; }
lock_take "$L" "gow2-shuf $(date '+%Y-%m-%d %H:%M') (session S=${S:?S})" >/dev/null || { echo "lock take failed"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s)
echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh"
SP="GOW_DK_GPU_TIME=1 GOW_PERF_DIAG=1"
if [ "$S" = 1 ]; then
  UPD=update_shuf1 bash port/shuf/runcon.sh g1 "1x 1y" "" "GOW_GS_SHUFNAT=1 $SP" "GOW_GS_SHUFNAT=0 $SP"
  UPD=update_shuf1 UPD2=update_comb9 bash port/shuf/runcon.sh f1 "1b 1c 1c 1b 1b 1c" "GOW_GS_SHUFNAT=1"
else
  export CLOCK_ENV="GOW_EMC_MHZ=max GOW_GPU_MHZ=307.2"
  UPD=update_shuf1 UPD2=update_comb9 bash port/shuf/runcon.sh f2 "1b 1c 1c 1b" "GOW_GS_SHUFNAT=1"
  UPD=update_shuf1 bash port/shuf/runcon.sh g2 "1x" "" "GOW_GS_SHUFNAT=1 $SP"
fi
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
