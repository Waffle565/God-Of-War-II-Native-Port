#!/bin/bash
# c11d (2026-12-28): install of update_comb11d as the console default + the full rollback test, then the installed-default
# session (25 min) and save / quit / reopen / load x3. Stops at the first fault (the caller then puts update_irxfix back).
# Steps (each: one console session, its end restores CURRENT_DEFAULT and reads the md5 back, save_verify both games, then
# the POSTCHECK read-back):
#   i1: CURRENT_DEFAULT = comb11d (committed before), installed must be 61d8e6a8 (backed up first), phase N on comb11d
#   i2: CURRENT_DEFAULT -> irxfix, installed must be b6136cfe, phase N on update_irxfix (193 shaders)
#   i3: CURRENT_DEFAULT -> comb11d, installed must be 61d8e6a8, phase N on comb11d (195)
#   i4: sess_walk_d.sh h D (HSECS 1500: 25 min arena fight, power meter + thermal stop 48), installed default
#   i5: sess_sv_d.sh (save / quit / reopen / load x3, claude's test card)
# A title running at a session start (the user playing): wait 15 min and try again (max 8 tries).
# usage: STEPS="i1 i2 i3 i4 i5" bash port/c11d/chain_inst.sh > port/c11d/chain_inst.out 2>&1
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2" || exit 1; C=port/c11d; O=port/cpu2ab
M_D=b6136cfe8e40f0ee8e93358a01a28e66; M_I=61d8e6a8b52b548b1a7a4ed4e1b94b2c
setline() { # <comb11d|irxfix>
  python -I - "$C/line_$1.txt" <<'EOF'
import sys
new = open(sys.argv[1], encoding='utf-8').read().strip('\n')
p = 'docs/status.md'; s = open(p, encoding='utf-8').read().split('\n')
i = [k for k, l in enumerate(s) if l.startswith('CURRENT_DEFAULT:')][0]; s[i] = new
open(p, 'w', encoding='utf-8').write('\n'.join(s))
EOF
  git add docs/status.md && git -c user.name=Waffle565 -c user.email=lovascodaniele@gmail.com commit -q -m "status: CURRENT_DEFAULT -> update_$1 (c11d rollback test step)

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
nsess() { # <name> <expect installed> <package> <shaders>
  retry "$1" env EXPECT_INSTALLED=$2 NPK=$3 NSH=$4 N_INSTALL=1 MAXW=3600 bash $C/sess_c11d.sh N
  grep -E "installed exefs|^installed|build check|save path|LAUNCH|\[comb11d\]|\[gpu-cut\]|readback|USER SAVE|STOP|stopping" "$C/sess_$1.out" | grep -v attempt | cut -c1-160
  grep -q SESS_DONE "$C/sess_$1.out" || { echo "$1: session incomplete: STOP"; exit 4; }
  grep -q "USER SAVE READ-BACK OK" "$C/sess_$1.out" || { echo "$1: user saves not confirmed: STOP"; exit 4; }
  pchk "$1"
}
for s in ${STEPS:-i1 i2 i3 i4 i5}; do
  echo "=== $s $(date +%T)"
  case $s in
    i1) setline comb11d; nsess i1 $M_I update_comb11d 195 ;;
    i2) setline irxfix; nsess i2 $M_D update_irxfix 193 ;;
    i3) setline comb11d; nsess i3 $M_I update_comb11d 195 ;;
    i4) U=$(uid); [ ${#U} = 32 ] || { echo "uid: STOP"; exit 1; }
        retry i4 env MIG_PATH=switch/gow2/users/$U/hw_mig.mcd CARD_PATH=switch/gow2/users/$U/hw_test.mcd USERCHK=1 EXPECT_SHADERS=195 \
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
