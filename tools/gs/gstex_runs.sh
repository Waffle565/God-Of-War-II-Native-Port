#!/usr/bin/env bash
# PC A/B runs for the native texture store (docs/gs.md "Native texture store"): the same pad scripts on a runner,
# frames at fixed wall-clock times into port/gstex/<tag>_<scene>/.
#   A  title + New Game + intro movie (no pnach, GOW_MOVIE_NOW)
#   B  Skip Cutscenes: combat tutorial (sky, HUD, button prompts) + a fight (square / triangle)
#   S  Skip Cutscenes + the debug save menu (GOW_DEBUG_SAVE) on a card copy
# usage: tools/gs/gstex_runs.sh <runner exe> <tag> "<scenes>" [ENV=VALUE ...]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
EXE=$1; TAG=$2; SCENES=$3; shift 3
W="$ROOT/port/gstex/run_$TAG"; mkdir -p "$W"
PN="$(cygpath -w "$ROOT/port/vu1rec/skip.pnach")"
for sc in $SCENES; do
    D="$W/$sc"; mkdir -p "$D"
    cp "$ROOT/port/iopnat/b3/card.ps2" "$D/card.ps2"
    CARD="$(cygpath -w "$D/card.ps2")"
    case $sc in
    A) GOW_RUNNER="$EXE" GOW_RUNDIR="$D" "$ROOT/tools/pad_run.sh" 125 "gstex/${TAG}_A" GOW_MOVIE_NOW=1 "GOW_MC0=$CARD" \
         GOW_PAD_GUION="15:x,22:x" GOW_PAD_CAPTURAS="6,10,14,30,45,60,75,90,105,118" "$@" ;;
    B) GOW_RUNNER="$EXE" GOW_RUNDIR="$D" "$ROOT/tools/pad_run.sh" 135 "gstex/${TAG}_B" "GOW_PNACH=$PN" "GOW_PNACH_SECTIONS=Skip Cutscenes" \
         "GOW_MC0=$CARD" GOW_PAD_GUION="15:x,22:x,40:x,50:x,60:x,68:lup*3,75:square*0.2,76:square*0.2,77:triangle*0.2,80:square*0.2,82:square*0.2,85:triangle*0.3,90:lup*2,95:square*0.2,97:square*0.2,100:triangle*0.2,105:square*0.2,110:square*0.2,115:triangle*0.2,120:square*0.2" \
         GOW_PAD_CAPTURAS="45,55,65,72,78,86,100,112,125" "$@" ;;
    S) GOW_RUNNER="$EXE" GOW_RUNDIR="$D" "$ROOT/tools/pad_run.sh" 110 "gstex/${TAG}_S" "GOW_PNACH=$PN" "GOW_PNACH_SECTIONS=Skip Cutscenes" \
         "GOW_MC0=$CARD" GOW_DEBUG_SAVE=70 GOW_PAD_GUION="15:x,22:x,40:x,50:x,60:x,85:x,95:x" GOW_PAD_CAPTURAS="65,75,82,90,100,106" "$@" ;;
    esac
done
