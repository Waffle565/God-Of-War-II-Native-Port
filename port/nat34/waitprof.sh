#!/bin/bash
# gow2-nat34: wait until port/switch/console.lock is gone, then runprof.sh <out> <runs...>
L="/c/Users/lovas/Claude/God Of War II/port/switch/console.lock"
while [ -f "$L" ]; do sleep 5; done
bash "/c/Users/lovas/Claude/God Of War II/port/nat34/runprof.sh" "$@"
