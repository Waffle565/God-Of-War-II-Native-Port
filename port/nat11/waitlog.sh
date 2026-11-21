#!/bin/bash
# gow2-nat11: wait (at most ~9.5 min) until a log file contains a pattern; then print the log's tail
f=$1; pat=$2
for i in $(seq 1 57); do grep -qE "$pat" "$f" 2>/dev/null && break; sleep 10; done
tail -${3:-12} "$f"
