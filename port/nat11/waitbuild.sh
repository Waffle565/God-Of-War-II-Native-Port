#!/bin/bash
# gow2-nat11: wait (at most ~9.5 min) for a private Switch build to end, then show its log's tail
for i in $(seq 1 57); do pgrep -f 'build_private.sh' >/dev/null || break; sleep 10; done
tail -3 "/mnt/c/Users/lovas/Claude/God Of War II/port/nat11/${1:-build_a}.log"
