#!/bin/bash
# sw-cpu2ab (2026-12-25), level walk: STAY_CMD of sess_walk.sh group w. The operator drives the game with drive.sh
# (shots, stick holds) while this waits; ends on port/cpu2ab/walk.end (removed here), at WALK_MAX s (default 1140:
# sessions <= 20 min), on stop.req or when the game is no longer running (thermal stop). usage: walk_stay.sh <run dir>
S=$1
G2="/c/Users/lovas/Claude/God Of War II"; O="$G2/port/cpu2ab"; TID=0100D0D0600C0000
t0=$(date +%s); echo "$S" > "$O/walk.dir"
while [ $(( $(date +%s) - t0 )) -lt "${WALK_MAX:-1140}" ]; do
  [ -f "$O/walk.end" ] && { rm -f "$O/walk.end"; echo "$(date +%T) walk_stay: walk.end after $(( $(date +%s) - t0 )) s"; break; }
  [ -f "$O/stop.req" ] && { echo "$(date +%T) walk_stay: stop.req"; break; }
  if [ $(( ($(date +%s) - t0) % 60 )) -lt 5 ]; then
    t=$(bash "$G2/port/clk1/bot.sh" title 2>/dev/null | tr -d '\r\n ')
    [ "$t" = "$TID" ] || { echo "$(date +%T) walk_stay: game not running (title ${t:-none})"; break; }
  fi
  sleep 5
done
rm -f "$O/walk.dir"
