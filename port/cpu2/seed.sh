#!/usr/bin/env bash
# cpu2-chk (copy of port/pwr/seed.sh): seed worktree ext/PS2Recomp-cpu2 (gow2-cpu2 b749749 = gow2-irxfix + DRAWCACHE, W1a, VIF-a, OREF)
# from ext/PS2Recomp-comb10 (read only): ignored generated files + out/build, tracked files equal to comb10 get its mtime, paths rewritten (port/comb8/seed.py).
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-comb10"; B="$E/PS2Recomp-cpu2"
# done = the marker (a seed cut short leaves no marker and is redone from scratch: copies are idempotent)
[ -f "$B/out/.seeded" ] && { echo "already seeded"; exit 0; }
rm -rf "$B/out/build"
cd "$A"
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/comb8/seed.py" "$B/out/build" PS2Recomp-comb10 PS2Recomp-cpu2
touch "$B/out/.seeded"
echo SEED_DONE
