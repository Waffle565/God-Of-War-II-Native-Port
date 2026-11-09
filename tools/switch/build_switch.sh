#!/usr/bin/env bash
# WSL (root): builds the GoW II Switch runner (docs/switch.md). Separate from GoW1's tree (/root/src-mlang) and build
# folder: nothing here reads or writes them.
#   1. exports ext branch gow2-switch (ext/PS2Recomp, any worktree) into SRC (default /root/src-gow2), rsync -c without
#      times so unchanged files keep theirs (incremental builds);
#   2. overlays the generated game code from INPUTS (default /root/g2sw/inputs: runner/, iopn/, vu1pregen/), a snapshot
#      of a working PC build (SNAP=1 refreshes it from ext/PS2Recomp's runner, native IOP and out/build VU1 folders);
#   3. runs switch/build.sh with the GoW II settings into BUILD_DIR (default /root/gow2-switch-build).
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/.../God Of War II/tools/switch/build_switch.sh"
# env: JOBS (default 10: ~6 GB), BRANCH (default gow2-switch), SNAP=1, CLEAN=1
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
EXT="$REPO/ext/PS2Recomp"
SRC="${SRC:-/root/src-gow2}"
INPUTS="${INPUTS:-/root/g2sw/inputs}"
BRANCH="${BRANCH:-gow2-switch}"
export BUILD_DIR="${BUILD_DIR:-/root/gow2-switch-build}"
export JOBS="${JOBS:-10}"

if [ "${SNAP:-0}" = "1" ]; then
    rm -rf "$INPUTS"; mkdir -p "$INPUTS/runner" "$INPUTS/iopn" "$INPUTS/vu1pregen"
    cp -a "$EXT/ps2xRuntime/src/runner/." "$INPUTS/runner/"
    # sync_runner.sh puts port/output's headers into ps2xRuntime/include (the runner folder may hold stale copies)
    mkdir -p "$INPUTS/include"
    cp -a "$EXT/ps2xRuntime/include/ps2_recompiled_functions.h" "$EXT/ps2xRuntime/include/ps2_recompiled_stubs.h" "$INPUTS/include/"
    cp -a "$EXT"/ps2xIOP/src/native/iopn_*.cpp "$INPUTS/iopn/"
    cp -a "$EXT/out/build/ps2xRuntime/vu1_generado" "$EXT/out/build/ps2xRuntime/vu1n_generado" "$INPUTS/vu1pregen/"
fi
[ -f "$INPUTS/runner/register_functions.cpp" ] && [ -f "$INPUTS/include/ps2_recompiled_functions.h" ] ||{ echo "error: no runner snapshot in $INPUTS (SNAP=1)" >&2; exit 1; }

STAGE="$(mktemp -d /root/g2sw/stage.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
git -C "$EXT" archive "$BRANCH" | tar -x -C "$STAGE"
cp -a "$INPUTS/runner/." "$STAGE/ps2xRuntime/src/runner/"
cp -a "$INPUTS"/iopn/iopn_*.cpp "$STAGE/ps2xIOP/src/native/"
for h in ps2_recompiled_functions.h ps2_recompiled_stubs.h; do
    cp -a "$INPUTS/include/$h" "$STAGE/ps2xRuntime/include/$h"
    cp -a "$INPUTS/include/$h" "$STAGE/ps2xRuntime/src/runner/$h"
done
mkdir -p "$SRC"
# no -t: git archive stamps every file with the commit time, so copying times would rebuild everything; unchanged files
# (same checksum) keep their old times, changed ones get the current time
rsync -rlpc --delete "$STAGE/" "$SRC/"
echo "source: $BRANCH $(git -C "$EXT" rev-parse --short "$BRANCH") -> $SRC"

cd "$SRC"
VU1_PREGEN="$INPUTS/vu1pregen" \
BOOT_ELF="sdmc:/switch/gow2/disc-usa/SCUS_974.81" \
APP_DIR="sdmc:/switch/gow2" \
DISC_ELF="SCUS_974.81" \
    bash ./switch/build.sh
ls -la "$BUILD_DIR/ps2xRuntime/ps2EntryRunner.elf"
