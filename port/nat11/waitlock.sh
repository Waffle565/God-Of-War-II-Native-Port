#!/bin/bash
# gow2-nat11: wait (at most ~9.5 min) for port/switch/console.lock to disappear; prints FREE or the holder
L="/c/Users/lovas/Claude/God Of War II/port/switch/console.lock"
for i in $(seq 1 57); do [ -f "$L" ] || { echo FREE; exit 0; }; sleep 10; done
echo "HELD: $(cat "$L")"
