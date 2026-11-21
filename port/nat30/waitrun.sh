#!/bin/bash
# gow2-nat30: wait until port/switch/console.lock is gone, then runcon.sh <out> "<phases>" [EXTRA_ENV] (UPD from env)
L="/c/Users/lovas/Claude/God Of War II/port/switch/console.lock"
while [ -f "$L" ]; do sleep 30; done
bash "/c/Users/lovas/Claude/God Of War II/port/nat30/runcon.sh" "$@"
