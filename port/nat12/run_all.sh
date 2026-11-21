#!/bin/bash
# gow2-nat12: wait for the console lock, then the paired fights (A B B A vs the default) and the full check of the candidate.
# usage (Git bash): run_all.sh <candidate> <default>   logs: port/nat12/con_a_*, con_c*
G2="/c/Users/lovas/Claude/God Of War II"; O="$G2/port/nat12"; L="$G2/port/switch/console.lock"
C=$1; D=$2; export DEFAULT_UPDATE=$D
waitfree() { for i in $(seq 1 720); do [ -f "$L" ] || return 0; sleep 10; done; echo "STOP: lock held 2 h: $(cat "$L")"; exit 1; }
waitfree; echo "pair start $(date +%H:%M)"
bash "$O/pair.sh" con_a "$D" "$C" "$C" "$D" > "$O/pair_a.log" 2>&1
tail -12 "$O/pair_a.log"
grep -q "STOP" "$O/pair_a.log" && exit 1
sleep 60
for t in 1 2 3; do
  waitfree; echo "full start $(date +%H:%M)"
  cd "/c/Users/lovas/Claude/God Of War" && TRANSFER=ftp bash "$O/console_nat12.sh" "$C" "$O/con_c" "M 1 2" > "$O/con_c.log" 2>&1; echo "EXIT $?" >> "$O/con_c.log"
  grep -q "console locked" "$O/con_c.log" || break
done
tail -8 "$O/con_c.log"
echo RUN_ALL_DONE
