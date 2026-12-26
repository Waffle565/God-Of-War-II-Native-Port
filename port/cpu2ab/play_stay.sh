#!/bin/bash
# fair-series (2026-12-26): STAY_CMD for sess_walk_w.sh (arm X = GOW_PAD_P1_ONLY=1, so the bot's left stick walks
# Kratos): visitor-style play for PLAY_SECS s (default 240): left-stick holds in turning directions (python-timed),
# X / Y attacks, now and then a right-stick roll and A (tutorial pages); the title is checked before every press, a
# shot every ~30 s; 4 identical shots in a row are logged as "SAME SHOTS" (a frozen picture or a still menu; the log's
# fps lines decide hang vs pause). Ends at PLAY_SECS, on port/cpu2ab/stop.req or when the game no longer runs.
# usage: play_stay.sh <run dir>
S=$1
G2="/c/Users/lovas/Claude/God Of War II"; O="$G2/port/cpu2ab"; TID=0100D0D0600C0000
Bt() { bash "$G2/port/clk1/bot.sh" "$@" 2>/dev/null; }
sl() { python -c "import time,sys; time.sleep(float(sys.argv[1]))" "$1"; }
running() { [ "$(Bt title | tr -d '\r\n ')" = "$TID" ]; }
stick() { Bt cmd setStick "$1" "$2" "$3" >/dev/null; sl "$4"; Bt cmd setStick "$1" 0 0 >/dev/null; }
mkdir -p "$S/play"; t0=$(date +%s); last=0; prev=""; same=0; n=0
DIRS=("0 32767" "32767 0" "0 -32767" "-32767 0" "23000 23000" "-23000 23000" "23000 -23000" "-23000 -23000")
while [ $(( $(date +%s) - t0 )) -lt "${PLAY_SECS:-240}" ]; do
  [ -f "$O/stop.req" ] && { echo "$(date +%T) play_stay: stop.req"; break; }
  running || { echo "$(date +%T) play_stay: game not running after $(( $(date +%s) - t0 )) s"; Bt shot "$S/play/end.jpg" >/dev/null; break; }
  n=$((n + 1)); d=${DIRS[$(( (n * 3) % 8 ))]}
  stick LEFT $d 1.5
  running || continue; Bt click Y >/dev/null; sl 0.4; Bt click Y >/dev/null; sl 0.4; Bt click X >/dev/null; sl 0.6
  [ $((n % 5)) = 0 ] && { running && stick RIGHT ${DIRS[$((n % 4))]} 0.6; }
  [ $((n % 7)) = 0 ] && { running && Bt click A >/dev/null; sl 0.5; }
  if [ $(( $(date +%s) - last )) -ge 30 ]; then
    last=$(date +%s); f="$S/play/p_$(printf '%04d' $(( last - t0 ))).jpg"; Bt shot "$f" >/dev/null
    if [ -n "$prev" ] && [ -s "$f" ] && python -c "
import sys
from PIL import Image, ImageChops, ImageStat
a, b = (Image.open(p).convert('L').resize((160, 90)) for p in sys.argv[1:3])
sys.exit(0 if ImageStat.Stat(ImageChops.difference(a, b)).mean[0] < 1.0 else 1)" "$prev" "$f"; then same=$((same + 1)); else same=0; fi
    prev=$f; [ $same -ge 3 ] && echo "$(date +%T) play_stay: SAME SHOTS x4 ($f)"
  fi
done
echo "$(date +%T) play_stay: end after $(( $(date +%s) - t0 )) s, $n rounds"
