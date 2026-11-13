#!/bin/bash
# gow2-lang2 console check of the language overlays (docs/texts.md), run from the GoW1 repo root (tools/switch_lib.sh).
# From port/texts/console_texts.sh (gow2-ui1).
# Handheld, WLAN. The installed default (CURRENT_DEFAULT) is never replaced: only sdmc:/switch/gow2/lang/ changes.
#   U: back up every users/<uid>/ save (read only) to port/texts/user_saves_backup/<date>/
#   L: back up the lang files (LFILES) to <out>/lang_before/, put every file of <lang dir>, md5 read-back
#   1: test card copy hw_test.mcd: title -> Load slot 1 -> gameplay -> debug save menu -> overwrite slot 1
#   2: title -> Options -> Controller Display -> back (console language)
#   2<l>: the same with env.txt GOW_TEXT=<l> (fr de it es ru: a language other than the console's)
# then: test files deleted (env.txt, pnach, hw_test card / store), default md5 checked, lang kept (KEEP_LANG=1) or
# put back from lang_before (and the new files deleted), log.txt pulled (log_prev.txt deleted), lock removed. Traps EXIT/INT/TERM.
# usage: console_texts.sh <lang dir> <out dir> [phases, default "U L 1 2"]   CARD_SRC=<card image> for phase 1
set -u
G2="/c/Users/lovas/Claude/God Of War II"
LANGD=$1; R=$2; PHASES=${3:-U L 1 2}
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
LFILES="GODOFWAR_nx.toc R_PERMA_nx.WAD R_SHELLA_nx.WAD en_en_nx.layout"
NFILES=$(cd "$LANGD" && ls)
def_now() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/^CURRENT_DEFAULT: *//; s/ .*//"; }
def_md5() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/.*main_md5=//; s/ .*//"; }
TREE() { python -I "$G2/port/hw/ftp_tree.py" "$@"; }
CARD=switch/gow2/hw_test.mcd
source tools/switch_lib.sh
GAME_TID=0100D0D0600C0000
mkdir -p "$R"
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-lang2 $(date '+%Y-%m-%d %H:%M') (texts overlay)" > "$LOCK"
cleanup_tests() {
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1
  F rm $CARD >/dev/null 2>&1; F rm $CARD.bak >/dev/null 2>&1
  for s in hw_test.saves hw_test.saves.bak hw_test.saves.tmp; do TREE rmtree switch/gow2/$s >/dev/null 2>&1; done
}
lang_md5() { # <local dir> -> md5 of the 4 files read back from the console
  local d=$1/readback; mkdir -p "$d"
  for f in $LFILES; do F get switch/gow2/lang/$f "$d/$f" >/dev/null || echo "lang $f not read"; done
  (cd "$d" && md5sum $LFILES); rm -rf "$d"
}
restore() {
  trap - EXIT INT TERM
  sw_transfer >/dev/null
  t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$R"
  local d; d=$(def_now)
  F get $EX/main "$R/readback_main" >/dev/null
  echo "installed main md5 $(md5sum "$R/readback_main" | cut -d' ' -f1), CURRENT_DEFAULT $d $(def_md5)"
  rm -f "$R/readback_main"
  cleanup_tests
  if [ "${KEEP_LANG:-0}" != 1 ] && [ -d "$R/lang_before" ] && [ "$(ls "$R/lang_before" | wc -l)" -ge 4 ]; then  # a full backup only
    for f in $NFILES; do case " $LFILES " in *" $f "*) ;; *) F rm switch/gow2/lang/$f >/dev/null 2>&1 ;; esac; done
    for f in $LFILES; do F put "$R/lang_before/$f" switch/gow2/lang >/dev/null || echo "lang $f NOT restored"; done
    echo "lang restored:"; lang_md5 "$R"; F ls switch/gow2/lang > "$R/lang_ls_end.txt" 2>&1
  fi
  F get switch/gow2/log.txt "$R/last_log.txt" >/dev/null 2>&1 && gzip -f "$R/last_log.txt"
  F rm switch/gow2/log_prev.txt >/dev/null 2>&1
  F ls switch/gow2 > "$R/final_ls.txt" 2>&1
  python -I "$G2/port/prof1/sdspace.py" 2>&1 | sed 's/^/sd end: /' | tail -4
  rm -f "$LOCK"
  echo "restored"
}
trap restore EXIT INT TERM
sw_transfer
python -I "$G2/port/prof1/sdspace.py" 2>&1 | sed 's/^/sd start: /' | tail -4
start() { # <run dir> <env file>
  sw_ready "$1"; F put "$2" switch/gow2 >/dev/null || exit 1
  B pad pro >/dev/null
  sw_launch "$1" || exit 1
  B pad pro >/dev/null
}
finish() { # <run dir>
  sw_close "$1"; sleep 2
  F get switch/gow2/log.txt "$1/log.txt" >/dev/null || echo "log not pulled"
  grep -a -E "language:|\[ioman\] overlay|overlay read|\[mc2\] native save store|direct hardware calls" "$1/log.txt" 2>/dev/null | cut -c1-160 | head -8
  local miss=""
  grep -aq "\[mc2\] native save store" "$1/log.txt" 2>/dev/null || miss="$miss native-save-store"
  grep -aq "\[gow2-hw\] direct hardware calls: on" "$1/log.txt" 2>/dev/null || miss="$miss direct-hardware"
  if [ -z "$miss" ]; then echo "ACCEPT ok ($1)"; else echo "ACCEPT MISSING$miss ($1)"; fi
  gzip -f "$1/log.txt" 2>/dev/null
}
shots() { # <run dir> <prefix> <count> <interval s>
  for i in $(seq 1 $3); do B shot "$1/$2_$(printf %02d $i).jpg" >/dev/null; sleep $4; done
}
for ph in $PHASES; do
case $ph in
U) U_DIR="$G2/port/texts/user_saves_backup/$(date +%Y-%m-%d)"; mkdir -p "$U_DIR"
   TREE gettree switch/gow2/users "$U_DIR/users" >/dev/null; TREE tree switch/gow2/users > "$U_DIR/tree.txt" 2>&1
   echo "users backed up: $(find "$U_DIR/users" -type f | wc -l) files" ;;
L) mkdir -p "$R/lang_before"
   for f in $LFILES; do F get switch/gow2/lang/$f "$R/lang_before/$f" >/dev/null || { echo "lang $f not backed up: stop"; exit 1; }; done
   echo "lang before:"; (cd "$R/lang_before" && md5sum $LFILES)
   for f in $NFILES; do F put "$LANGD/$f" switch/gow2/lang >/dev/null || { echo "lang $f not put: stop"; exit 1; }; done
   d=$R/readback_all; mkdir -p "$d"; for f in $NFILES; do F get switch/gow2/lang/$f "$d/$f" >/dev/null; done
   (cd "$LANGD" && md5sum $NFILES) > "$R/lang_want.md5"
   echo "lang files read back: $(cd "$d" && md5sum -c "$R/lang_want.md5" 2>&1 | grep -c ': OK$') of $(echo $NFILES | wc -w) match"
   rm -rf "$d" ;;
1) S="$R/run1"; mkdir -p "$S"
   cp "${CARD_SRC:?CARD_SRC}" "$R/hw_test.mcd"; F put "$R/hw_test.mcd" switch/gow2 >/dev/null || exit 1
   g="24:down,27:x,34:x,40:x,46:x,52:x,r1+6:x,r1+12:x,r1+17:up,r1+19:x,r1+30:x"
   printf '%s\n' "GOW_MC0=sdmc:/$CARD" GOW_DEBUG_SAVE=90 GOW_PAD_TEST=1 "GOW_PAD_GUION=$g" > "$S/env.txt"
   start "$S" "$S/env.txt"
   shots "$S" s 60 2
   finish "$S"
   TREE gettree switch/gow2/hw_test.saves "$S/store" >/dev/null 2>&1 ;;
2|2??) l=${ph#2}; S="$R/run2$l"; mkdir -p "$S"
   g="24:down,26:down,28:x,31:down,32.5:down,34:down,35.5:down,37:down,38.5:down,40:x,48:triangle,52:triangle"
   printf '%s\n' "GOW_MC0=sdmc:/$CARD" GOW_PAD_TEST=1 "GOW_PAD_GUION=$g" > "$S/env.txt"
   [ -n "$l" ] && echo "GOW_TEXT=$l" >> "$S/env.txt"
   start "$S" "$S/env.txt"
   shots "$S" o 18 2
   finish "$S" ;;
esac
done
