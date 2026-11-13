#!/bin/bash
# gow2-nat24: quick check (pktcheck KCHECK, x86) + pkbench rebuild + interleaved A/B (abk.sh). usage (WSL root): qa.sh [rounds]
P='/mnt/c/Users/lovas/Claude/God Of War II/port/nat24'
bash "$P/quick.sh" 2>&1 | grep -E 'error|FAILED|^runs|kcheck-bad [0-9 ]*[1-9]' | sed -E 's/parser TOP.*native/native/' | cut -c1-160
bash "$P/sync.sh" pkbench > /root/vu1h/n24_qa.log 2>&1 || { tail -5 /root/vu1h/n24_qa.log; exit 1; }
bash "$P/abk.sh" ${1:-2}
