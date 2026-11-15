#!/bin/bash
# gow2-lang3 console check of the dubbed voices / movies overlay (docs/lang-audio.md), run from the GoW1 repo root
# (tools/switch_lib.sh, read only). Helpers from port/hw/console_hw.sh (redacted output, test card copy only).
# Handheld, WLAN, console language Italian.
#   S: SD free space
#   L: back up every file of sdmc:/switch/gow2/lang/ to <out>/lang_before/, put every file of <lang dir> (sub-folders
#      too), md5 read-back of all of them
#   I: install the test update <update> (exefs main + main.npdm, md5 read-back)
#   V: New Game, no skip: the in-engine intro scene (voices) and the intro movie (Italian), 330 s, shots
#   M: New Game + the intro movie at once (GOW_MOVIE_NOW), 190 s; ME: the same with GOW_TEXT=en (English)
# then restore: the CURRENT_DEFAULT (re-read now) back with md5 read-back, test env / card / store deleted; lang: the new
# files kept with KEEP_LANG=1, else lang_before put back (and the new files deleted); log.txt pulled, lock removed.
# usage: console_lang3.sh <update> <lang dir> <out dir> [phases, default "S L I M ME V"]   CARD_SRC=<card image>
set -u
G2="/c/Users/lovas/Claude/God Of War II"
UPD=$1; LANGD=$2; R=$3; PHASES=${4:-S L I M ME V}
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
TEST="$G2/port/switch/out/$UPD/$EX"
def_now() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/^CURRENT_DEFAULT: *//; s/ .*//"; }
def_md5() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/.*main_md5=//; s/ .*//"; }
CARD=switch/gow2/hw_test.mcd
source tools/switch_lib.sh
RED="$G2/port/hw/redact_run.py"
exec > >(python -I "$RED") 2>&1
B() { for k in 1 2 3; do timeout 60 python -I "$RED" python -I tools/switch_bot.py "$@" 2>/dev/null && return 0; sleep 3; done; return 1; }
F() {
  local tool=tools/switch_mtp.py to=300 wait=10
  [ "$SW_T" = ftp ] && { tool=tools/switch_ftp.py; to=600; wait=3; }
  for k in 1 2 3; do timeout $to python -I "$RED" python -I $tool "$@" && return 0; [ "$1" = rm ] && return 1; sleep $wait; done; return 1
}
TREE() { python -I "$RED" python -I "$G2/port/hw/ftp_tree.py" "$@"; }
GAME_TID=0100D0D0600C0000
mkdir -p "$R"
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-lang3 $(date '+%Y-%m-%d %H:%M') ($UPD, lang overlay)" > "$LOCK"
NEW=$(cd "$LANGD" && find . -type f | sed 's|^\./||' | sort)
installed=default
install() { # <exefs dir> <label>
  F put "$1/main" $EX >/dev/null || exit 1
  F put "$1/main.npdm" $EX >/dev/null || exit 1
  F get $EX/main "$R/inst_main" >/dev/null; echo "installed $2 md5 $(md5sum "$R/inst_main" | cut -d' ' -f1) (want $(md5sum "$1/main" | cut -d' ' -f1))"; rm -f "$R/inst_main"
  installed=$2
}
cleanup_tests() {
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1
  F rm $CARD >/dev/null 2>&1; F rm $CARD.bak >/dev/null 2>&1
  for s in hw_test.saves hw_test.saves.bak hw_test.saves.tmp; do TREE rmtree switch/gow2/$s >/dev/null 2>&1; done
}
restore() {
  trap - EXIT INT TERM
  sw_transfer >/dev/null
  t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$R"
  local d DEF; d=$(def_now); DEF="$G2/port/switch/out/$d/$EX"
  if [ $installed != default ]; then
    if [ -f "$DEF/main" ] && [ "$(md5sum "$DEF/main" | cut -d' ' -f1)" = "$(def_md5)" ]; then
      echo "restoring $d"; F put "$DEF/main" $EX >/dev/null; F put "$DEF/main.npdm" $EX >/dev/null
    else
      echo "DEFAULT $d NOT FOUND / md5 mismatch: console left with $installed"
    fi
  fi
  F get $EX/main "$R/readback_main" >/dev/null
  echo "readback md5 $(md5sum "$R/readback_main" | cut -d' ' -f1) CURRENT_DEFAULT $d $(def_md5)"
  rm -f "$R/readback_main"
  cleanup_tests
  if [ "${KEEP_LANG:-0}" != 1 ] && [ -f "$R/lang_before.list" ]; then
    for f in $NEW; do grep -qx "$f" "$R/lang_before.list" || F rm switch/gow2/lang/$f >/dev/null 2>&1; done
    for d2 in $(cd "$LANGD" && find . -mindepth 1 -type d | sed 's|^\./||'); do TREE rmtree switch/gow2/lang/$d2 >/dev/null 2>&1; done
    for f in $(cat "$R/lang_before.list"); do F put "$R/lang_before/$f" switch/gow2/lang >/dev/null || echo "lang $f NOT restored"; done
    echo "lang put back from lang_before"
  fi
  TREE tree switch/gow2/lang > "$R/lang_tree_end.txt" 2>&1
  F rm switch/gow2/log_prev.txt >/dev/null 2>&1
  F ls switch/gow2 > "$R/final_ls.txt" 2>&1
  python -I "$RED" python -I "$G2/port/prof1/sdspace.py" 2>&1 | sed 's/^/sd end: /' | tail -3
  rm -f "$LOCK"
  echo "restored"
  exit 0
}
trap restore EXIT INT TERM
sw_transfer
start() { # <run dir> <env file>
  sw_ready "$1"; F put "$2" switch/gow2 >/dev/null || exit 1
  B pad pro >/dev/null
  sw_launch "$1" || exit 1
  B pad pro >/dev/null
}
finish() { # <run dir>
  sw_close "$1"; sleep 2
  F get switch/gow2/log.txt "$1/log.txt" >/dev/null || echo "log not pulled"
  grep -a -E "language:|\[disc\] overlay |dub read|dub .*English|overlay read: .*VOICE|MPEG:wait\]|989 ERROR|OUT OF DATA|MISSING FILE" "$1/log.txt" 2>/dev/null | cut -c1-170 | sort | uniq -c | head -14
  echo "missing_audible>0 windows: $(grep -a -o 'missing_audible=[0-9]*' "$1/log.txt" 2>/dev/null | grep -vc '=0$')"
  local miss=""
  grep -aq "\[mc2\] native save store" "$1/log.txt" 2>/dev/null || miss="$miss native-save-store"
  grep -aq "\[gow2-hw\] direct hardware calls: on" "$1/log.txt" 2>/dev/null || miss="$miss direct-hardware"
  if [ -z "$miss" ]; then echo "ACCEPT ok ($1)"; else echo "ACCEPT MISSING$miss ($1)"; fi
  gzip -f "$1/log.txt" 2>/dev/null
}
card() { cp "${CARD_SRC:?CARD_SRC}" "$R/hw_test.mcd"; F put "$R/hw_test.mcd" switch/gow2 >/dev/null || exit 1; }
newgame() { # <run dir> <seconds after New Game> <shot interval>
  local S=$1; for i in 1 2 3; do B shot "$S/title_$i.jpg" >/dev/null; sleep 4; done
  t0=$(date +%s); while [ $(( $(date +%s) - t0 )) -lt 40 ]; do B click A >/dev/null; sleep 5; done   # New Game, difficulty
  t0=$(date +%s); k=0
  while [ $(( $(date +%s) - t0 )) -lt $2 ]; do k=$((k+1)); sleep $3; B shot "$S/s_$(printf %02d $k).jpg" >/dev/null; done
}
for ph in $PHASES; do
case $ph in
S) python -I "$RED" python -I "$G2/port/prof1/sdspace.py" 2>&1 | sed 's/^/sd start: /' | tail -3 ;;
L) mkdir -p "$R/lang_before"
   F ls switch/gow2/lang > "$R/lang_ls_before.txt" 2>&1 || { echo "lang not listed: stop"; exit 1; }
   awk '{print $NF}' "$R/lang_ls_before.txt" | grep -E '\.(toc|WAD|layout|bin)$' > "$R/lang_before.list"
   for f in $(cat "$R/lang_before.list"); do F get switch/gow2/lang/$f "$R/lang_before/$f" >/dev/null || { echo "lang $f not backed up: stop"; exit 1; }; done
   echo "lang before: $(wc -l < "$R/lang_before.list") files"; (cd "$R/lang_before" && md5sum $(cat "$R/lang_before.list")) > "$R/lang_before.md5"
   for f in $NEW; do dd=$(dirname "$f"); [ "$dd" = . ] && dd= || dd=/$dd
     F put "$LANGD/$f" switch/gow2/lang$dd >/dev/null || { echo "lang $f not put: stop"; exit 1; }; done
   d=$R/readback_all; mkdir -p "$d"; TREE gettree switch/gow2/lang "$d" >/dev/null
   (cd "$LANGD" && md5sum $NEW) > "$R/lang_want.md5"
   echo "lang files read back: $(cd "$d" && md5sum -c "$R/lang_want.md5" 2>&1 | grep -c ': OK$') of $(echo $NEW | wc -w) match"
   rm -rf "$d" ;;
I) install "$TEST" test ;;
M|ME) S="$R/run$ph"; mkdir -p "$S"; card
   printf '%s\n' "GOW_MC0=sdmc:/$CARD" GOW_MOVIE_NOW=1 GOW_MPEG_DIAG=1 GOW_AUDIO_STATS=1 > "$S/env.txt"
   [ $ph = ME ] && echo GOW_TEXT=en >> "$S/env.txt"
   start "$S" "$S/env.txt"; newgame "$S" 150 15; finish "$S" ;;
V) S="$R/runV"; mkdir -p "$S"; card
   printf '%s\n' "GOW_MC0=sdmc:/$CARD" GOW_MPEG_DIAG=1 GOW_AUDIO_STATS=1 > "$S/env.txt"
   start "$S" "$S/env.txt"; newgame "$S" 330 20; finish "$S" ;;
esac
done
