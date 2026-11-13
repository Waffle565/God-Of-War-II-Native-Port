#!/bin/bash
# gow2-pkt: copy the gow2-switch worktree to /root/g2pk and rebuild the x86 harness pkx (2 compiles at once) + a pkt program.
# usage (WSL root): sync.sh [program ...]   (fullcheck.sh needs: pktcheck reccheck kself)   (ARCH=arm HN=pka for the aarch64 build)
set -e
WT=${WT:-'/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-switch'} # gow2-nat19: WT / CP (copy dir) overridable
[ -d "$WT/ps2xRuntime" ] || { echo "no worktree"; exit 1; }
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCH=${ARCH:-x86}; HN=${HN:-pkx}
CP=${CP:-/root/g2pk}
mkdir -p $CP
rsync -rlc --delete --exclude .git --exclude dk_work "$WT/" $CP/
touch $CP/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp # the .inl files are not tracked as dependencies
JOBS=2 bash "$HERE/../harness/build.sh" $ARCH $HN $CP /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/sync_$HN.log 2>&1
if grep -q "error" /root/vu1h/sync_$HN.log; then grep -E "error" /root/vu1h/sync_$HN.log | head -20; echo "HARNESS BUILD FAILED (log /root/vu1h/sync_$HN.log)"; exit 1; fi
grep -E "^-rwx" /root/vu1h/sync_$HN.log
for p in "$@"; do bash "$HERE/build.sh" $ARCH $HN $p 2>&1 | grep -E "error|^-rwx" | head -20; done
