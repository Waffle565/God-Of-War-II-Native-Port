#!/usr/bin/env bash
# gpu-gen (gow2-gen): worktree ext/PS2Recomp-gen (branch gow2-gen off gow2-part 0320f3b = gow2-gpuk 4e8da71 + particles) seeded from ext/PS2Recomp-part (read only):
# its ignored generated files + build folder (mtimes kept), CMake / tlog paths rewritten
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-part"; B="$E/PS2Recomp-gen"
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 20 ] && { echo "C: < 20 GB, stop"; exit 1; }
cd "$A"; [ -d "$B" ] || git worktree add -b gow2-gen "$B" gow2-part
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/gen/seed.py" "$B/out/build"
echo SEED_DONE
