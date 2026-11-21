#!/bin/bash
# gow2-pktt (copy of port/vu1pkt/console_pkt.sh) check (run from the GoW1 repo root), handheld, test card copy only (GOW_MC0):
#   run M: New Game + intro movie at once (GOW_MOVIE_NOW, no pnach), MPEG / audio stats, shots
#   run 1: New Game (Skip Cutscenes) + debug save into slot 2 of the card copy + fight
#   run 2: boot, title, Load slot 2 + gameplay
# then restore: $DEF update back (read back by md5), test env.txt / gow2.pnach / test card deleted, lock removed.
# usage: console.sh <update name> <out dir> [phases, default "M 1 2"]
set -u
G2="/c/Users/lovas/Claude/God Of War II"
UPD=$1; R=$2; PHASES=${3:-M 1 2}
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
DEF="$G2/port/switch/out/${DEFAULT_UPDATE:-update_pkt3b}/$EX"
CARD=switch/gow2/pktt_test.mcd
source tools/switch_lib.sh
GAME_TID=0100D0D0600C0000
mkdir -p "$R"
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-pktt $(date '+%Y-%m-%d %H:%M') ($UPD)" > "$LOCK"
restore() {
  trap - EXIT INT TERM
  sw_transfer >/dev/null
  t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$R"
  F get $CARD "$R/card_after.mcd" >/dev/null 2>&1
  [ -z "${DEF_UNKNOWN:-}" ] && { F put "$DEF/main" $EX >/dev/null; F put "$DEF/main.npdm" $EX >/dev/null; }
  F get $EX/main "$R/readback_main" >/dev/null
  echo "readback md5 $(md5sum "$R/readback_main" | cut -d' ' -f1) default $(md5sum "$DEF/main" | cut -d' ' -f1)"
  rm -f "$R/readback_main"
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1; F rm $CARD >/dev/null 2>&1; F rm $CARD.bak >/dev/null 2>&1
  F ls switch/gow2 > "$R/final_ls.txt" 2>&1
  rm -f "$LOCK"
  echo "restored"
}
trap restore EXIT INT TERM
sw_transfer
# gow2-pktt: restore whatever default the console has now (another agent may have installed a new one): its main's md5
# must match a local update package, else stop before installing anything
DEF_UNKNOWN=1
F get $EX/main "$R/cur_main" >/dev/null || { echo "cannot read the console's main"; exit 1; }
CUR=$(md5sum "$R/cur_main" | cut -d' ' -f1); rm -f "$R/cur_main"
DEF=""
for d in "$G2"/port/switch/out/*/$EX; do [ -f "$d/main" ] && [ "$(md5sum "$d/main" | cut -d' ' -f1)" = "$CUR" ] && { DEF="$d"; break; }; done
[ -n "$DEF" ] || { echo "console main $CUR matches no local package: not touching it"; exit 1; }
DEF_UNKNOWN=
echo "current default on the console: $DEF ($CUR)"
U="$G2/port/switch/out/$UPD/$EX"
F put "$U/main" $EX >/dev/null || exit 1
F put "$U/main.npdm" $EX >/dev/null || exit 1
F get $EX/main "$R/inst_main" >/dev/null; echo "installed test md5 $(md5sum "$R/inst_main" | cut -d' ' -f1)"; rm -f "$R/inst_main"
F put "$G2/port/switch/logs/gpu4/gow2.pnach" switch/gow2 >/dev/null || exit 1
cp "${CARD_SRC:-$G2/port/iopnat/b3/card.ps2}" "$R/pktt_test.mcd"
F put "$R/pktt_test.mcd" switch/gow2 >/dev/null || exit 1
envf() { # <file> <debug save s> [pnach: 1/0] [extra...]
  local f=$1 ds=$2 pn=${3:-1}; shift 3
  { printf '%s\n' GOW_EMC_MHZ=max GOW_GPU_MHZ=max GOW_PERF_DIAG=1 "GOW_MC0=sdmc:/$CARD" PS2X_IOP_NATIVE_STATS=1 \
      GOW_AUDIO_STATS=1 GOW_VU1PKT_STATS=1 "GOW_DEBUG_SAVE=$ds"
    [ "$pn" = 1 ] && printf '%s\n' GOW_PNACH=sdmc:/switch/gow2/gow2.pnach "GOW_PNACH_SECTIONS=Skip Cutscenes"
    for x in "$@"; do echo "$x"; done; } > "$f"
}
start() { # <run dir> <env file>
  sw_ready "$1"; F put "$2" switch/gow2 >/dev/null || exit 1
  B pad pro >/dev/null
  sw_launch "$1" || exit 1
  B pad pro >/dev/null
}
finish() { # <run dir>
  sw_close "$1"; sleep 2
  F get switch/gow2/log.txt "$1/log.txt" >/dev/null || echo "log not pulled"
}
for ph in $PHASES; do
case $ph in
M) S="$R/runM"; mkdir -p "$S"; envf "$S/env.txt" 9999 0 GOW_MOVIE_NOW=1 GOW_MPEG_DIAG=1 GOW_MOVIE_DIAG=1
   start "$S" "$S/env.txt"
   for i in 1 2 3 4; do B shot "$S/title_$i.jpg" >/dev/null; sleep 4; done
   t0=$(date +%s)
   while [ $(( $(date +%s) - t0 )) -lt 40 ]; do B click A >/dev/null; sleep 5; done   # New Game, difficulty
   for i in $(seq 1 10); do sleep 12; B shot "$S/movie_$i.jpg" >/dev/null; done       # the movie, no input
   finish "$S" ;;
1) S="$R/run1"; mkdir -p "$S"; envf "$S/env.txt" 60 1
   start "$S" "$S/env.txt"
   t0=$(date +%s)
   while [ $(( $(date +%s) - t0 )) -lt 50 ]; do B click A >/dev/null; sleep 5; done
   sleep $(( 70 - ($(date +%s) - t0) ))
   B shot "$S/save_1.jpg" >/dev/null; B click A >/dev/null; sleep 6
   B shot "$S/save_2.jpg" >/dev/null; B click DRIGHT >/dev/null; sleep 2
   B shot "$S/save_3.jpg" >/dev/null; B click A >/dev/null; sleep 10
   B shot "$S/save_4.jpg" >/dev/null; B click A >/dev/null; sleep 4
   B shot "$S/save_5.jpg" >/dev/null; B click A >/dev/null; sleep 4
   B shot "$S/fight_start.jpg" >/dev/null
   t0=$(date +%s); k=0
   while [ $(( $(date +%s) - t0 )) -lt ${FSECS:-150} ]; do
     k=$((k+1)); case $((k % 6)) in 0) B click A >/dev/null ;; 1|3) B click Y >/dev/null ;; *) B click X >/dev/null ;; esac; sleep 1
   done
   B shot "$S/fight_end.jpg" >/dev/null
   finish "$S"; F get $CARD "$S/card.mcd" >/dev/null || echo "card not pulled" ;;
2) S="$R/run2"; mkdir -p "$S"; envf "$S/env.txt" 9999 1
   start "$S" "$S/env.txt"
   for i in $(seq 1 8); do B shot "$S/menu_$i.jpg" >/dev/null; sleep 3; done
   B click DDOWN >/dev/null; sleep 1; B shot "$S/load_1.jpg" >/dev/null; B click A >/dev/null; sleep 6   # Load
   B shot "$S/load_2.jpg" >/dev/null; B click DRIGHT >/dev/null; sleep 2; B shot "$S/load_3.jpg" >/dev/null
   B click A >/dev/null; sleep 20
   B shot "$S/load_4.jpg" >/dev/null; B click A >/dev/null; sleep 20
   B shot "$S/load_5.jpg" >/dev/null
   finish "$S" ;;
esac
done
