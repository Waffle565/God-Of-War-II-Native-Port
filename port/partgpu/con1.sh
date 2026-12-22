#!/bin/bash
# gow2-partgpu: console session c1 = 3 paired rounds update_pgc1 (step C on) vs the default (waits for the console lock;
# stops if CURRENT_DEFAULT is no longer update_comb3: the package would need a rebase first)
cd "$(dirname "$0")/../.."
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 21600 ]; do sleep 60; t=$((t + 60)); done; sleep 30; }
for try in 1 2 3 4 5 6 7 8; do # (another agent can take the lock between the wait and console_hw.sh's atomic take)
  waitcon
  grep -q "^CURRENT_DEFAULT: update_comb3 " docs/status.md || { echo "DEFAULT_CHANGED: $(grep '^CURRENT_DEFAULT' docs/status.md | cut -c1-80)"; exit 1; }
  UPD=update_pgc1 bash port/partgpu/runcon.sh c1 "1b Pb Pb 1b 1b Pb"
  grep -q "^Console locked" port/partgpu/c1.log || break
  echo "lock lost (try $try)"
done
echo CON1_DONE
