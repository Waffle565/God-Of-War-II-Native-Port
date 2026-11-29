#!/usr/bin/env bash
# gow2-ram sequence 1 on bin_ram: RAM dumps on heavy levels, RHOD50 / Zeus fight, the hung movies in their own levels,
# PEGA40 from the PEGA42 card. Each run takes the PC lock itself; 60 s gap between runs (other agents' runs go in between).
cd "$(dirname "$0")/../.."
C=port/fullcheck/cards
CAPS='62,64,66,68,70,72,74,76,81,86,93,99,104'
MCAPS='64,70,76,82,88,94,100,110'
FIGHT=$(python -c "print(','.join('%d:%s'%(t,b) for t,b in [(t,('square*0.2' if (t//2)%3 else 'triangle*0.4') if t%5 else 'lleft*1') for t in range(78,180,2)]))")
gap() { sleep ${GAP:-60}; }
r() { echo "== $1 $(date +%T)"; bash port/ram/run.sh "$@"; grep -h "rt-mem\]\|unhandled VIFcode\|missing-target\|gow2-movie\]\|gow2-warp\]" "port/ram/runs/$1/run.log" | sort | uniq -c | sort -rn | head -12; gap; }
for step in ${STEPS:-r50 z50 pal80 bog225 spir20 pega50 m_mirror m_icarus m_lava m_rhodes p40}; do case $step in
  r50)    r r50 $C/st_RHOD50.ps2 130 play $CAPS GOW_RAMDUMP=70,110 ;;
  z50)    r z50 $C/st_RHOD50.ps2 182 "48:ldown,50:x,54:x,$FIGHT" 80,100,120,140,160,175 ;;
  pal80)  r pal80 $C/st_PAL80.ps2 120 play $CAPS GOW_RAMDUMP=72,104 ;;
  bog225) r bog225 $C/st_BOG225.ps2 120 play $CAPS GOW_RAMDUMP=72,104 ;;
  spir20) r spir20 $C/st_SPIR20.ps2 120 play $CAPS GOW_RAMDUMP=72,104 ;;
  pega50) r pega50 $C/st_PEGA50.ps2 120 play $CAPS GOW_RAMDUMP=72,104 ;;
  m_mirror) r m_mirror $C/st_SPIR20.ps2 116 load $MCAPS GOW_MOVIE=MIRRORPROTECT GOW_MOVIE_NOW=1 GOW_MOVIE_DIAG=1 ;;
  m_icarus) r m_icarus $C/st_BOG225.ps2 116 load $MCAPS GOW_MOVIE=DEATHICARUS GOW_MOVIE_NOW=1 GOW_MOVIE_DIAG=1 ;;
  m_lava)   r m_lava $C/st_PAL80.ps2 116 load $MCAPS GOW_MOVIE=SUMMONLAVAGEYSER GOW_MOVIE_NOW=1 GOW_MOVIE_DIAG=1 ;;
  m_rhodes) r m_rhodes - 116 load $MCAPS GOW_MOVIE=MIRRORPROTECT GOW_MOVIE_NOW=1 GOW_MOVIE_DIAG=1 ;;
  p40)    r p40 $C/st_PEGA42.ps2 124 "48:ldown,50:x,54:x" $CAPS,112,118 GOW_WARP=PEGA40 ;;
esac; done
echo SEQ1_DONE
