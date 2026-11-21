#!/bin/bash
# gow2-nat34: wait until port/switch/console.lock is gone and no other agent's waitrun.sh is queued (they queued first),
# then runcon.sh <out> "<phases>" [EXTRA_ENV...] (UPD from env)
L="/c/Users/lovas/Claude/God Of War II/port/switch/console.lock"
others() { ps -ef | grep -E 'waitrun\.sh' | grep -v -E 'nat34|grep' | grep -q .; }
while [ -f "$L" ] || others; do sleep 5; done
bash "/c/Users/lovas/Claude/God Of War II/port/nat34/runcon.sh" "$@"
