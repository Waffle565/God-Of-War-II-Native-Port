#!/bin/bash
# perf-comb11 s5 (night 2026-12-27/28, user's yes): post-check of the default-verify launch, then the missing in-game proof:
# crowd fight x b b x + worst scene s r r s s r (one package update_comb11, cooling gap), post-check. Build check per run.
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; C=port/comb11
bash $C/pcheck.sh $C/post_v01.out || { echo "POSTCHECK after the verify launch not OK: stop"; exit 3; }
MAXW=7200 RGAP=${RGAP:-150} bash $C/sess_comb11.sh ${S5:-xbbxsrrssr} > $C/sess_s5.out 2>&1
echo "s5 done $(date +%T)"; bash $C/pcheck.sh $C/post_s5.out
echo CHAIN_DONE
