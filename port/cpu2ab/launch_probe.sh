#!/bin/bash
# sw-cpu2ab fair-heat4 (2026-12-25), manager step 1: why did r22_t_T open the Homebrew menu under GoW II's title id?
# N launches + closes of the INSTALLED DEFAULT (nothing installed), each with the r22 launch path (tile check, picker
# check on the test user Claude) and the positive title-menu check (gamecheck.py) on shots every 3 s, no game key sent.
# Pattern letters: P = `switch_bot.py pad pro` (virtual pad detach / re-attach) right before the tile shot and A, as in
# r22 (console_hw_heat.sh start()); N = no pad step. If hbmenu shows: no key inside it, HOME, close (sw_home_close).
# env.txt = only GOW_MC0 on a test card (no account folder is looked up, so switch/gow2/users is never opened) + a nonce.
# End: app closed, env.txt / test card / stores removed, exefs md5 read back against CURRENT_DEFAULT, final ls, user
# saves read back (save_verify.sh), lock released. Output: <out dir>/l<k>_<P|N>/ shots, <out dir>/probe.txt summary.
# usage: bash port/cpu2ab/launch_probe.sh <out dir> <pattern, e.g. PNPNPNPNPN>
set -u
G2="/c/Users/lovas/Claude/God Of War II"
R=$(realpath -m "$1"); PAT=$2
mkdir -p "$R"
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
RED="$G2/port/hw/redact_run.py"
SC="$G2/port/cpu2ab/shotcheck.py"; GC="$G2/port/cpu2ab/gamecheck.py"
cd "/c/Users/lovas/Claude/God Of War"
source tools/switch_lib.sh
exec > >(python -I "$RED") 2>&1
B() { local k; for k in 1 2 3; do timeout 60 python -I "$RED" python -I tools/switch_bot.py "$@" 2>/dev/null && return 0; sleep 3; done; return 1; }
F() { local k; for k in 1 2 3 4; do timeout 600 python -I "$RED" python -I tools/switch_ftp.py "$@" && return 0; [ "$1" = rm ] && return 1; sleep 3; done; return 1; }
TREE() { python -I "$RED" python -I "$G2/port/hw/ftp_tree.py" "$@"; }
GAME_TID=0100D0D0600C0000
source "$G2/port/hw/console_lock.sh"
lock_take "$LOCK" "sw-cpu2ab fair-heat4 $(date '+%Y-%m-%d %H:%M') (launch probe $PAT)" >/dev/null || { echo "lock not taken"; exit 1; }
SUM="$R/probe.txt"
finish_all() {
  trap - EXIT INT TERM
  local t; t=$(B title); case "$t" in ""|0|0000000000000000) ;; *) sw_home_close "$R" ;; esac
  F rm switch/gow2/env.txt >/dev/null 2>&1
  local c d s
  for c in switch/gow2/hw_test.mcd; do
    F rm $c >/dev/null 2>&1; F rm $c.bak >/dev/null 2>&1
    s=${c%.mcd}.saves; for d in $s $s.bak $s.tmp; do TREE rmtree $d >/dev/null 2>&1; done
  done
  local want; want=$(grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/.*main_md5=//; s/ .*//")
  F get $EX/main "$R/readback_main" >/dev/null
  echo "readback md5 $(md5sum "$R/readback_main" | cut -d' ' -f1) default $want" | tee -a "$SUM"; rm -f "$R/readback_main"
  sleep 3; F ls switch/gow2 > "$R/final_ls.txt" 2>&1; cat "$R/final_ls.txt"
  sleep 5; NOLOCK=1 bash "$G2/port/cpu2ab/save_verify.sh" || echo "USER SAVES: read-back failed or changed: STOP"
  lock_release "$LOCK"
  echo "probe done $(date +%T)"
}
trap finish_all EXIT
trap 'exit 1' INT TERM
sw_transfer
B pad pro >/dev/null
printf '%s\n' "GOW_MC0=sdmc:/switch/gow2/hw_test.mcd" "GOW_RUN_NONCE=probe-$(date +%s)-$RANDOM" > "$R/env.txt"
F put "$R/env.txt" switch/gow2 >/dev/null || { echo "env.txt not put"; exit 1; }
one() { # <k> <P|N>
  local li=$1 kind=$2 S t i r
  S="$R/l${li}_$kind"; mkdir -p "$S"
  sw_ready "$S"
  case "$SW_CLOSED" in none|$GAME_TID) ;; *) echo "l$li: app $SW_CLOSED was closed, tile order unknown: stop" | tee -a "$SUM"; return 1 ;; esac
  sleep 3
  [ "$kind" = P ] && B pad pro >/dev/null
  B shot "$S/0_tile.jpg" >/dev/null
  python "$SC" tile "$S/0_tile.jpg" >/dev/null || { echo "l$li $kind: first tile is not GoW II: stop (no key)" | tee -a "$SUM"; return 1; }
  B click A; sleep 6
  t=$(B title); case "$t" in ""|0|0000000000000000) ;; *) echo "l$li $kind: title $t before the picker: stop" | tee -a "$SUM"; sw_home_close "$S"; return 1 ;; esac
  for i in 1 2 3 4; do B click DRIGHT; done
  sleep 1; B shot "$S/0_user.jpg" >/dev/null
  python "$SC" user "$S/0_user.jpg" >/dev/null || { B click B; sleep 3; echo "l$li $kind: picker card is not Claude: backed out, stop" | tee -a "$SUM"; return 1; }
  local ta; ta=$(date +%s); B click A; sleep 4
  t=$(B title)
  r="none"
  for i in $(seq 1 30); do
    B shot "$S/g_$i.jpg" >/dev/null
    if python "$GC" "$S/g_$i.jpg" >/dev/null; then r="title"; break; fi
    if python "$SC" hbmenu "$S/g_$i.jpg" >/dev/null; then r="HBMENU"; break; fi
    sleep 2
  done
  echo "l$li $kind: title id $t, result $r after $(( $(date +%s) - ta )) s (shot $i)" | tee -a "$SUM"
  sw_home_close "$S"; sleep 3
  [ "$r" = HBMENU ] && { echo "HBMENU in l$li ($kind): stopping the probe" | tee -a "$SUM"; return 1; }
  return 0
}
for (( n = 0; n < ${#PAT}; n++ )); do one $((n + 1)) "${PAT:n:1}" || break; done
