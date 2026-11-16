#!/bin/bash
# gow2-ee2: remove gow2-ee1's leftovers (its handoff list) and my superseded outputs
for d in /root/src-ee1 /root/ee1-switch-build /root/g2sw/inputs-ee1 /root/ee2-out-rl /root/ee2-out-rlall /root/ee2-out-rl.toml /root/ee2-out-rlall.toml /root/ee2-out-rl.log /root/ee2-out-rlall.log; do
  [ -e $d ] && { rm -rf $d; echo "removed $d"; }
done
for f in /root/elf_update_ee1*.elf; do [ -e "$f" ] && { rm -f "$f"; echo "removed $f"; }; done
rm -rf "/mnt/c/Users/lovas/Claude/God Of War II/port/switch/out/update_ee1b" "/mnt/c/Users/lovas/Claude/God Of War II/port/switch/out/update_ee1a" && echo "removed port/switch/out/update_ee1*"
df -h / | tail -1
