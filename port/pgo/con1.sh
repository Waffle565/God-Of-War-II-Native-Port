#!/bin/bash
# gow2-pgo console session 1 (handheld, max clocks via console_hw's env.txt): the instrumented package update_pgogen
# (PS2X_PGO=GEN) collects the runtime's profile: p1 = M (menu + intro movie) + two fights (1x), p2 = Load on the RHOD50
# start card + stay 120 s, p3 = Load on BOG80 + stay 120 s. GOW_PGO_DUMP_AT per phase ends >= 15 s before the script's
# close (run lengths from comb4's logs: M ~190 s, fight ~330 s, Load+stay ~215 s). Each run's .gcda -> <run>/pgo.
# Waits for a free console lock; retries when another session took it first.
cd "$(dirname "$0")/../.."
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; sleep 20; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_pgogen2} bash port/pgo/runcon.sh "$@"; grep -q "console locked" "port/pgo/$1.log" || return 0; done; }
run p1 "M 1x 1x" "GOW_PGO_DUMP_AT=80,165" "GOW_PGO_DUMP_AT=150,300"
LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_RHOD50.ps2" run p2 "3" "GOW_PGO_DUMP_AT=100,190"
LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_BOG80.ps2" run p3 "3" "GOW_PGO_DUMP_AT=100,190"
echo CON1_DONE
