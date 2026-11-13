#!/usr/bin/env bash
# Generated IOP code (ps2xIOP/src/native/iopn_*.cpp, gitignored) from this repo's sources, so that no build ships stale
# override stubs: a new line in tools/iop/native_overrides.txt changes the compiled IRX code (the stub hands over to the
# native handler there); an old iopn file silently runs the IRX code past it instead (the native piece is off).
#   1. generates the files with tools/iop/iopn_gen.py from port/iop_mods (the module dump) into a cache keyed by the
#      md5 of iopn_gen.py, native_overrides.txt and port/iop_mods/* (regenerated only when one of them changed);
#   2. mode `copy <dir>`: puts them into <dir> (removes other iopn_*.cpp there), then compares every file;
#      mode `check <dir>`: only compares (exit 1 on any difference, missing or extra file).
# Exit 1 = mismatch (the build must stop). Used by tools/switch/build_switch.sh (every Switch build); for a PC build run
#   bash tools/iop/iopn_sync.sh copy ext/<worktree>/ps2xIOP/src/native     (or `check` to only verify)
# env: IOPN_CACHE (default /root/g2sw/iopn-gen in WSL, else $TMP/iopn-gen), PYTHON (default python3, else python)
set -euo pipefail
MODE="${1:?usage: iopn_sync.sh copy|check <native dir>}"; DIR="${2:?usage: iopn_sync.sh copy|check <native dir>}"
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GEN="$REPO/tools/iop/iopn_gen.py"; TXT="$REPO/tools/iop/native_overrides.txt"; MODS="$REPO/port/iop_mods"
[ -f "$MODS/modules.txt" ] || { echo "error: no module dump $MODS (PS2X_IOP_DUMP_MODULES run)" >&2; exit 1; }
if [ -d /root/g2sw ]; then CACHE="${IOPN_CACHE:-/root/g2sw/iopn-gen}"; else CACHE="${IOPN_CACHE:-${TMP:-/tmp}/iopn-gen}"; fi
PY="${PYTHON:-$(command -v python3 >/dev/null 2>&1 && echo python3 || echo python)}"
mkdir -p "$(dirname "$CACHE")"
exec 9>"$CACHE.lock"; command -v flock >/dev/null 2>&1 && flock 9   # parallel builds share the cache
KEY="$( (md5sum "$GEN" "$TXT"; cd "$MODS" && md5sum ./*) | sed 's/ .*\// /' | md5sum | cut -c1-32)"
if [ "$(cat "$CACHE/key" 2>/dev/null || true)" != "$KEY" ]; then
    rm -rf "$CACHE.tmp"; mkdir -p "$CACHE.tmp"
    "$PY" -I "$GEN" "$MODS" "$CACHE.tmp" > "$CACHE.tmp/gen.log"
    echo "$KEY" > "$CACHE.tmp/key"
    rm -rf "$CACHE"; mv "$CACHE.tmp" "$CACHE"
    echo "iopn: regenerated ($(ls "$CACHE"/iopn_*.cpp | wc -l) files, key ${KEY:0:12})"
fi
mkdir -p "$DIR"
if [ "$MODE" = copy ]; then
    for f in "$DIR"/iopn_*.cpp; do [ -e "$f" ] && [ ! -e "$CACHE/$(basename "$f")" ] && rm -f "$f"; done
    for f in "$CACHE"/iopn_*.cpp; do cmp -s "$f" "$DIR/$(basename "$f")" || cp "$f" "$DIR/"; done
elif [ "$MODE" != check ]; then
    echo "error: mode $MODE (copy|check)" >&2; exit 1
fi
bad=0
for f in "$CACHE"/iopn_*.cpp; do cmp -s "$f" "$DIR/$(basename "$f")" || { echo "error: $DIR/$(basename "$f") differs from the generated one (or is missing)" >&2; bad=1; }; done
for f in "$DIR"/iopn_*.cpp; do [ -e "$f" ] && [ ! -e "$CACHE/$(basename "$f")" ] && { echo "error: extra $f" >&2; bad=1; }; done
[ $bad = 0 ] || { echo "error: iopn files stale (bash tools/iop/iopn_sync.sh copy <dir> regenerates them)" >&2; exit 1; }
echo "iopn: $(ls "$CACHE"/iopn_*.cpp | wc -l) files = generated (key ${KEY:0:12})"
