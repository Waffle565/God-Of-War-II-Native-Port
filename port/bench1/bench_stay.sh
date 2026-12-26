#!/bin/bash
# perf-bench (2026-12-27): STAY_CMD for the repeatability bench (docs/performance.md "Repeatability bench"), used by
# port/cpu2ab/sess_walk_w.sh group w with WARP_SEQ: BENCH_KEYS=block (default) holds L (= L1, block) for the whole
# stay, so Kratos kills nothing and the crowd that spawns after the warp stays the same size; BENCH_KEYS=none presses
# nothing. Title checked every 10 s, a shot every 30 s; L released at the end and on exit. Ends after PLAY_SECS s
# (default 230), on port/cpu2ab/stop.req, or when the game no longer runs (the user took the console: stop, leave it).
# usage: bench_stay.sh <run dir>
S=$1
G2="/c/Users/lovas/Claude/God Of War II"; O="$G2/port/cpu2ab"; TID=0100D0D0600C0000
Bt() { bash "$G2/port/clk1/bot.sh" "$@" 2>/dev/null; }
running() { [ "$(Bt title | tr -d '\r\n ')" = "$TID" ]; }
mkdir -p "$S/bench"; t0=$(date +%s); last=-30
KEYS=${BENCH_KEYS:-block}
[ "$KEYS" = block ] && { trap 'Bt cmd release L >/dev/null' EXIT; Bt cmd press L >/dev/null; }
echo "$(date +%T) bench_stay: keys $KEYS, $((${PLAY_SECS:-230})) s"
while [ $(( $(date +%s) - t0 )) -lt "${PLAY_SECS:-230}" ]; do
  [ -f "$O/stop.req" ] && { echo "$(date +%T) bench_stay: stop.req"; break; }
  running || { echo "$(date +%T) bench_stay: game not running after $(( $(date +%s) - t0 )) s"; break; }
  el=$(( $(date +%s) - t0 ))
  [ $(( el - last )) -ge 30 ] && { last=$el; Bt shot "$S/bench/b_$(printf '%04d' $el).jpg" >/dev/null; }
  sleep 10
done
echo "$(date +%T) bench_stay: end after $(( $(date +%s) - t0 )) s"
