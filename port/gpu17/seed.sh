#!/usr/bin/env bash
# gow2-gpu17: seed ext/PS2Recomp-gpu17 from ext/PS2Recomp-gpu7 (ignored generated files + build folder, mtimes kept)
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-gpu7"; B="$E/PS2Recomp-gpu17"
cd "$A"
git status --short --ignored | grep '^!!' | sed 's/^!! //' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "$(dirname "$0")/seed.py" "$B/out/build" 2>/dev/null || python "/c/Users/lovas/Claude/God Of War II/port/gpu17/seed.py" "$B/out/build"
echo SEED_DONE
