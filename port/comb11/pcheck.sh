#!/bin/bash
# perf-comb11: the post-session read-back (GoW 1 repo port/g1long/post_check.sh), retried; usage: pcheck.sh <out>
PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
for i in 1 2 3 4 5 6 7 8; do
  bash "$PC" > "$1" 2>&1
  grep -q "POSTCHECK OK" "$1" && { echo "POSTCHECK OK $(date +%T)"; exit 0; }
  grep -q "POSTCHECK FAIL" "$1" && { echo "POSTCHECK FAIL"; exit 3; }
done; echo "POSTCHECK not reached"; exit 1
