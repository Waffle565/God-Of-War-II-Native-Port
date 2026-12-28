#!/bin/bash
# comb12 (2026-12-28): the console sessions in order, each followed by the POSTCHECK; stops at the first problem.
#   s1 image check: BT, REP_K=3, GOW_GPU_IMGHASH=1   s2 bench: BTTB, K=15   s3 crowd fight: bxxb (460.8) + dccd (GPU 384), RGAP 120
# usage: [SESS="s1 s2 s3"] bash port/comb12/chain2.sh (chain.sh with the save check pattern fixed: "USER SAVES UNCHANGED" is ok)   (outputs port/comb12/sess_<s>.out, post_<s>.out)
cd "$(dirname "$0")/../.."
C=port/comb12
bad() { grep -v "env '" "$1" | grep -qE "USER SAVES: |: STOP|STOP$|STILL ON THE SD|RESTORE NOT CONFIRMED|LAUNCH CHECK FAIL|INVALID|OVER LIMIT|QUEUE TIMEOUT|stopping|not started|user\?"; }
for s in ${SESS:-s1 s2 s3}; do
  case $s in
    s1) RXENV=GOW_GPU_IMGHASH=1 REP_K=3 bash $C/sess_comb12.sh BT > $C/sess_$s.out 2>&1 ;;
    s2) REP_K=15 bash $C/sess_comb12.sh BTTB > $C/sess_$s.out 2>&1 ;;
    s3) RGAP=120 bash $C/sess_comb12.sh bxxbdccd > $C/sess_$s.out 2>&1 ;;
  esac
  echo "$(date +%T) $s ended: $(tail -1 $C/sess_$s.out)"
  bash port/comb11/pcheck.sh $C/post_$s.out || { echo "POSTCHECK not OK after $s: STOP"; exit 3; }
  grep -q SESS_DONE $C/sess_$s.out && ! bad $C/sess_$s.out || { echo "session $s reported a problem: STOP (see $C/sess_$s.out)"; exit 4; }
done
echo CHAIN_DONE
