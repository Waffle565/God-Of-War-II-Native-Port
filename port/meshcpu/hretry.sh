#!/usr/bin/env bash
# gow2-meshcpu: htee.sh with a route-flake retry: a run whose first [gow2-fps] line comes after t=32 s never reaches the
# arena fight (slow boot: the blind pad script's start inputs land wrong; 5 of 5 such runs had no fight). The run is ended
# right there (its run.sh sleep killed: run.sh's EXIT trap stops the game) and started again, up to 4 tries.
# usage: hretry.sh <bin dir> <name> [ENV=V ...]
cd "$(dirname "$0")/../.."
B=$1; r=$2; shift 2; LIM=${BOOT_MAX:-32}
for try in 1 2 3 4; do
  rm -rf port/gen/runs/$r
  bash port/meshcpu/htee.sh $B $r "$@" > port/meshcpu/hretry_$r.out 2>&1 &
  hp=$!
  L=port/gen/runs/$r/run.log; ok=1
  while kill -0 $hp 2>/dev/null; do
    t=$(grep -m1 -o 'gow2-fps\] t=[0-9]*' $L 2>/dev/null | grep -o '[0-9]*$')
    if [ -n "$t" ]; then
      if [ "$t" -gt "$LIM" ]; then
        ok=0; rp=$(ps -ef | awk -v n="run.sh $r " 'index($0, n) && /bash/ && !/awk/ {print $2}' | head -1)
        [ -n "$rp" ] && ps -ef | awk -v p=$rp '$3 == p && /sleep/ {print $2}' | xargs -r kill
        echo "try $try: slow boot t=$t, retry"
      fi
      break
    fi
    sleep 5
  done
  wait $hp
  [ $ok = 1 ] && { cat port/meshcpu/hretry_$r.out; exit 0; }
done
echo "4 slow boots"
