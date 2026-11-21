#!/bin/bash
# gow2-iopn10: the regenerated iopn_smpd file (stub at the reader thread's entry 0x6cdc) into both Switch input sets
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
for d in /root/g2sw/inputs /root/g2sw/inputs-iopn6; do
  [ -f "$d/iopn/iopn_smpd_irx_4cd00.cpp.pre-gow2-iopn10" ] || cp -a "$d/iopn/iopn_smpd_irx_4cd00.cpp" "$d/iopn/iopn_smpd_irx_4cd00.cpp.pre-gow2-iopn10"
  cp "$G2/ext/PS2Recomp-iop/ps2xIOP/src/native/iopn_smpd_irx_4cd00.cpp" "$d/iopn/"
  md5sum "$d"/iopn/iopn_*.cpp | cut -c1-12,34-
done
