#!/bin/bash
# gow2-nat27: update_nat27e (BoundOps + rcpw4 + split Q + zva) paired fights vs the default, order alternated (waits for the console lock)
cd "/c/Users/lovas/Claude/God Of War II/port/nat27" || exit 1
w() { until [ ! -f ../switch/console.lock ]; do sleep 20; done; sleep $((RANDOM % 7)); [ ! -f ../switch/console.lock ] || w; }
export UPD=${UPD:-update_nat27e}
for s in "$@"; do IFS=: read -r n ph ev <<< "$s"; w; bash runcon.sh "$n" "$ph" "$ev"; done
echo SEQ_DONE
