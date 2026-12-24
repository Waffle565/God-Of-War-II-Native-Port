#!/usr/bin/env bash
# NOTE (gow2-disk 2026-12-24): the worktree ext/PS2Recomp-snd was removed (branch gow2-snd kept, merged into gow2-comb10).
# Before seed.sh / pcbuild.sh recreate it: git -C ext/PS2Recomp worktree add ../PS2Recomp-snd gow2-snd (from the repo root).
# gow2-pcq2: copy of port/comb8/seed.sh: seed ext/PS2Recomp-snd (gow2-snd, off gow2-comb8 fb1ab6b) from ext/PS2Recomp-comb8
# gow2-comb8 (copy of port/c3/seed.sh): seed worktree ext/PS2Recomp-comb8 (gow2-comb8 = gow2-comb4 e0079f4 + iopnat +
# vu1vis) from ext/PS2Recomp-gen (gow2-comb4 e0079f4, its out/build = bin_fix3's; read only): ignored generated files +
# build folder (mtimes kept), tracked files equal to gen's get gen's mtime, paths rewritten. Then only the merged
# branches' files rebuild.
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-comb8"; B="$E/PS2Recomp-snd"
[ -d "$B/out/build" ] && { echo "already seeded"; exit 0; }
cd "$A"
git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
  mkdir -p "$B/$(dirname "$p")"; cp -a "$A/$p" "$B/$(dirname "$p")/"; done
echo copied_ignored
mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
cd "$B"; git ls-files | while read -r p; do cmp -s "$A/$p" "$B/$p" && touch -r "$A/$p" "$B/$p"; done
echo mtimes
python "/c/Users/lovas/Claude/God Of War II/port/comb8/seed.py" "$B/out/build" PS2Recomp-comb8 PS2Recomp-snd
echo SEED_DONE
