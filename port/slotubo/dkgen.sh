#!/usr/bin/env bash
# perf-slotubo: regenerate the deko3d table (tools/switch/dk_shaders.py: uam in WSL) for ext gow2-slotubo, under the heavy build lock
set -e
ROOT="/c/Users/lovas/Claude/God Of War II"; cd "$ROOT"
source "$ROOT/port/hw/build_lock.sh"
build_lock_wait "perf-slotubo (deko3d table, uam in WSL)" 14400 || exit 1
trap build_lock_release EXIT
E=ext/PS2Recomp-gpucut
[ "$(git -C $E rev-parse --abbrev-ref HEAD)" = gow2-slotubo ] || { echo "worktree not on gow2-slotubo"; exit 1; }
python -I tools/switch/dk_shaders.py $E $E/switch/dk_variant_keys.txt $E/ps2xRuntime/src/lib/gs/gpu/gs_dk_shaders_gen.cpp > port/slotubo/dkgen.log 2>&1
tail -5 port/slotubo/dkgen.log
MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash -c "sync; echo 1 > /proc/sys/vm/drop_caches" 2>/dev/null || true
