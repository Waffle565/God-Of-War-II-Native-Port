#!/bin/bash
# gow2-lang3: md5 read-back of the installed lang overlay, file by file (a whole-tree get can hit an FTP 451), against a
# local overlay folder; a mismatching file is put again and read back once more. No game run; the installed exefs main
# is read back against CURRENT_DEFAULT. Run from the GoW1 repo root. usage: lang_verify.sh <lang dir> <out dir>
set -u
G2="/c/Users/lovas/Claude/God Of War II"
LANGD=$1; R=$2
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
def_md5() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/.*main_md5=//; s/ .*//"; }
source tools/switch_lib.sh
RED="$G2/port/hw/redact_run.py"
exec > >(python -I "$RED") 2>&1
F() {
  local tool=tools/switch_mtp.py to=300 wait=10
  [ "$SW_T" = ftp ] && { tool=tools/switch_ftp.py; to=600; wait=3; }
  for k in 1 2 3 4 5; do timeout $to python -I "$RED" python -I $tool "$@" && return 0; [ "$1" = rm ] && return 1; sleep $wait; done; return 1
}
mkdir -p "$R/rb"
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-lang3 $(date '+%Y-%m-%d %H:%M') (lang read-back)" > "$LOCK"
done_() { trap - EXIT INT TERM; rm -rf "$R/rb"; rm -f "$LOCK"; echo "lock released"; }
trap done_ EXIT INT TERM
sw_transfer
ok=0; bad=0
for f in $(cd "$LANGD" && find . -type f | sed 's|^\./||' | sort); do
  want=$(md5sum "$LANGD/$f" | cut -d' ' -f1); dd=$(dirname "$f"); [ "$dd" = . ] && dd= || dd=/$dd
  F get switch/gow2/lang/$f "$R/rb/x" >/dev/null; got=$(md5sum "$R/rb/x" 2>/dev/null | cut -d' ' -f1); rm -f "$R/rb/x"
  if [ "$got" != "$want" ]; then
    echo "mismatch $f: put again"; F put "$LANGD/$f" switch/gow2/lang$dd >/dev/null
    F get switch/gow2/lang/$f "$R/rb/x" >/dev/null; got=$(md5sum "$R/rb/x" 2>/dev/null | cut -d' ' -f1); rm -f "$R/rb/x"
  fi
  if [ "$got" = "$want" ]; then ok=$((ok+1)); else bad=$((bad+1)); echo "BAD $f"; fi
done
echo "lang md5 read-back: $ok ok, $bad bad"
F get $EX/main "$R/rb/main" >/dev/null; echo "installed main md5 $(md5sum "$R/rb/main" | cut -d' ' -f1), CURRENT_DEFAULT $(def_md5)"
F ls switch/gow2 > "$R/final_ls.txt" 2>&1
python -I "$RED" python -I "$G2/port/prof1/sdspace.py" 2>&1 | tail -3
