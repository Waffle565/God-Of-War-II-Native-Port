#!/bin/bash
# sw-inst (2026-12-25): install run of the console default update_irxfix (as port/trim/inst.sh for update_comb10).
# Waits while the console lock is held or a title is running without a lock (the user playing), then one lock hold
# (SESS_TOKEN), console script port/comb10/console_hw_c10.sh, runtime default clocks (CLOCK_ENV= : no clock lines,
# 1785 / 460.8 / 1600), handheld: phase 1b (New Game, pad-script save, fight: ACCEPT) then phase 3 (Load on a copy of
# the fullcheck card st_RHOD50: ACCEPT + LOADCHK). The console script's restore re-reads CURRENT_DEFAULT (must already
# name UPD), installs it and reads its md5 back; the SD ends with logs / users / lang + the default (no env.txt).
# usage: UPD=update_irxfix bash port/irxdef/inst.sh [out name, default i1]
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
O=${1:-i1}; U=${UPD:?UPD}
[ "$(grep '^CURRENT_DEFAULT:' docs/status.md | sed 's/^CURRENT_DEFAULT: *//; s/ .*//')" = "$U" ] || { echo "CURRENT_DEFAULT is not $U"; exit 1; }
t0=$(date +%s)
while :; do
  [ $(( $(date +%s) - t0 )) -ge "${MAXW:-10800}" ] && { echo "$(date +%T) console busy too long: not started"; exit 1; }
  if [ -s "$L" ]; then echo "$(date +%T) lock held: $(cut -d' ' -f1 "$L")"; sleep 60; continue; fi
  ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) break ;; esac
  echo "$(date +%T) title $ti running without a lock (user activity): waiting"; sleep 120
done
lock_take "$L" "sw-inst $(date '+%Y-%m-%d %H:%M') (default install $U)" >/dev/null || { echo "lock taken by someone else"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
echo "lock taken $(date +%T)"
export CONSOLE_HW="$PWD/port/comb10/console_hw_c10.sh" CLOCK_ENV=
UPD=$U LOAD_STAY=60 MIG_SRC="$PWD/port/fullcheck/cards/st_RHOD50.ps2" bash port/irxdef/runcon.sh "$O" "1b 3"
grep -E "^(installed|ACCEPT|LOADCHK|readback|restor|DEFAULT|exit)" "port/irxdef/$O.log"
for r in run1b run3; do [ -d "port/irxdef/$O/$r" ] && python port/comb8/grid.py "port/irxdef/${O}_${r}_montage.jpg" "port/irxdef/$O/$r" 5 320; done
cat "port/irxdef/$O/final_ls.txt" 2>/dev/null
echo "done $(date +%T)"; echo INST_DONE
