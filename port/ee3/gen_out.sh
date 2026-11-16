#!/bin/bash
# gow2-ee3: run the gow2-ee3 recompiler (port/ee3/build_recomp.sh) on port/recomp.toml into /root/ee3-out-<tag>
# usage (WSL root): gen_out.sh <tag> [extra [general] toml lines...]   e.g. gen_out.sh rl "register_locals = true"
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
T=$1; shift
O=/root/ee3-out-$T
rm -rf $O; mkdir -p $O
cd "$G2"
python3 - "$O" "$@" > $O.toml <<'PY'
import sys
o, extra = sys.argv[1], sys.argv[2:]
t = open('port/recomp.toml').read().replace('output = "port/output/"', 'output = "%s/"' % o, 1)
t = t.replace('[general]\n', '[general]\n' + ''.join(x + '\n' for x in extra), 1)
sys.stdout.write(t)
PY
/root/ee3-recomp-build/ps2xRecomp/ps2_recomp $O.toml > $O.log 2>&1 || { tail -20 $O.log; exit 1; }
ls $O | wc -l
