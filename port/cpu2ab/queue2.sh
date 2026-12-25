#!/bin/bash
# sw-cpu2ab: re-planned queue (coordinator 2026-12-25, fair on 14 Jan first): 1785 complete (Rhodes r17, two holds), then
# 1020 cut to the fight C vs B only, 4 pairs in one hold (B C C B C B B C), no extension; B vs A and Rhodes at 1020 skipped.
# Waits for the old queue (queue.sh, stopped by stop.req after hold 3's first run r13) to end, then removes stop.req.
cd "$(dirname "$0")/../.."
until grep -q -E "stopping|stop.req|QUEUE_DONE" port/cpu2ab/queue.out 2>/dev/null; do sleep 20; done
until grep -q SESS_DONE port/cpu2ab/hold3.out 2>/dev/null; do sleep 20; done
rm -f port/cpu2ab/stop.req
k=4
for h in "r17 ABCCBA" "r17 CBAABC" "f10 BCCBCBBC"; do
  [ -f port/cpu2ab/stop.req ] && { echo "stop.req before hold $k"; exit 0; }
  bash port/cpu2ab/sess.sh $h > port/cpu2ab/hold$k.out 2>&1
  grep -q SESS_DONE port/cpu2ab/hold$k.out || { echo "hold $k ($h) did not finish: stopping"; exit 1; }
  grep -q "skip\|INVALID" port/cpu2ab/hold$k.out && { echo "hold $k ($h) has a skip / invalid run: stopping for review"; exit 1; }
  echo "hold $k ($h) done $(date +%T)"; k=$((k + 1))
done
echo QUEUE_DONE
