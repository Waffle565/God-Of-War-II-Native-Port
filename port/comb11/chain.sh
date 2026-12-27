#!/bin/bash
# perf-comb11: s2 bench image check (B / X, REP_K=3, GOW_GPU_IMGHASH=1), post_check, s3 bench timing BXXB K=15, post_check,
# s4 in game (crowd fight b / x x4 each, worst scene r / s x2 each, c = x at GPU 384), post_check. Stops at the first fault.
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; C=port/comb11
pchk() { bash $C/pcheck.sh "$1" || { echo "POSTCHECK not OK ($1): stop"; exit 3; }; }
MAXW=7200 REP_K=3 RXENV=GOW_GPU_IMGHASH=1 bash $C/sess_comb11.sh BX > $C/sess_s2.out 2>&1
echo "s2 done $(date +%T)"; pchk $C/post_s2.out
grep -q SESS_DONE $C/sess_s2.out || { echo "s2 incomplete: stop"; exit 4; }
r1=$(ls $C/runs/g*_B.img | tail -1); r2=$(ls $C/runs/g*_X.img | tail -1)
python -I port/gpucut/imgcmp_con.py "$r1" "$r2" 37 | tail -2 | tee $C/imgcmp_s2.txt
grep -q "TOTAL identical \([0-9]*\) / \1$" $C/imgcmp_s2.txt || { echo "IMAGES DIFFER: stop before timing"; exit 5; }
MAXW=7200 REP_K=15 bash $C/sess_comb11.sh BXXB > $C/sess_s3.out 2>&1
echo "s3 done $(date +%T)"; pchk $C/post_s3.out
grep -q SESS_DONE $C/sess_s3.out || { echo "s3 incomplete: stop"; exit 4; }
MAXW=7200 bash $C/sess_comb11.sh ${S4:-bxxbrsscsrbxxb} > $C/sess_s4.out 2>&1
echo "s4 done $(date +%T)"; pchk $C/post_s4.out
echo CHAIN_DONE
