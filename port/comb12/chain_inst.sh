#!/bin/bash
# comb12-inst (2026-12-28): install of update_comb12 as the console default + the full rollback test, then the
# installed-default session (25 min) and save / quit / reopen / load x3. Copy of port/c11d/chain_inst.sh (comb11d's recipe)
# with comb12 / comb11d in place of comb11d / irxfix. Stops at the first fault (the caller then puts update_comb11d back).
# Steps (each: one console session, its end restores CURRENT_DEFAULT and reads the md5 back, save_verify both games, then
# the POSTCHECK read-back; every session first backs the SD exefs (main + main.npdm) up to port/comb12/exefs_bak/<stamp> and
# checks its md5):
#   n1: phase N of update_comb12 while comb11d is the default (no env.txt, title menu, Claude; five on-markers)
#   w1: worst scene A/B (st_RHOD50 Load + 150 s), letters WS (default "rssrrs"), r = MESHSEL=0, s = default
#   i1: CURRENT_DEFAULT = comb12 (committed first), installed must be b6136cfe, phase N on comb12 (196)
#   i2: CURRENT_DEFAULT -> comb11d, installed must be a1b7785a, phase N on update_comb11d (195 shaders)
#   i3: CURRENT_DEFAULT -> comb12, installed must be b6136cfe, phase N on comb12 (196)
#   i4: sess_walk_d.sh h D (HSECS 1500: 25 min arena fight, power meter + thermal stop 48), installed default
#   i5: sess_sv_d.sh (save / quit / reopen / load x3, claude's test card)
# A title running at a session start (the user playing): wait 15 min and try again (max 8 tries).
# usage: STEPS="i1 i2 i3 i4 i5" bash port/comb12/chain_inst.sh > port/comb12/chain_inst.out 2>&1
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2" || exit 1; C=port/comb12; O=port/cpu2ab
M_N=a1b7785a4175ed3639305cb5bca8ebef; M_D=b6136cfe8e40f0ee8e93358a01a28e66
setline() { # <comb12|comb11d>
  python -I - "$C/line_$1.txt" <<'PY'
import sys
new = open(sys.argv[1], encoding='utf-8').read().strip('\n')
p = 'docs/status.md'; s = open(p, encoding='utf-8').read().split('\n')
i = [k for k, l in enumerate(s) if l.startswith('CURRENT_DEFAULT:')][0]; s[i] = new
open(p, 'w', encoding='utf-8', newline='\n').write('\n'.join(s))
PY
  git add docs/status.md && git -c user.name=Waffle565 -c user.email=lovascodaniele@gmail.com commit -q -m "status: CURRENT_DEFAULT -> update_$1 (comb12 install / rollback test step)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" || true
  grep '^CURRENT_DEFAULT:' docs/status.md | cut -c1-80
}
pchk() { bash port/comb11/pcheck.sh "$C/post_$1.out" || { echo "POSTCHECK not OK ($1): STOP"; exit 3; }; }
uid() { grep -a '^GOW_MC0=' $O/r54_w_X/run3/env.txt | sed 's#.*/switch/gow2/users/##; s#/.*##'; }
retry() { # <name> <command...>: re-run while the session ended on a running title (exit 5 / "a title is running")
  local nm=$1 k; shift
  for k in 1 2 3 4 5 6 7 8; do
    "$@" > "$C/sess_$nm.out" 2>&1; local rc=$?
    grep -q "a title is running" "$C/sess_$nm.out" || return $rc
    echo "$(date +%T) $nm: a title was running (user?): retry in 15 min"; sleep 900
  done; echo "$nm: console busy for 2 h: STOP"; exit 6
}
chk() { # <name>: the session's own end checks
  grep -q SESS_DONE "$C/sess_$1.out" || { echo "$1: session incomplete: STOP"; exit 4; }
  grep -q "USER SAVE READ-BACK OK" "$C/sess_$1.out" || { echo "$1: user saves not confirmed: STOP"; exit 4; }
  grep -qwE "STILL ON THE SD|STOP" "$C/sess_$1.out" && { echo "$1: SD not clean / STOP line: STOP"; exit 4; }
  return 0
}
nsess() { # <name> <expect installed> <package> <shaders>
  retry "$1" env EXPECT_INSTALLED=$2 NPK=$3 NSH_N=$4 N_INSTALL=1 MAXW=3600 bash $C/sess_comb12.sh N
  grep -E "installed exefs|^installed|build check|save path|phase N|LAUNCH|markers|readback|USER SAVE|STOP|stopping|now:" "$C/sess_$1.out" | grep -v attempt | cut -c1-200
  chk "$1"; pchk "$1"
}
for s in ${STEPS:-i1 i2 i3 i4 i5}; do
  echo "=== $s $(date +%T)"
  case $s in
    n1) nsess n1 $M_D update_comb12 196 ;;
    w1) retry w1 env RGAP=${RGAP:-120} MAXW=3600 bash $C/sess_comb12.sh "${WS:-rssrrs}"
        grep -E "^[0-9:]+ run g|build check|readback|HEAT|markers|fps per minute|audio-stats|989|IRX|USER SAVE|STOP|stopping|now:" "$C/sess_w1.out" | cut -c1-220
        chk w1; pchk w1 ;;
    i1) setline comb12; nsess i1 $M_D update_comb12 196 ;;
    i2) setline comb11d; nsess i2 $M_N update_comb11d 195 ;;
    i3) setline comb12; nsess i3 $M_D update_comb12 196 ;;
    i4) U=$(uid); [ ${#U} = 32 ] || { echo "uid: STOP"; exit 1; }
        retry i4 env MIG_PATH=switch/gow2/users/$U/hw_mig.mcd CARD_PATH=switch/gow2/users/$U/hw_test.mcd USERCHK=1 EXPECT_SHADERS=196 \
          HSECS=${HSECS:-1500} EST=$(( ${HSECS:-1500} + 900 )) CAP=$(( ${HSECS:-1500} + 1800 )) MAXW=3600 bash $C/sess_walk_d.sh h D
        grep -E "^[0-9:]+ run r|ACCEPT|readback|build check|LAUNCH|HEAT|LIMITS|USER SAVE|STOP|stopping|SESS_DONE" "$C/sess_i4.out" | grep -v attempt | cut -c1-200
        grep -q SESS_DONE "$C/sess_i4.out" || { echo "i4: session incomplete: STOP"; exit 4; }
        grep -q "USER SAVE READ-BACK OK" "$C/sess_i4.out" || { echo "i4: user saves not confirmed: STOP"; exit 4; }
        pchk i4 ;;
    i5) retry i5 bash $C/sess_sv_d.sh
        grep -E "^[0-9:]+ run|ACCEPT|LOADCHK|readback|build check|LAUNCH|USER SAVE|STOP|SV_DONE|cycle|fnv" "$C/sess_i5.out" | grep -v attempt | cut -c1-200
        grep -q SV_DONE "$C/sess_i5.out" || { echo "i5: incomplete: STOP"; exit 4; }
        grep -q "USER SAVE READ-BACK OK" "$C/sess_i5.out" || { echo "i5: user saves not confirmed: STOP"; exit 4; }
        pchk i5 ;;
  esac
done
echo CHAIN_DONE
