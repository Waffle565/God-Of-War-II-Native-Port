#!/bin/bash
# gpu-mile3: after the update_mile4b build: console check c2 (M + 1b, GOW_GS_HW_RAWCHECK=4) then timing t2 (1b Pb Pb 1b
# vs the default); each session waits for the console lock (waitrun.sh), console_hw.sh restores the default.
G2="/c/Users/lovas/Claude/God Of War II"
until grep -q "BUILD_DONE\|FAILED\| error:" "$G2/port/mile/build_mile4b.log"; do sleep 20; done
grep -q BUILD_DONE "$G2/port/mile/build_mile4b.log" || { echo "build failed"; exit 1; }
UPD=update_mile4b bash "$G2/port/mile/waitrun.sh" c2 "M 1b" GOW_GS_HW_RAWCHECK=4 > "$G2/port/mile/c2_wait.log" 2>&1
[ "$(grep -c 'ACCEPT ok' "$G2/port/mile/c2.log")" = 2 ] || { echo "c2 not accepted"; exit 1; }
UPD=update_mile4b bash "$G2/port/mile/waitrun.sh" t2 "1b Pb Pb 1b" > "$G2/port/mile/t2_wait.log" 2>&1
echo chain done
