#!/usr/bin/env bash
# Generated IOP code (ps2xIOP/src/native/iopn_*.cpp, gitignored) from this repo's sources, so that no build ships stale
# override stubs: a new line in tools/iop/native_overrides.txt changes the compiled IRX code (the stub hands over to the
# native handler there); an old iopn file silently runs the IRX code past it instead (the native piece is off).
#   1. the override list for the ext tree being built: lines with `since=<ext commit>` only if that commit is an
#      ancestor of IOPN_REV in the git repo IOPN_GIT (default: HEAD of the git tree holding <dir>; a tree without git
#      needs both, build_switch.sh passes ext/PS2Recomp + its BRANCH); an unknown commit stops the script;
#   2. generates the files with tools/iop/iopn_gen.py from port/iop_mods (the module dump) and that list into a cache
#      keyed by the md5 of iopn_gen.py, the list and port/iop_mods/* (regenerated only when one of them changed);
#   3. mode `copy <dir>`: puts them into <dir> (removes other iopn_*.cpp there), then compares every file;
#      mode `check <dir>`: only compares (exit 1 on any difference, missing or extra file).
# Exit 1 = mismatch (the build must stop). Used by tools/switch/build_switch.sh (every Switch build); for a PC build run
#   bash tools/iop/iopn_sync.sh copy ext/<worktree>/ps2xIOP/src/native     (or `check` to only verify)
# env: IOPN_GIT / IOPN_REV (above), IOPN_CACHE (default /root/g2sw/iopn-gen in WSL, else $TMP/iopn-gen), PYTHON
set -euo pipefail
MODE="${1:?usage: iopn_sync.sh copy|check <native dir>}"; DIR="${2:?usage: iopn_sync.sh copy|check <native dir>}"
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GEN="$REPO/tools/iop/iopn_gen.py"; TXT="$REPO/tools/iop/native_overrides.txt"; MODS="$REPO/port/iop_mods"
[ -f "$MODS/modules.txt" ] || { echo "error: no module dump $MODS (PS2X_IOP_DUMP_MODULES run)" >&2; exit 1; }
if [ -d /root/g2sw ]; then ROOTC="${IOPN_CACHE:-/root/g2sw/iopn-gen}"; else ROOTC="${IOPN_CACHE:-${TMP:-/tmp}/iopn-gen}"; fi
PY="${PYTHON:-$(command -v python3 >/dev/null 2>&1 && echo python3 || echo python)}"
mkdir -p "$ROOTC" "$DIR"
exec 9>"$ROOTC.lock"; command -v flock >/dev/null 2>&1 && flock 9   # parallel builds share the cache
G="${IOPN_GIT:-$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null || true)}"; R="${IOPN_REV:-HEAD}"
LIST="$ROOTC/list.$$"; trap 'rm -f "$LIST"' EXIT; : > "$LIST"; skipped=""
while IFS= read -r line; do
    since="$(echo "$line" | sed 's/#.*//' | grep -o 'since=[0-9a-f]*' | cut -d= -f2 || true)"
    if [ -n "$since" ]; then
        [ -n "$G" ] || { echo "error: iopn: $DIR is not in a git tree; set IOPN_GIT / IOPN_REV (needed for since= lines)" >&2; exit 1; }
        git -C "$G" cat-file -e "$since^{commit}" 2>/dev/null || { echo "error: iopn: since=$since unknown in $G" >&2; exit 1; }
        if ! git -C "$G" merge-base --is-ancestor "$since" "$R"; then skipped="$skipped $(echo "$line" | awk '{print $1":"$2}')"; continue; fi
    fi
    echo "$line" >> "$LIST"
done < <(tr -d '' < "$TXT")
[ -z "$skipped" ] || echo "iopn: $R of $G lacks the handler of:$skipped (no stub)"
KEY="$( (md5sum < "$GEN"; md5sum < "$LIST"; cd "$MODS" && md5sum ./*) | sed 's/ .*\// /' | md5sum | cut -c1-32)"
CACHE="$ROOTC/$KEY"
if [ ! -f "$CACHE/key" ]; then
    rm -rf "$CACHE.tmp"; mkdir -p "$CACHE.tmp"
    IOPN_OVERRIDES="$LIST" "$PY" -I "$GEN" "$MODS" "$CACHE.tmp" > "$CACHE.tmp/gen.log"
    echo "$KEY" > "$CACHE.tmp/key"
    rm -rf "$CACHE"; mv "$CACHE.tmp" "$CACHE"
    echo "iopn: regenerated ($(ls "$CACHE"/iopn_*.cpp | wc -l) files, key ${KEY:0:12})"
    ls -dt "$ROOTC"/*/ | tail -n +4 | xargs -r rm -rf   # keep the 3 newest variants
fi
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
