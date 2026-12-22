#!/bin/bash
# gow2-partgpu: console session c2 = update_pgc1 with step C off (1x: GOW_GPU_MESH_PARTC=0) vs the default: does the bigger
# family-16 stage alone (60 GPRs) cost, or the worker's step-C logic? (after c1)
cd "$(dirname "$0")/../.."
until grep -q CON1_DONE port/partgpu/con1.out; do sleep 10; done
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 21600 ]; do sleep 5; t=$((t + 5)); done; }
for try in 1 2 3 4 5 6 7 8; do
  waitcon
  grep -q "^CURRENT_DEFAULT: update_comb3 " docs/status.md || { echo "DEFAULT_CHANGED"; exit 1; }
  UPD=update_pgc1 bash port/partgpu/runcon.sh c2 "1x Pb 1x" "" "GOW_GPU_MESH_PARTC=0"
  grep -qi "^console locked" port/partgpu/c2.log || break
  echo "lock lost (try $try)"
done
echo CON2_DONE
