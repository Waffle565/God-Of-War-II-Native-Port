#!/bin/bash
# gow2-pgo console session 4: two more instrumented fights (update_pgogen2, 1x, dumps 150 / 300 s) with the fixed counter
# pull (session 1's old pull lost 9 of 68 files in M and more in its fights). Starts after con1.sh; waits for the lock.
cd "$(dirname "$0")/../.."
until grep -q CON1_DONE port/pgo/con1.out 2>/dev/null; do sleep 30; done
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 28800 ]; do sleep 5; t=$((t + 5)); done; sleep 2; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_pgogen2} bash port/pgo/runcon.sh "$@"; grep -q "console locked" "port/pgo/$1.log" || return 0; done; }
run p4 "1x 1x" "" "GOW_PGO_DUMP_AT=150,300"
echo CON4_DONE
