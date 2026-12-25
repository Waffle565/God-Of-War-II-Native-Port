#!/bin/bash
# sw-cpu2ab (2026-12-25), death_loop2 = death_loop.sh + a title check before every A (thermal-stop runs: no A on the HOME menu). During a long r17 stay (console_hw_ab.sh presses only X / Y), press A when the newest two stay
# shots are the "you died" screen (death_watch.py), so play goes on from the last checkpoint. Runs inside the session
# that holds the console lock; stops when <session out> shows "run time". usage: death_loop.sh <run dir> <session out>
cd "$(dirname "$0")/../.."
n=0; last=""
while ! grep -q "^run time" "$2" 2>/dev/null; do
  f=$(ls -t "$1"/stay_*.jpg 2>/dev/null | head -1)
  if [ -n "$f" ] && [ "$f" != "$last" ]; then
    last=$f
    if python port/cpu2ab/death_watch.py "$f" >/dev/null 2>&1; then n=$((n + 1)); else n=0; fi
    if [ $n -ge 2 ]; then
      t=$(bash port/clk1/bot.sh title 2>/dev/null | tr -d "\r\n "); [ "$t" = 0100D0D0600C0000 ] || { echo "$(date +%T) game not running: death_loop2 end"; exit 0; }; echo "$(date +%T) death screen ($(basename "$f")): A"; bash port/clk1/bot.sh click A >/dev/null 2>&1; n=0; sleep 30
    fi
  fi
  sleep 5
done
echo "$(date +%T) death_loop end"
