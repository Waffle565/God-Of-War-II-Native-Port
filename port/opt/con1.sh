#!/bin/bash
# gow2-opt console session p1 (profiling the default update_comb3, handheld, console_hw.sh fight, max EMC / GPU = the
# script's env): 1x = sampler 1000 Hz on GameThread / GSWorker / GSStage / GSThread, 1y = GPU timestamps
# (GOW_DK_GPU_TIME=1) + worker split (GOW_GSW_FINE=1). Waits for a free lock; retries when another session took it first.
G2="/c/Users/lovas/Claude/God Of War II"
for try in $(seq 1 20); do
  t=0; while [ -f "$G2/port/switch/console.lock" ] && [ $t -lt 7200 ]; do sleep 3; t=$((t + 3)); done
  :
  UPD=update_comb3 bash "$G2/port/opt/runcon.sh" p1 "1x 1y" "" \
    "GOW_PC_SAMPLE=1000 GOW_PC_SAMPLE_THREADS=GameThread,GSWorker,GSStage,GSThread" "GOW_DK_GPU_TIME=1 GOW_GSW_FINE=1"
  grep -q "console locked" "$G2/port/opt/p1.log" || break
  echo "try $try: lock taken by another session, waiting again"; sleep 5
done
echo P1_DONE
