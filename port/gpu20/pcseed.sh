#!/usr/bin/env bash
# gow2-gpu20: seed the PC build of ext/PS2Recomp-gpu20 once from ext/PS2Recomp-gpu7 (read only): the generated inputs that
# are not in git (runner sources, recompiled headers) and the build folder (_deps), CMake paths rewritten
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT/ext"
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 20 ] && { echo "C: < 20 GB, stop"; exit 1; }
S=PS2Recomp-gpu7; D=PS2Recomp-gpu20
(cd $S && git ls-files --others --ignored --exclude-standard ps2xRuntime/src/runner ps2xRuntime/include) | while read -r f; do mkdir -p "$D/$(dirname "$f")"; cp -p "$S/$f" "$D/$f"; done
mkdir -p $D/out && cp -a $S/out/build $D/out/build
cd $D/out/build
grep -rlI --include=*.txt --include=*.cmake --include=*.vcxproj --include=*.filters --include=*.slnx "PS2Recomp-gpu7" . | while read -r f; do sed -i "s/PS2Recomp-gpu7/PS2Recomp-gpu20/g" "$f"; done
find . -name "*.tlog" -delete
echo SEED_DONE
