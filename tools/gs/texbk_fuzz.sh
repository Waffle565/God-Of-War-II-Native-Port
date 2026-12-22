#!/bin/bash
# gow2-tex: build + run tools/gs/texbk_fuzz.cpp (WSL host g++) against an ext worktree's GSTextureStore.
# usage (WSL): bash tools/gs/texbk_fuzz.sh <ext worktree> [steps] [seed]
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RT="$1/ps2xRuntime"
OUT="${TMPDIR:-/tmp}/texbk_fuzz.$$"
g++ -std=gnu++20 -O1 -g -w -I"$RT/include" -I"$RT/src/lib" -I"$RT/src/lib/gs" -I"$RT/src/lib/gs/gpu" \
    "$HERE/texbk_fuzz.cpp" "$RT/src/lib/gs/gpu/gs_texture_store.cpp" "$RT/src/lib/gs/gs_swizzle.cpp" "$RT/src/lib/gs/ps2_gs_memory.cpp" \
    -o "$OUT"
"$OUT" "${2:-20000}" "${3:-1}"
rc=$?
rm -f "$OUT"
exit $rc
