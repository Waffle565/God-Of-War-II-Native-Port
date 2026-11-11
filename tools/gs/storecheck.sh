#!/usr/bin/env bash
# WSL / Linux: build and run tools/gs/storecheck.cpp against an ext worktree's GS store.
# usage: tools/gs/storecheck.sh <ext worktree> [seeds] [ops]
set -euo pipefail
EXT="$1"; SEEDS="${2:-8}"; OPS="${3:-3000}"
OUT="${TMPDIR:-/tmp}/storecheck"
R="$EXT/ps2xRuntime"
g++ -std=c++20 -O2 -g -I"$R/include" -I"$R/src/lib" -I"$R/src/lib/gs" "$(dirname "$0")/storecheck.cpp" \
    "$R/src/lib/gs/gpu/gs_texture_store.cpp" "$R/src/lib/gs/gs_swizzle.cpp" "$R/src/lib/gs/ps2_gs_memory.cpp" -o "$OUT"
fail=0
for s in $(seq 1 "$SEEDS"); do
    log="$("$OUT" "$s" "$OPS" 2>&1)"
    n=$(grep -c "gs-store-check" <<<"$log" || true)
    echo "$(tail -1 <<<"$log") | $(grep "\[gs-store\] records" <<<"$log" | tail -1 | sed 's/.*check: //')"
    if [ "$n" != "0" ]; then fail=1; grep "gs-store-check" <<<"$log" | head -5; fi
done
exit $fail
