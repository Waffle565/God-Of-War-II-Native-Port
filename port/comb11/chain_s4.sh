#!/bin/bash
# perf-comb11: session s4 again after the PC crash of 22:49 (first try in runs/s4_cut): in game, cooling gap RGAP between runs
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; C=port/comb11
MAXW=7200 RGAP=${RGAP:-150} bash $C/sess_comb11.sh ${S4:-bxxbrsscsrbxxb} > $C/sess_s4.out 2>&1
echo "s4 done $(date +%T)"; bash $C/pcheck.sh $C/post_s4.out
echo CHAIN_DONE
