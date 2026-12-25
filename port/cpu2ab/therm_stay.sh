#!/bin/bash
# sw-cpu2ab (2026-12-25), thermal-stop test: STAY_CMD of sess_walk.sh group t. While GoW II runs: X / Y presses
# (attacks), a shot every ~30 s; the title is checked before every press, so no key reaches the HOME menu once the game
# ended itself (update_irxpwr2's thermal stop). Ends when the title is gone, at THERM_MAX s (default 1200) or on
# port/cpu2ab/stop.req. usage: therm_stay.sh <run dir>
S=$1
G2="/c/Users/lovas/Claude/God Of War II"; O="$G2/port/cpu2ab"; TID=0100D0D0600C0000
Bt() { bash "$G2/port/clk1/bot.sh" "$@" 2>/dev/null; }
t0=$(date +%s); k=0
while [ $(( $(date +%s) - t0 )) -lt "${THERM_MAX:-1200}" ]; do
  [ -f "$O/stop.req" ] && { echo "$(date +%T) therm_stay: stop.req"; exit 0; }
  t=$(Bt title | tr -d '\r\n ')
  if [ "$t" != "$TID" ]; then echo "$(date +%T) therm_stay: game ended by itself after $(( $(date +%s) - t0 )) s of stay (title ${t:-none})"; Bt shot "$S/therm_end.jpg" >/dev/null; exit 0; fi
  Bt click X >/dev/null; sleep 4
  t=$(Bt title | tr -d '\r\n '); [ "$t" = "$TID" ] || continue
  Bt click Y >/dev/null; sleep 4
  k=$((k + 1)); [ $((k % 4)) = 0 ] && Bt shot "$S/stay_$k.jpg" >/dev/null
done
echo "$(date +%T) therm_stay: THERM_MAX reached, the game still runs (no thermal stop)"
