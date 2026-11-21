#!/usr/bin/env bash
# gpu-gs3 (gow2-part): worktree ext/PS2Recomp-part (branch gow2-part off gow2-gpuk) seeded from ext/PS2Recomp-gpu17 (read only):
# its ignored generated files + build folder (mtimes kept), CMake / tlog paths rewritten
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-gpu17"; B="$E/PS2Recomp-part"
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 20 ] && { echo "C: < 20 GB, stop"; exit 1; }
cd "$A"; [ -d "$B" ] || git worktree add -b gow2-part "$B" gow2-gpuk
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/part/seed.py" "$B/out/build"
echo SEED_DONE
