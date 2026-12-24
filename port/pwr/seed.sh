#!/usr/bin/env bash
# gow2-pwr (copy of port/comb10/seed.sh): seed worktree ext/PS2Recomp-pwr (gow2-pwr = gow2-comb10 3bffa1f + the Switch-only
# power code) from ext/PS2Recomp-comb10 (read only): ignored generated files + out/build (mtimes kept), tracked files equal
# to comb10's get comb10's mtime, paths rewritten (port/comb8/seed.py). Then only the changed files rebuild.
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-comb10"; B="$E/PS2Recomp-pwr"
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
python "/c/Users/lovas/Claude/God Of War II/port/comb8/seed.py" "$B/out/build" PS2Recomp-comb10 PS2Recomp-pwr
touch "$B/out/.seeded"
echo SEED_DONE
