#!/bin/bash
# gow2-nat26: sync (own worktree -> /root/g2pk26) + fullcheck.sh per arch on pkx26 / pka26, env (e.g. GOW_VU1PKT_CARRYPOISON=1) for every check.
# usage (WSL root): full.sh <x86|arm|both> [env...]
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'; S='/mnt/c/Users/lovas/Claude/God Of War II/port/nat26/sync.sh'
W=$1; shift; [ $# -gt 0 ] && export "$@"
if [ "$W" != arm ]; then
  echo "#### x86"; bash "$S" pktcheck reccheck kself > /root/vu1h/n26_s86.log 2>&1 || { tail -20 /root/vu1h/n26_s86.log; exit 1; }
  HN=pkx26 bash "$H/fullcheck.sh" 2>&1 | grep -E "^#|^== |ok:|FAIL|reccheck lines|kcheck-bad" | sed -E 's/\[vu1pkt\] runs.*kernels/kernels/' | cut -c1-300
fi
if [ "$W" != x86 ]; then
  echo "#### arm"; ARCH=arm bash "$S" pktcheck reccheck kself > /root/vu1h/n26_sarm.log 2>&1 || { tail -20 /root/vu1h/n26_sarm.log; exit 1; }
  ARCH=arm HN=pka26 bash "$H/fullcheck.sh" 2>&1 | grep -E "^#|^== |ok:|FAIL|reccheck lines|kcheck-bad" | sed -E 's/\[vu1pkt\] runs.*kernels/kernels/' | cut -c1-300
fi
