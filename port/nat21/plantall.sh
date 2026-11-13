#!/bin/bash
# gow2-nat21: every planted error (plant.sh a b c), each on a fresh copy, then the copy re-synced. usage (WSL root): plantall.sh
P='/mnt/c/Users/lovas/Claude/God Of War II/port/nat21'
for x in ${@:-a b c}; do echo "#### plant $x"; bash "$P/sync.sh" > /dev/null 2>&1; bash "$P/plant.sh" $x 2>&1 | grep -vE "^-rwx"; done
bash "$P/sync.sh" pktcheck kself > /dev/null 2>&1; echo resynced
