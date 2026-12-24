#!/bin/bash
# sw-clk1 helper: wait up to 170 s for the newest hold*.out to grow a "run r" / SESS / stop line, print the new lines' summary
cd "$(dirname "$0")"
f=$(ls -t hold*.out | head -1); c=$(grep -c -E "^[0-9:]+ run r|SESS_DONE|stopping|skip" "$f")
for i in $(seq 1 34); do sleep 5; [ "$(grep -c -E "^[0-9:]+ run r|SESS_DONE|stopping|skip" "$f")" != "$c" ] && break; done
echo "== $f $(date +%T)"; tail -n 14 "$f" | grep -E "run r|fps|LOADCHK|ACCEPT|RESTORE|stopping|SESS|skip|clocks \(Hz" | cut -c1-230
