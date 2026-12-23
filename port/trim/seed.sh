#!/usr/bin/env bash
# gow2-trim (copy of port/comb10/seed.sh): seed worktree ext/PS2Recomp-trim (gow2-trim = gow2-comb10 a09a0fe + the worker trims
# ) from ext/PS2Recomp-comb10 (a09a0fe; its out/build = comb9 6dde917's objects seeded by port/comb10/seed.sh; read only): ignored generated
# files + out/build (mtimes kept; not out/build_noirx), tracked files equal to comb8's get comb8's mtime, paths rewritten
# (port/comb8/seed.py). Then only the merged branches' files rebuild.
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-comb10"; B="$E/PS2Recomp-trim"
[ -d "$B/out/build" ] && { echo "already seeded"; exit 0; }
cd "$A"
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/comb8/seed.py" "$B/out/build" PS2Recomp-comb10 PS2Recomp-trim
echo SEED_DONE
