#!/bin/bash
# runedge2 (2026-12-28): the console A/B of update_runedge2 as a chain of sessions (each one console lock; stops at the
# first fault). Steps: s1 = image check (BST, REP_K=3, GOW_GPU_IMGHASH=1), s2 = bench (BSRTB, K=15, 460.8 MHz),
# s3 = crowd fight at GPU 384 (WS letters, default "bsttsb", RGAP 120); h60 = 60 min on the INSTALLED default update_comb12
# (port/comb12/sess_walk_d.sh h D, HSECS 3600: New Game arena fight kept going by checkpoint restarts, power meter + thermal
# stop 48, no flag env; = comb12-inst's i4 with 3600 s, to compare with comb11's r57). After every session: its own end checks
# (SESS_DONE, user saves read back, capture / env.txt gone) + the POSTCHECK (port/comb11/pcheck.sh).
# A title running at a session start (the user playing): wait 15 min and try again (max 8 tries).
# usage: STEPS="s1 s2 s3" bash port/runedge2/chain_re2.sh > port/runedge2/chain.out 2>&1
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2" || exit 1; C=port/runedge2
pchk() { bash port/comb11/pcheck.sh "$C/post_$1.out" || { echo "POSTCHECK not OK ($1): STOP"; exit 3; }; }
retry() { # <name> <command...>
  local nm=$1 k; shift
  for k in 1 2 3 4 5 6 7 8; do
    "$@" > "$C/sess_$nm.out" 2>&1; local rc=$?
    grep -q "a title is running" "$C/sess_$nm.out" || return $rc
    echo "$(date +%T) $nm: a title was running (user?): retry in 15 min"; sleep 900
  done; echo "$nm: console busy for 2 h: STOP"; exit 6
}
chk() { # <name>
  grep -q SESS_DONE "$C/sess_$1.out" || { echo "$1: session incomplete: STOP"; exit 4; }
  grep -q "USER SAVE READ-BACK OK" "$C/sess_$1.out" || { echo "$1: user saves not confirmed: STOP"; exit 4; }
  grep -qwE "STILL ON THE SD|STOP" "$C/sess_$1.out" && { echo "$1: SD not clean / STOP line: STOP"; exit 4; }
  return 0
}
show() { grep -E "^[0-9:]+ run g|build check|readback|HEAT|markers|USER SAVE|STOP|stopping|now:|REPLAY|INVALID" "$C/sess_$1.out" | cut -c1-260; }
for s in ${STEPS:-s1 s2 s3}; do
  echo "=== $s $(date +%T)"
  case $s in
    s1) retry s1 env REP_K=3 RXENV=GOW_GPU_IMGHASH=1 MAXW=3600 bash $C/sess_re2.sh "${IS:-BST}" ;;
    s2) retry s2 env REP_K=15 MAXW=3600 bash $C/sess_re2.sh "${BS:-BSRTB}" ;;
    s3) retry s3 env RGAP=${RGAP:-120} MAXW=3600 bash $C/sess_re2.sh "${WS:-bsttsb}" ;;
    h60) U=$(grep -a '^GOW_MC0=' port/cpu2ab/r54_w_X/run3/env.txt | sed 's#.*/switch/gow2/users/##; s#/.*##'); [ ${#U} = 32 ] || { echo "uid: STOP"; exit 1; }
        retry h60 env MIG_PATH=switch/gow2/users/$U/hw_mig.mcd CARD_PATH=switch/gow2/users/$U/hw_test.mcd USERCHK=1 EXPECT_SHADERS=196 \
          HSECS=3600 EST=4500 CAP=5400 MAXW=3600 bash port/comb12/sess_walk_d.sh h D
        grep -E "^[0-9:]+ run r|ACCEPT|readback|build check|LAUNCH|HEAT|LIMITS|10-min|run1|USER SAVE|stopping|SESS_DONE" "$C/sess_h60.out" | grep -v attempt | cut -c1-220
        grep -q SESS_DONE "$C/sess_h60.out" || { echo "h60: session incomplete: STOP"; exit 4; }
        grep -q "USER SAVE READ-BACK OK" "$C/sess_h60.out" || { echo "h60: user saves not confirmed: STOP"; exit 4; }
        pchk h60; continue ;;
    *) echo "bad step $s"; exit 2 ;;
  esac
  show $s; chk $s; pchk $s
done
echo CHAIN_DONE
