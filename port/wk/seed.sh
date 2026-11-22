#!/usr/bin/env bash
# gpu-wk: seed worktree ext/PS2Recomp-wk (branch gow2-wk off gow2-mile 2040b40) from ext/PS2Recomp-gen
# (read only): its ignored generated files + build folder (mtimes kept), CMake / tlog paths rewritten
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-gen"; B="$E/PS2Recomp-wk"
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 20 ] && { echo "C: < 20 GB, stop"; exit 1; }
cd "$A"; [ -d "$B" ] || git worktree add -b gow2-wk "$B" 2040b40
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/wk/seed.py" "$B/out/build"
echo SEED_DONE
