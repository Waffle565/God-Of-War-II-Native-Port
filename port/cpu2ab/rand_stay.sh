#!/bin/bash
# fair-series (2026-12-26): visitor-style random keys on GoW II for RAND_SECS s (default 1200), STAY_CMD of
# console_hw_walk.sh phase K. NEVER HOME / CAPTURE (not in the key pool). Weighted random presses (attacks, jump,
# pause / menu keys, shoulder keys, d-pad, stick flicks), sometimes a mash burst of one key; every QUIT_EVERY s
# (default 300) a quit to the title through the pause menu (MINUS -> row 3 "Quit Game" -> Si, menu_sel.py checks as in
# reload_cycle_heat2.sh), the GoW II title menu checked (gamecheck.py), then back in (A mashed for 60 s: New Game).
# The title is checked before EVERY press (no key can reach the HOME menu after a crash). Shot every 30 s;
# 4 identical shots in a row logged "SAME SHOTS". At the end an END CHECK: a quit to the title must work (responsive,
# input not lost). Lines: "QUIT k ok|fail", "END CHECK ok|FAIL", "GAME NOT RUNNING". usage: rand_stay.sh <run dir>
S=$1
G2="/c/Users/lovas/Claude/God Of War II"; O="$G2/port/cpu2ab"; TID=0100D0D0600C0000
Bt0() { bash "$G2/port/clk1/bot.sh" "$@" >/dev/null 2>&1; }
sl() { python -c "import time,sys; time.sleep(float(sys.argv[1]))" "$1"; }
alive() { [ "$(bash "$G2/port/clk1/bot.sh" title 2>/dev/null | tr -d '\r\n ')" = "$TID" ]; }
DEAD=0
Bt() { # a press only while GoW II runs
  if [ "$1" = click ] || { [ "$1" = cmd ] && [ "$2" = setStick ] && [ "$4 $5" != "0 0" ]; }; then
    alive || { DEAD=1; return 1; }
  fi
  Bt0 "$@"
}
mkdir -p "$S/rand"; n=0
shot() { n=$((n + 1)); SHOT="$S/rand/$1_$n.jpg"; Bt0 shot "$SHOT"; }
TAP=0.2
nav() { # <row> [yn] (copy of reload_cycle_heat2.sh's nav)
  local i r d p=""
  for i in $(seq 1 16); do
    Bt0 shot "$S/nav.jpg"; r=$(python "$O/menu_sel.py" "$S/nav.jpg" $2) || return 1
    r=${r%% *}; [ "$r" = "$1" ] && return 0
    if [ -n "$p" ]; then case $(( p > r ? p - r : r - p )) in 0) TAP=$(python -c "print(min(0.4, $TAP + 0.04))") ;; 1) ;; *) TAP=$(python -c "print(max(0.08, $TAP - 0.04))") ;; esac; fi
    p=$r; if [ "$r" -lt "$1" ]; then d=-0x7FFF; else d=0x7FFF; fi
    if [ $((i % 2)) = 0 ]; then # (r44: the masked left stick alone missed row 3 in QUIT 1 / END CHECK: every 2nd step the d-pad)
      if [ "$r" -lt "$1" ]; then Bt click DDOWN || return 1; else Bt click DUP || return 1; fi; sl 0.8; continue
    fi
    Bt cmd setStick LEFT 0 $d || return 1; sl "$TAP"; Bt0 cmd setStick LEFT 0 0; sl 0.8
  done
  return 1
}
quit_title() { # 0 = the GoW II title menu reached through the pause menu
  local k
  for k in 1 2; do
    Bt click B; sl 1; Bt click MINUS || return 1; sl 2
    if nav 3 && Bt click A && sl 2 && nav 0 yn && Bt click A; then
      sl 12; shot quit; python "$O/gamecheck.py" "$SHOT" >/dev/null && return 0
      sl 6; shot quit; python "$O/gamecheck.py" "$SHOT" >/dev/null && return 0
    fi
    [ $DEAD = 1 ] && return 1
    Bt click Y; sl 1.5; Bt click Y; sl 3 # back out of a menu / dialog
  done
  return 1
}
back_in() { local t0; t0=$(date +%s); while [ $(( $(date +%s) - t0 )) -lt 60 ]; do Bt click A || return 1; sl 4; done; }
POOL=(A A A B B X X X Y Y Y PLUS MINUS L R ZL ZR DUP DDOWN DLEFT DRIGHT RS RS LS)
press() { # one random action
  local k=${POOL[$((RANDOM % ${#POOL[@]}))]} x y
  case $k in
    RS|LS) x=$(( (RANDOM % 3 - 1) * 0x7FFF )); y=$(( (RANDOM % 3 - 1) * 0x7FFF )); local side=RIGHT; [ $k = LS ] && side=LEFT
       Bt cmd setStick $side $x $y || return 1; sl "0.$((RANDOM % 9 + 1))"; Bt0 cmd setStick $side 0 0 ;;
    *) if [ $((RANDOM % 10)) = 0 ]; then local m; for m in $(seq $((RANDOM % 8 + 5))); do Bt click $k || return 1; sl 0.15; done
       else Bt click $k || return 1; fi ;;
  esac
}
t0=$(date +%s); last=0; lastq=$(date +%s); prev=""; same=0; q=0; qok=0; np=0
while [ $(( $(date +%s) - t0 )) -lt "${RAND_SECS:-1200}" ]; do
  [ -f "$O/stop.req" ] && { echo "$(date +%T) rand_stay: stop.req"; break; }
  if [ $(( $(date +%s) - lastq )) -ge "${QUIT_EVERY:-300}" ]; then
    q=$((q + 1)); if quit_title; then qok=$((qok + 1)); echo "$(date +%T) QUIT $q ok (title menu)"; back_in; else echo "$(date +%T) QUIT $q fail (pause menu / title not reached; random keys go on)"; fi
    lastq=$(date +%s)
  fi
  press || true; np=$((np + 1)); sl "0.$((RANDOM % 6 + 2))"
  [ $DEAD = 1 ] && { echo "$(date +%T) GAME NOT RUNNING after $(( $(date +%s) - t0 )) s (crash?)"; Bt0 shot "$S/rand/dead.jpg"; break; }
  if [ $(( $(date +%s) - last )) -ge 30 ]; then
    last=$(date +%s); shot s; f=$SHOT
    if [ -n "$prev" ] && [ -s "$f" ] && python -c "
import sys
from PIL import Image, ImageChops, ImageStat
a, b = (Image.open(p).convert('L').resize((160, 90)) for p in sys.argv[1:3])
sys.exit(0 if ImageStat.Stat(ImageChops.difference(a, b)).mean[0] < 1.0 else 1)" "$prev" "$f"; then same=$((same + 1)); else same=0; fi
    prev=$f; [ $same -ge 3 ] && echo "$(date +%T) rand_stay: SAME SHOTS x4 ($f)"
  fi
done
echo "$(date +%T) rand_stay: $np random actions, $q quits ($qok ok) in $(( $(date +%s) - t0 )) s"
if [ $DEAD = 0 ]; then
  if quit_title; then echo "$(date +%T) END CHECK ok: quit to the title worked (responsive, input taken)"; else echo "$(date +%T) END CHECK FAIL: title not reached"; Bt0 shot "$S/rand/endfail.jpg"; fi
fi
