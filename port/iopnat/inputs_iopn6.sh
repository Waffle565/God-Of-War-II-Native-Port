#!/bin/bash
# gow2-iopn6: /root/g2sw/inputs/iopn <- this branch's regenerated iopn files (old ones kept in iopn.pre-gow2-iopn6)
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root/g2sw/inputs
[ -d iopn.pre-gow2-iopn6 ] || cp -a iopn iopn.pre-gow2-iopn6
cp "$G2"/ext/PS2Recomp-iop/ps2xIOP/src/native/iopn_*.cpp iopn/
md5sum iopn/*.cpp | cut -c1-12,34-
