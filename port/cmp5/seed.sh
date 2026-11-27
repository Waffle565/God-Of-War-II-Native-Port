#!/usr/bin/env bash
# gow2-cmp5: seed worktree ext/PS2Recomp-af (now branch gow2-cmp5 off gow2-sh 5862bb0) from ext/PS2Recomp-gen (read only), as port/af/seed.sh:
# its ignored generated files + build folder (tar: mtimes kept), tracked files equal to gen's get gen's mtime (seed_mtime.py),
# CMake / tlog paths rewritten (seed.py). Same result as port/gen/seed.sh, without one cp per file.
set -e
E="/c/Users/lovas/Claude/God Of War II/ext"; A="$E/PS2Recomp-gen"; B="$E/PS2Recomp-af"
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 20 ] && { echo "C: < 20 GB, stop"; exit 1; }
L="$(mktemp)"; trap 'rm -f "$L"' EXIT
cd "$A"; git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' > "$L"
tar -cf - -T "$L" | (cd "$B" && tar -xf -); echo copied_ignored $(wc -l < "$L")
mkdir -p "$B/out"; tar -cf - out/build | (cd "$B" && tar -xf -); echo copied_build
python "/c/Users/lovas/Claude/God Of War II/port/af/seed_mtime.py" "$A" "$B"
python "/c/Users/lovas/Claude/God Of War II/port/af/seed.py" "$B/out/build"
echo SEED_DONE
