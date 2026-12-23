#!/usr/bin/env bash
# gow2-shuf (copy of port/comb9/seed.sh): seed worktree ext/PS2Recomp-shuf (gow2-shuf, off gow2-comb9 6dde917) from
# ext/PS2Recomp-comb9 (read only): ignored generated files + out/build, mtimes of equal tracked files, paths rewritten.
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-comb9"; B="$E/PS2Recomp-shuf"
[ -d "$B/out/build" ] && { echo "already seeded"; exit 0; }
cd "$A"
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/comb8/seed.py" "$B/out/build" PS2Recomp-comb9 PS2Recomp-shuf
echo SEED_DONE
