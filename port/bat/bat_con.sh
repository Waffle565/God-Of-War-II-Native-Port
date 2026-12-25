#!/bin/bash
# sw-bat (2026-12-25): one console step per call (modelled on port/norgng/ftest.sh / port/clk2/hb.sh). Every console
# tool through port/hw/redact_run.py (address / credentials never printed). Read only: no fuel-gauge / charger write.
#   bat_con.sh take | release    the console lock (token in port/bat/console.token)
#   bat_con.sh bot <args>        tools/switch_bot.py <args> (title / click / shot <file> / pad pro / cmd charge)
#   bat_con.sh put               0swbat.nro -> sdmc:/switch/0swbat/0swbat.nro
#   bat_con.sh pull <file>       sdmc:/switch/0swbat/bat.txt -> <file>
#   bat_con.sh clean             delete bat.txt, the NRO and the folder from the SD
#   bat_con.sh ls [dir]          SD listing
#   bat_con.sh md5               installed default's exefs/main vs CURRENT_DEFAULT's main_md5
#   bat_con.sh fight <name>      phase 1b on update_pwr1 with GOW_PWR_LOG=1 (port/comb8/console_hw_c8.sh, restores the default)
set -u
G2="/c/Users/lovas/Claude/God Of War II"; G1="/c/Users/lovas/Claude/God Of War"
RED="$G2/port/hw/redact_run.py"; LOCK="$G2/port/switch/console.lock"; TOK="$G2/port/bat/console.token"
cd "$G1"
F() { timeout 300 python -I "$RED" python -I tools/switch_ftp.py "$@"; }
case "$1" in
  take)
    while :; do
      t="sw-bat $(date '+%Y-%m-%d %H:%M') (battery health read, read only) pid $$"
      if ( set -o noclobber; printf '%s\n' "$t" > "$LOCK" ) 2>/dev/null; then printf '%s\n' "$t" > "$TOK"; echo "taken $(date +%T)"; break; fi
      sleep 30
    done ;;
  release) [ -f "$TOK" ] && [ "$(cat "$LOCK" 2>/dev/null)" = "$(cat "$TOK")" ] && rm -f "$LOCK" && echo released; rm -f "$TOK" ;;
  bot) shift; timeout 60 python -I "$RED" python -I tools/switch_bot.py "$@" ;;
  put) F put "$G2/port/bat/0swbat/0swbat.nro" switch/0swbat ;;
  pull) F get switch/0swbat/bat.txt "$2" ;;
  clean) F rm switch/0swbat/bat.txt; F rm switch/0swbat/0swbat.nro; python -I "$RED" python -I "$G2/port/norgng/ftp_rmd.py" switch/0swbat; F ls switch | grep -c 0swbat ;;
  ls) F ls "${2:-}" ;;
  md5)
    want=$(grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/.*main_md5=//; s/ .*//")
    name=$(grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/^CURRENT_DEFAULT: *//; s/ .*//")
    d=$(mktemp -d); F get atmosphere/contents/0100D0D0600C0000/exefs/main "$d/main" >/dev/null
    got=$(md5sum < "$d/main" | cut -c1-32); rm -rf "$d"
    echo "default $name: installed main md5 $got, want $want: $([ "$got" = "$want" ] && echo MATCH || echo MISMATCH)" ;;
  fight)
    export SESS_TOKEN; SESS_TOKEN=$(cat "$TOK")
    export CONSOLE_HW="$G2/port/comb8/console_hw_c8.sh" CLOCK_ENV=""
    UPD=update_pwr1 bash "$G2/port/bat/runcon.sh" "$2" 1b "GOW_PWR_LOG=1" "" "GOW_PWR_LOG=1" ;;
esac
