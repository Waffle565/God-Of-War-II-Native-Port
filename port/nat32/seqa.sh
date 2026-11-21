#!/bin/bash
# gow2-nat32: test build ($UPD) runs via runcon.sh, one per "<name>:<phases>[:env]" argument (waits for the console lock)
cd "/c/Users/lovas/Claude/God Of War II/port/nat32" || exit 1
w() { until [ ! -f ../switch/console.lock ]; do sleep 20; done; sleep $((RANDOM % 7)); [ ! -f ../switch/console.lock ] || w; }
export UPD=${UPD:-update_nat32a}
for s in "$@"; do IFS=: read -r n ph ev <<< "$s"; w; bash runcon.sh "$n" "$ph" "$ev"; done
echo SEQ_DONE
