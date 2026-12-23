#!/usr/bin/env bash
# gow2-iopnat3 (copy of port/comb8/seed.sh): seed worktree ext/PS2Recomp-iopnat3 (gow2-iopnat3 off gow2-comb8 fb1ab6b) from
# ext/PS2Recomp-comb8 (fb1ab6b, its out/build = port/comb8/bin's; read only): ignored generated files + build folder
# (mtimes kept), tracked files equal to comb8's get comb8's mtime, paths rewritten. Then only the changed files rebuild.
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-comb8"; B="$E/PS2Recomp-iopnat3"
[ -d "$B/out/build" ] && { echo "already seeded"; exit 0; }
cd "$A"
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/comb8/seed.py" "$B/out/build" PS2Recomp-comb8 PS2Recomp-iopnat3
echo SEED_DONE
