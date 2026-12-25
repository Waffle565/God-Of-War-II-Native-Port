#!/bin/bash
# sw-cpu2ab (2026-12-25): reload_cycle_heat2 = reload_cycle_heat.sh + a title check before every press (below).
# sw-cpu2ab (2026-12-25), heat hour: copy of reload_cycle.sh with CYCLE_CFG=<config> (default cycle.cfg). Long run part 2: the stay of one phase-3 run (console_hw_ab.sh STAY_CMD) as reload cycles in
# ONE game process: play PLAY_S s (X / Y attacks, "you died" screen -> A = death + continue), then a menu reload,
# alternating R (pause menu -> Restart from last checkpoint) and Q (pause menu -> Quit Game -> title -> Load slot 1).
# The menu key sequences come from port/cpu2ab/cycle.cfg (R_SEQ / Q_SEQ, tokens below), written after a calibration
# by hand: the script first waits up to CAL_MAX s for port/cpu2ab/cycle.go (meanwhile the operator drives the menus
# with port/clk1/bot.sh and looks at the shots); no go file -> no cycles, the run just ends.
# Tokens: M0-M3 = pause-menu cursor to that row, N0 / N1 = Yes / No of a confirm dialog (checked on shots); A B X Y MINUS PLUS DUP DDOWN DLEFT DRIGHT = click; SDOWN / SUP = left stick 0.4 s; wN = sleep N s; S = shot.
# Stops at STAY_SECS (default 3600) of cycles or when port/cpu2ab/stop.req exists. usage: reload_cycle.sh <run dir>
S=$1
G2="/c/Users/lovas/Claude/God Of War II"; O="$G2/port/cpu2ab"
Bt0() { bash "$G2/port/clk1/bot.sh" "$@" >/dev/null 2>&1; }
# reload_cycle_heat2 (thermal stop of update_irxpwr2): before every click and every stick PRESS the title is checked; once
# GoW II is no longer running (the game ended itself) the script ends at once, so no key reaches the HOME menu (A there
# would launch the first tile). Stick releases (0 0) are not checked: the tap length stays as calibrated.
Bt() {
  if [ "$1" = click ] || { [ "$1" = cmd ] && [ "$2" = setStick ] && [ "$4 $5" != "0 0" ]; }; then
    local tt; tt=$(bash "$G2/port/clk1/bot.sh" title 2>/dev/null | tr -d '\r\n ')
    [ "$tt" = 0100D0D0600C0000 ] || { echo "$(date +%T) reload_cycle: game no longer running (title ${tt:-none}): end, nothing pressed"; exit 0; }
  fi
  Bt0 "$@"
}
n=0; SHOT=""
shot() { n=$((n + 1)); SHOT="$S/$1_$n.jpg"; Bt shot "$SHOT"; } # (no subshell: the counter must survive)
TAP=0.2
nav() { # <row 0-3> [yn]: move the cursor to that row, checked on a shot each step (menu_sel.py). A stick tap moves the
  # cursor 0, 1 or 2 rows depending on the bot's command latency, so the tap length adapts (TAP, 0.08-0.4 s).
  local i r d p=""
  for i in $(seq 1 16); do
    Bt shot "$S/nav.jpg"; r=$(python "$O/menu_sel.py" "$S/nav.jpg" $2) || { echo "$(date +%T) nav: not the menu ($r)"; return 1; }
    r=${r%% *}; [ "$r" = "$1" ] && { rm -f "$S/nav.jpg"; return 0; }
    if [ -n "$p" ]; then
      case $(( p > r ? p - r : r - p )) in 0) TAP=$(python -c "print(min(0.4, $TAP + 0.04))") ;; 1) ;; *) TAP=$(python -c "print(max(0.08, $TAP - 0.04))") ;; esac
    fi
    p=$r
    if [ "$r" -lt "$1" ]; then d=-0x7FFF; else d=0x7FFF; fi
    Bt cmd setStick LEFT 0 $d; sleep "$TAP"; Bt cmd setStick LEFT 0 0; sleep 0.8
  done
  echo "$(date +%T) nav: row $1 not reached (tap $TAP)"; return 1
}
fail() { # <tag>: a shot, then Y twice (Back: confirm dialog -> pause menu -> game; in gameplay a harmless attack)
  shot "${1}fail"; Bt click Y; sleep 1.5; Bt click Y; sleep 1; return 1
}
seqrun() { # <tag> <tokens...>
  local tag=$1 t; shift
  for t in "$@"; do
    case $t in
      w*) sleep "${t#w}" ;;
      S) shot "$tag" ;;
      SDOWN) Bt cmd setStick LEFT 0 -0x7FFF; sleep 0.25; Bt cmd setStick LEFT 0 0; sleep 0.8 ;;
      M[0-3]) nav "${t#M}" || { fail "$tag"; return 1; } ;;
      N[01]) nav "${t#N}" yn || { fail "$tag"; return 1; } ;;
      SUP) Bt cmd setStick LEFT 0 0x7FFF; sleep 0.25; Bt cmd setStick LEFT 0 0; sleep 0.8 ;;
      *) Bt click "$t"; sleep 0.6 ;;
    esac
  done
}
deaths=0
play() { # <seconds>: attacks, a shot every ~10 s, death screen twice in a row -> A
  local t0 d=0 f; t0=$(date +%s)
  while [ $(( $(date +%s) - t0 )) -lt "$1" ]; do
    Bt click X; sleep 4; Bt click Y; sleep 5
    shot stay; f=$SHOT
    if python "$O/death_watch.py" "$f" >/dev/null 2>&1; then d=$((d + 1)); else d=0; fi
    if [ $d -ge 2 ]; then deaths=$((deaths + 1)); echo "$(date +%T) death screen $(basename "$f"): A (death $deaths)"; Bt click A; d=0; sleep 25; fi
  done
}
t0=$(date +%s)
echo "$(date +%T) reload_cycle: waiting for cycle.go (calibration, up to ${CAL_MAX:-900} s)"
until [ -f "$O/cycle.go" ]; do
  [ $(( $(date +%s) - t0 )) -ge "${CAL_MAX:-900}" ] && { echo "$(date +%T) no cycle.go: no cycles"; exit 0; }
  [ -f "$O/stop.req" ] && { echo "stop.req during calibration"; exit 0; }
  sleep 5
done
# shellcheck source=/dev/null
source "${CYCLE_CFG:-$O/cycle.cfg}" || { echo "cycle config not readable"; exit 0; }
echo "$(date +%T) cycles start: PLAY_S ${PLAY_S:=90}, R_SEQ '$R_SEQ', Q_SEQ '$Q_SEQ'"
t1=$(date +%s); k=0; ok=0
while [ $(( $(date +%s) - t1 )) -lt "${STAY_SECS:-3600}" ]; do
  [ -f "$O/stop.req" ] && { echo "$(date +%T) stop.req: cycles stop"; break; }
  play "$PLAY_S"
  k=$((k + 1))
  if [ $((k % 2)) = 1 ]; then ty=R; sq=$R_SEQ; else ty=Q; sq=$Q_SEQ; fi
  echo "$(date +%T) cycle $k $ty (game $(( $(date +%s) - t0 )) s since stay start)"
  # shellcheck disable=SC2086
  if seqrun "c${k}$ty" $sq; then ok=$((ok + 1)); echo "$(date +%T) cycle $k $ty done"; else echo "$(date +%T) cycle $k $ty: menu step failed, sequence dropped (play goes on)"; fi
done
echo "$(date +%T) reload_cycle end: $k cycles ($ok menu reloads done), $deaths deaths answered"
