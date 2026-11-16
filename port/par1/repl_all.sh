#!/bin/bash
cd /root
S='/mnt/c/Users/lovas/Claude/God Of War II/port/par1/repl.sh'
for a in "hdr 1 1" "obj 2 1" "obj 4 1" "rnd 1 1" "rnd 3 1" "run 1 1" "run 128 1"; do
  echo "== $a"; bash "$S" $a | grep 'n=' | cut -c1-160
done
