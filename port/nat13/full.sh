#!/bin/bash
# gow2-nat13: fullcheck x86 then aarch64 (sync each; never two syncs at once). usage (WSL root): full.sh [x86|arm|both]
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
W=${1:-both}
if [ "$W" != arm ]; then
  echo "#### x86"; bash "$H/sync.sh" pktcheck reccheck kself > /root/vu1h/nat13_s86.log 2>&1 || { tail -20 /root/vu1h/nat13_s86.log; exit 1; }
  bash "$H/fullcheck.sh" 2>&1 | grep -E "^#|^== |ok:|FAIL|reccheck lines|kcheck-bad" | sed -E 's/\[vu1pkt\] runs.*kernels/kernels/'
fi
if [ "$W" != x86 ]; then
  echo "#### arm"; ARCH=arm HN=pka bash "$H/sync.sh" pktcheck reccheck kself > /root/vu1h/nat13_sarm.log 2>&1 || { tail -20 /root/vu1h/nat13_sarm.log; exit 1; }
  ARCH=arm HN=pka bash "$H/fullcheck.sh" 2>&1 | grep -E "^#|^== |ok:|FAIL|reccheck lines|kcheck-bad" | sed -E 's/\[vu1pkt\] runs.*kernels/kernels/'
fi
