#!/usr/bin/env bash
# perf-shufuse: fresh deko3d table (tools/switch/dk_shaders.py: uam in WSL) of ext gow2-shufuse into the scratch file $1,
# under the heavy build lock; then port/shufuse/dkmerge.py adds only the shuffuse family to the committed table
set -e
ROOT="/c/Users/lovas/Claude/God Of War II"; cd "$ROOT"
OUT="$1"; [ -n "$OUT" ] || { echo "usage: dkgen.sh <fresh table path>"; exit 1; }
source "$ROOT/port/hw/build_lock.sh"
build_lock_wait "perf-shufuse (deko3d table, uam in WSL)" 14400 || exit 1
trap build_lock_release EXIT
E=ext/PS2Recomp-gpucut
[ "$(git -C $E rev-parse --abbrev-ref HEAD)" = gow2-shufuse ] || { echo "worktree not on gow2-shufuse"; exit 1; }
python -I tools/switch/dk_shaders.py $E $E/switch/dk_variant_keys.txt "$OUT" > port/shufuse/dkgen.log 2>&1
tail -3 port/shufuse/dkgen.log
MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash -c "sync; echo 1 > /proc/sys/vm/drop_caches" 2>/dev/null || true
