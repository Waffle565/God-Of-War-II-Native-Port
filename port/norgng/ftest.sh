#!/bin/bash
# nor-gng console steps for the fault-resume test NRO (docs/optimize-plan.md s. 13.8), one step per call (run from
# anywhere; works in the GoW1 repo root where the console tools live). Every console tool through port/hw/redact_run.py.
#   ftest.sh take             wait for port/switch/console.lock, take it (token kept in port/norgng/console.token)
#   ftest.sh release          remove the lock if it still holds our token
#   ftest.sh put              NRO -> sdmc:/switch/0norgng/0norgng.nro
#   ftest.sh bot <args>       tools/switch_bot.py <args> (shot <file> / click <buttons> / title)
#   ftest.sh pull <dir>       sdmc:/switch/0norgng/result.txt -> <dir>
#   ftest.sh clean            delete the NRO, result.txt and the folder from the SD
#   ftest.sh md5              read back the installed default's exefs/main, compare with CURRENT_DEFAULT's main_md5
set -u
G2="/c/Users/lovas/Claude/God Of War II"; G1="/c/Users/lovas/Claude/God Of War"
RED="$G2/port/hw/redact_run.py"; LOCK="$G2/port/switch/console.lock"; TOK="$G2/port/norgng/console.token"
cd "$G1"
F() { timeout 300 python -I "$RED" python -I tools/switch_ftp.py "$@"; }
case "$1" in
  take)
    while :; do
      t="nor-gng $(date '+%Y-%m-%d %H:%M') (fault-resume test NRO) pid $$"
      if ( set -o noclobber; printf '%s\n' "$t" > "$LOCK" ) 2>/dev/null; then printf '%s\n' "$t" > "$TOK"; echo "taken: $t"; break; fi
      sleep 60
    done ;;
  release) [ -f "$TOK" ] && [ "$(cat "$LOCK" 2>/dev/null)" = "$(cat "$TOK")" ] && rm -f "$LOCK" && echo released; rm -f "$TOK" ;;
  put) F put "$G2/port/norgng/faulttest/0norgng.nro" switch/0norgng ;;
  bot) shift; timeout 60 python -I "$RED" python -I tools/switch_bot.py "$@" ;;
  pull) F get switch/0norgng/result.txt "$2/result.txt" ;;
  clean) F rm switch/0norgng/result.txt; F rm switch/0norgng/0norgng.nro; python -I "$RED" python -I "$G2/port/norgng/ftp_rmd.py" switch/0norgng; F ls switch | grep -c 0norgng ;;
  md5)
    want=$(grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/.*main_md5=//; s/ .*//")
    name=$(grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/^CURRENT_DEFAULT: *//; s/ .*//")
    d=$(mktemp -d); F get atmosphere/contents/0100D0D0600C0000/exefs/main "$d/main" >/dev/null
    got=$(md5sum < "$d/main" | cut -c1-32); rm -rf "$d"
    echo "default $name: installed main md5 $got, want $want: $([ "$got" = "$want" ] && echo MATCH || echo MISMATCH)" ;;
esac
