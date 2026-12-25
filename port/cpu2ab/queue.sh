#!/bin/bash
# sw-cpu2ab: holds 2.. one after another (each its own sess.sh = its own lock take / release, QGAP 60 s in between so a
# queued session can slip in); waits for hold 1 (hold1.out SESS_DONE) first; stops at the first hold that does not end in SESS_DONE.
cd "$(dirname "$0")/../.."
until grep -q SESS_DONE port/cpu2ab/hold1.out 2>/dev/null; do sleep 20; done
k=2
for h in "f17 CBAABC" "f10 ABCCBA" "f10 CBAABC" "r17 ABCCBA" "r17 CBAABC"; do
  [ -f port/cpu2ab/stop.req ] && { echo "stop.req before hold $k"; exit 0; }
  bash port/cpu2ab/sess.sh $h > port/cpu2ab/hold$k.out 2>&1
  grep -q SESS_DONE port/cpu2ab/hold$k.out || { echo "hold $k ($h) did not finish: stopping"; exit 1; }
  grep -q "skip\|INVALID" port/cpu2ab/hold$k.out && { echo "hold $k ($h) has a skip / invalid run: stopping for review"; exit 1; }
  echo "hold $k ($h) done $(date +%T)"; k=$((k + 1))
done
echo QUEUE_DONE
