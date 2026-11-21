#!/usr/bin/env bash
# gow2-gpu25 (copy of port/gpu20/pcseed.sh): seed the PC build of ext/PS2Recomp-gpu20 once from ext/PS2Recomp-iop (read only): the generated inputs that
# are not in git (runner sources, recompiled headers) and the build folder (_deps), CMake paths rewritten
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT/ext"
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 20 ] && { echo "C: < 20 GB, stop"; exit 1; }
S=PS2Recomp-iop; D=PS2Recomp-gpu20
# generated inputs are already in the worktree (kept by the tidy pass)
mkdir -p $D/out && cp -a $S/out/build $D/out/build
cd $D/out/build
grep -rlI --include=*.txt --include=*.cmake --include=*.vcxproj --include=*.filters --include=*.slnx "PS2Recomp-iop" . | while read -r f; do sed -i "s/PS2Recomp-iop/PS2Recomp-gpu20/g" "$f"; done
find . -name "*.tlog" -prune -exec rm -rf {} +
echo SEED_DONE
