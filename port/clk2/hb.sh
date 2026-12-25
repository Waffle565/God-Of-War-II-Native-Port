#!/bin/bash
# sw-clk2: one console step per call for the after-effect check of nor-gng's hbmenu 2347-0003 (coordinator 2026-12-24),
# modelled on port/norgng/ftest.sh. Every console tool through port/hw/redact_run.py (address / credentials never printed).
#   hb.sh take | release      the console lock (token in port/clk2/console.token)
#   hb.sh bot <args>          tools/switch_bot.py <args> (title / click <buttons> / shot <file> / pad pro)
#   hb.sh ls <dir>            tools/switch_ftp.py ls <dir>
set -u
G2="/c/Users/lovas/Claude/God Of War II"; G1="/c/Users/lovas/Claude/God Of War"
RED="$G2/port/hw/redact_run.py"; LOCK="$G2/port/switch/console.lock"; TOK="$G2/port/clk2/console.token"
cd "$G1"
case "$1" in
  take)
    while :; do
      t="sw-clk2 $(date '+%Y-%m-%d %H:%M') (hbmenu after-effect check) pid $$"
      if ( set -o noclobber; printf '%s\n' "$t" > "$LOCK" ) 2>/dev/null; then printf '%s\n' "$t" > "$TOK"; echo "taken"; break; fi
      sleep 30
    done ;;
  release) [ -f "$TOK" ] && [ "$(cat "$LOCK" 2>/dev/null)" = "$(cat "$TOK")" ] && rm -f "$LOCK" && echo released; rm -f "$TOK" ;;
  bot) shift; timeout 60 python -I "$RED" python -I tools/switch_bot.py "$@" ;;
  ls) timeout 120 python -I "$RED" python -I tools/switch_ftp.py ls "${2:-}" ;;
esac
