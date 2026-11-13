#!/bin/bash
# gow2-nat27: own harness copy (worktree ext/PS2Recomp-nat27, branch gow2-nat27; /root/g2pk27, harness pkx27 / pka27).
# SRC=head: the ext worktree's committed HEAD (git archive) + OVERLAY files (paths relative to the worktree) from the
# worktree; SRC=wt (default): the whole worktree. usage (WSL root): sync.sh [program ...]  (ARCH=arm -> pka27)
set -e
WT='/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-nat27'
P='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
ARCH=${ARCH:-x86}; [ "$ARCH" = arm ] && HN=${HN:-pka27} || HN=${HN:-pkx27}
D=${D:-/root/g2pk27} # (D / HN overridable: a second copy for a check while full.sh runs)
mkdir -p $D
if [ "${SRC:-wt}" = head ]; then
  # the tar: made on the Windows side (the worktree's .git points at a Windows path): head.sh
  rm -rf $D.new && mkdir -p $D.new && tar -xf "${TAR:-/mnt/c/Users/lovas/Claude/God Of War II/port/nat27/head.tar}" -C $D.new
  for o in $OVERLAY; do cp "$WT/$o" "$D.new/$o"; done
  rsync -rlc --delete $D.new/ $D/ && rm -rf $D.new
else
  rsync -rlc --delete --exclude .git --exclude dk_work "$WT/" $D/
fi
touch $D/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp
JOBS=2 bash "$P/../harness/build.sh" $ARCH $HN $D /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/sync_$HN.log 2>&1
if grep -q "error" /root/vu1h/sync_$HN.log; then grep -E "error" /root/vu1h/sync_$HN.log | head -20; echo "HARNESS BUILD FAILED"; exit 1; fi
for p in "$@"; do bash "$P/build.sh" $ARCH $HN $p 2>&1 | grep -E "error|^-rwx" | head -20; done
