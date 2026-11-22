#!/usr/bin/env bash
# gpu-part2 (gow2-part2): worktree ext/PS2Recomp-part2 (branch gow2-part2 off gow2-gen f4dd2e5) seeded from ext/PS2Recomp-part (read only):
# its ignored generated files + build folder (mtimes kept), CMake / tlog paths rewritten
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-part"; B="$E/PS2Recomp-part2"
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 20 ] && { echo "C: < 20 GB, stop"; exit 1; }
cd "$A"; [ -d "$B" ] || git worktree add -b gow2-part2 "$B" f4dd2e5
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/part2/seed.py" "$B/out/build"
echo SEED_DONE
