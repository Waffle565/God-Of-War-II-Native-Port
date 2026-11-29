#!/usr/bin/env bash
# gow2-ram sequence 4 (bin_ram2): fight tees with and without RAWCPU (port/cmp/tee.sh, as port/fullcheck/fxverify.sh),
# then the fullcheck quick set and the four former movie HANG items. state.json is backed up first; the quick results
# are copied to port/ram/quick_state.json and state.json restored with only the four movie items updated.
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
take() { local t0=$(date +%s); until PC_LOCK_POLL=1 pc_lock_wait "gow2-ram ($1)" 0 >/dev/null; do [ $(( $(date +%s) - t0 )) -gt 14400 ] && exit 9; sleep 1; done; }
export BIN="$PWD/port/fullcheck/bin_ram2"
for t in "ram_tee_r1 0x3FFF35 GOW_GS_HW_RAWCPU=1" "ram_tee_r0 0x3FFF35"; do
  take "tee"; nice -n 19 bash port/cmp/tee.sh $t | head -6; pc_lock_release; sleep 60
done
F=port/fullcheck
cp $F/state.json port/ram/state_before.json
FCBIN="$PWD/$F/bin_ram2" python -u $F/fullcheck.py run --quick --redo
cp $F/state.json port/ram/quick_state.json; cp $F/report.md port/ram/quick_report.md
cp port/ram/state_before.json $F/state.json
FCBIN="$PWD/$F/bin_ram2" python -u $F/fullcheck.py run --only 'movie:(DEATHICARUS|MIRRORPROTECT|SUMMONLAVAGEYSER|ITEMEARTHQUAKE)$' --redo
python -u $F/fullcheck.py report
echo SEQ4_DONE
