#!/bin/bash
# gow2-pgo console session 3 (handheld, max clocks = the default's): fps / thread loads of the PGO build (1b =
# update_pgouse, PS2X_PGO=USE) against the same branch without PGO (1c = UPD2 update_comb7, = gow2-comb4 e0079f4, the
# PGO build's base) and the installed default (Pb), 3 rounds each in alternating order. gssum per run. Then 1y = the PGO
# build under GOW_VU1PKT_KCHECK=1 (typed kernels vs their oracle, both PGO-compiled) and R = GOW_VU1N_REPLAY of
# port/vu1rec/rec_g3.rec (fights, exact-engine hashes) on the PGO build.
# Starts after con2.sh; waits for a free console lock.
cd "$(dirname "$0")/../.."
[ "${WAIT_CON2:-1}" = 1 ] && until grep -q CON2_DONE port/pgo/con2.out 2>/dev/null; do sleep 30; done
bash port/pgo/queue_wait.sh || exit 1
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 28800 ]; do sleep 5; t=$((t + 5)); done; sleep 2; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_pgouse} UPD2=${UPD2:-update_comb7} bash port/pgo/runcon.sh "$@"; grep -q "console locked" "port/pgo/$1.log" || return 0; done; }
REC_SRC="/d/Claude Archive/GoW-Archive/gow2/port/vu1rec/rec_g3.rec" run m1 "${P3:-1b 1c Pb Pb 1c 1b 1b Pb 1c 1y R}" "" "" "GOW_VU1PKT_KCHECK=1"
echo CON3_DONE
