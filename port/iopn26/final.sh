#!/usr/bin/env bash
# gow2-iopn26: final soak (b10 default, 10 x 3 x 150 s) + forced-sub-tick control (overlay off / on)
cd "$(dirname "$0")"
BIN=b10 bash soak.sh 150 q1 q2 q3 q4 q5 q6 q7 q8 q9 q10
BIN=b10 EXTRA="GOW_SND_TEST_SUBTICK2=1 GOW_SND_KON_OVERLAY=0" bash soak.sh 75 co
BIN=b10 EXTRA="GOW_SND_TEST_SUBTICK2=1" bash soak.sh 75 cn
echo FINAL_DONE
