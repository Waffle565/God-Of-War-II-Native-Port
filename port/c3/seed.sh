#!/usr/bin/env bash
# gow2-c3: seed worktree ext/PS2Recomp-c3 (branch gow2-c3 off gow2-switch 99d7b3c) from ext/PS2Recomp-cmp (read only):
# ignored generated files + build folder (mtimes kept), tracked files equal to cmp's get cmp's mtime, paths rewritten
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-cmp"; B="$E/PS2Recomp-c3"
cd "$A"
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/c3/seed.py" "$B/out/build"
echo SEED_DONE
