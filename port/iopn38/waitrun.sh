#!/usr/bin/env bash
# gow2-iopn38: wait until port/switch/console.lock is gone (another agent's run), then one runcon.sh run.
# usage: waitrun.sh <out name> "<phases>"
L="/c/Users/lovas/Claude/God Of War II/port/switch/console.lock"
while [ -f "$L" ]; do sleep 3; done
sleep 2
[ -f "$L" ] && { echo "lock taken again: $(cat "$L")"; exec bash "$0" "$@"; }
UPD=${UPD:?UPD} bash "$(dirname "$0")/runcon.sh" "$1" "$2" "${3:-}"
