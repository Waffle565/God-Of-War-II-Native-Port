#!/bin/bash
# gow2-nat23: planted-error run: replace <old> by <new> (once) in ps2xRuntime/src/lib/vu/<file> of the worktree, chk.sh, put
# the file back (git checkout). usage (WSL root): plant.sh <file> <old> <new>   (nobody else edits the worktree meanwhile)
WT='/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-nat19'; F="$WT/ps2xRuntime/src/lib/vu/$1"
cp "$F" /root/vu1h/n23_plant.bak
python3 - "$F" "$2" "$3" <<'PY' || { echo "PLANT NOT APPLIED"; exit 1; }
import sys
p,a,b=sys.argv[1:4]
t=open(p,newline='').read()
assert t.count(a)==1, t.count(a)
open(p,'w',newline='').write(t.replace(a,b))
PY
echo "plant: $1: $2 -> $3"
KN=${KN:-20000} bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat23/chk.sh'
cp /root/vu1h/n23_plant.bak "$F"
