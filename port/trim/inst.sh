#!/bin/bash
# gow2-trim2: install run of a new console default (as gow2-comb9's port/comb9/i1): one lock hold (SESS_TOKEN), console
# script port/comb10/console_hw_c10.sh, runtime default clocks, handheld; phase 3 = Load from the menu on hw_mig.mcd,
# LOAD_STAY 60 s (ACCEPT + LOADCHK); the script's restore re-reads CURRENT_DEFAULT (must already name UPD), installs it and
# reads its md5 back. Montage: port/trim/<out>_montage.jpg (port/comb8/grid.py).
# usage: UPD=update_comb10 bash port/trim/inst.sh <out name, default i1>
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
O=${1:-i1}; U=${UPD:?UPD}
[ "$(grep '^CURRENT_DEFAULT:' docs/status.md | sed 's/^CURRENT_DEFAULT: *//; s/ .*//')" = "$U" ] || { echo "CURRENT_DEFAULT is not $U"; exit 1; }
t0=$(date +%s)
while [ -s "$L" ]; do [ $(( $(date +%s) - t0 )) -ge "${MAXW:-3600}" ] && { echo "lock busy: $(cut -d' ' -f1 "$L")"; exit 1; }; sleep 10; done
lock_take "$L" "gow2-trim2 $(date '+%Y-%m-%d %H:%M') (default install $U)" >/dev/null || { echo "lock taken by someone else"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
echo "lock taken $(date +%T)"
export CONSOLE_HW="$PWD/port/comb10/console_hw_c10.sh" CLOCK_ENV=
UPD=$U LOAD_STAY=60 bash port/trim/runcon.sh "$O" "3"
python port/comb8/grid.py "port/trim/${O}_montage.jpg" "port/trim/$O/run3" 5 320 && echo "montage port/trim/${O}_montage.jpg"
echo "done $(date +%T)"; echo INST_DONE
