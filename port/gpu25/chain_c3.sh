#!/bin/bash
# gow2-gpu25 (gpu-gs2): after the update_gpu25c Switch build, the step-3 console check c3 (M + 1b, GOW_GS_HW_RAWCHECK=4)
# and the timing run t2 (1b Pb Pb 1b vs the default); each session waits for the console lock (waitrun.sh).
G2="/c/Users/lovas/Claude/God Of War II"
until grep -q "^EXIT" "$G2/port/gpu25/build_c.log"; do sleep 20; done
grep -q "^EXIT 0" "$G2/port/gpu25/build_c.log" && grep -q BUILD_DONE "$G2/port/gpu25/build_c.log" || { echo "build failed"; exit 1; }
UPD=update_gpu25c bash "$G2/port/gpu25/waitrun.sh" c3 "M 1b" GOW_GS_HW_RAWCHECK=4 > "$G2/port/gpu25/c3_wait.log" 2>&1
grep -c "ACCEPT ok" "$G2/port/gpu25/c3.log" | grep -q 2 || { echo "c3 not accepted"; exit 1; }
UPD=update_gpu25c bash "$G2/port/gpu25/waitrun.sh" t2 "1b Pb Pb 1b" > "$G2/port/gpu25/t2_wait.log" 2>&1
echo chain done
