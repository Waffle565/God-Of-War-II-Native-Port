#!/bin/bash
# gow2-nat19: wait (up to ~9.5 min) for full.sh's log end marker, then the summary (FAIL count, phases, kself, reccheck)
for i in $(seq 1 28); do grep -q FULL_DONE /root/vu1h/nat19_full.log && break; sleep 20; done
echo "FAIL lines: $(grep -c FAIL /root/vu1h/nat19_full.log)"; grep -o 'kcheck-bad[ 0-9]*' /root/vu1h/nat19_full.log | sort | uniq -c
grep -E "^####|ok: kself|reccheck lines|FULL_DONE" /root/vu1h/nat19_full.log | cut -c1-80
