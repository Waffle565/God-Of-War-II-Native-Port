#!/usr/bin/env bash
# gow2-ram sequence 2: the hung movies in the Rhodes card context (as fullcheck forced them) on bin_ram2 and, as the
# A/B, MIRRORPROTECT on bin_fx (c9f467b, stacks still at the top of RAM); RHOD50 + Zeus fight again on bin_ram2.
cd "$(dirname "$0")/../.."
C=port/fullcheck/cards
CAPS='62,64,66,68,70,72,74,76,81,86,93,99,104'
MCAPS='64,70,76,82,88,94,100,110'
FIGHT=$(python -c "print(','.join('%d:%s'%(t,b) for t,b in [(t,('square*0.2' if (t//2)%3 else 'triangle*0.4') if t%5 else 'lleft*1') for t in range(78,180,2)]))")
gap() { sleep ${GAP:-60}; }
r() { echo "== $1 $(date +%T)"; bash port/ram/run.sh "$@"; grep -h "rt-mem\] inv\|rt-mem\] ERR\|unhandled VIFcode\|missing-target\|gow2-movie\] queued" "port/ram/runs/$1/run.log" | sort | uniq -c | sort -rn | head -8; grep "gow2-fps\]" "port/ram/runs/$1/run.log" | tail -1; gap; }
M="GOW_MOVIE_NOW=1 GOW_MOVIE_DIAG=1"
for step in ${STEPS:-rh_icarus rh_lava rh_quake rh_mirror_fx rh_icarus_fx r50b z50b}; do case $step in
  rh_icarus) r rh_icarus - 116 load $MCAPS GOW_MOVIE=DEATHICARUS $M ;;
  rh_lava)   r rh_lava - 116 load $MCAPS GOW_MOVIE=SUMMONLAVAGEYSER $M ;;
  rh_quake)  r rh_quake - 116 load $MCAPS GOW_MOVIE=ITEMEARTHQUAKE $M ;;
  rh_mirror_fx) FCBIN="/d/Claude Archive/GoW-Archive/gow2/port/fullcheck/bin_fx" r rh_mirror_fx - 116 load $MCAPS GOW_MOVIE=MIRRORPROTECT $M ;;
  rh_icarus_fx) FCBIN="/d/Claude Archive/GoW-Archive/gow2/port/fullcheck/bin_fx" r rh_icarus_fx - 116 load $MCAPS GOW_MOVIE=DEATHICARUS $M ;;
  r50b) r r50b $C/st_RHOD50.ps2 130 play $CAPS GOW_RAMDUMP=70,110 ;;
  z50b) r z50b $C/st_RHOD50.ps2 182 "48:ldown,50:x,54:x,$FIGHT" 80,100,120,140,160,175 ;;
esac; done
echo SEQ2_DONE
