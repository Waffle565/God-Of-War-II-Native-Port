#!/bin/bash
# sw-clk1: chain2 = chain.sh for sess4.sh (candidate update_irxfix): run the holds one after another (each waits for its own free lock); <after file> = the hold output
# to wait for first (SESS_DONE or a stop). N0 = the highest run number so far. usage: bash port/clk1/chain.sh <after.out> <hold>...
cd "$(dirname "$0")/../.."
a=$1; shift
until grep -q -E "SESS_DONE|stopping|QUEUE TIMEOUT|taken by someone|CURRENT_DEFAULT changed" "$a" 2>/dev/null; do sleep 15; done
grep -q SESS_DONE "$a" || { echo "chain stopped: $a did not end with SESS_DONE"; exit 1; }
rm -f port/clk1/stop.req  # (chain2: hold 3 was cut short with stop.req for the candidate switch)
for h in "$@"; do
  n0=$(ls -d port/clk1/r[0-9][0-9]_* 2>/dev/null | sed -E 's#.*/r([0-9]+)_.*#\1#' | sort -n | tail -1)
  N0=$((10#${n0:-0})) QGAP=10 bash port/clk1/sess4.sh "$h" > "port/clk1/hold$h.out" 2>&1
  grep -q SESS_DONE "port/clk1/hold$h.out" || { echo "chain stopped after hold $h"; exit 1; }
done
echo CHAIN_DONE
