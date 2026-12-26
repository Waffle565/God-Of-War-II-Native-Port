#!/usr/bin/env bash
# WSL (root): input guard of the GoW II Switch build (docs/frozen-source-audit.md "Build guard"). build_switch.sh runs
# `inputs_guard.sh check "$INPUTS"` before it copies anything from the frozen runner snapshot; any mismatch stops the
# build. Two checks:
#   1. manifest: md5 of every file under $INPUTS (runner/, include/, vu1pregen/; NOT iopn*/ = regenerated and checked
#      by tools/iop/iopn_sync.sh, NOT runner/gow2_overrides.cpp = check 2) must equal the list in
#      tools/switch/manifests/<basename $INPUTS>.md5 (same files, no extra, no missing). No manifest = stop.
#   2. runner/gow2_overrides.cpp must equal port/overrides/gow2_overrides.cpp at the snapshot's base commit
#      (tools/switch/manifests/<name>.overrides: line `base <commit>`) + the snapshot's EE-native include tail
#      (lines `tail <text>`, appended in order), CR/LF-normalised, then each patch named in GOW2_OVR_PATCHES
#      (space-separated, repo-relative; e.g. port/irxwarp/warp_hook.patch for the warp test builds) applied with
#      `patch` in the given order, exactly as the build script that overlays the snapshot applies it. Nothing else may
#      differ. The allowed differences are therefore: the include tail (always) and the patches the build names.
# usage: inputs_guard.sh check <INPUTS> | inputs_guard.sh write <INPUTS> <base-commit>  (write: only after checking the
#        snapshot by hand; it records the snapshot as it is now and the overrides base, and fails if check 2 fails)
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MODE="$1"; INPUTS="$2"
NAME="$(basename "$INPUTS")"
MDIR="$REPO/tools/switch/manifests"
MANIFEST="$MDIR/$NAME.md5"; OVRSPEC="$MDIR/$NAME.overrides"
OVR_REL=runner/gow2_overrides.cpp
fail() { echo "inputs-guard: FAIL ($NAME): $*" >&2; exit 1; }

list_md5() {   # sorted "md5  relpath" of every guarded file
    (cd "$INPUTS" && find runner include vu1pregen -type f ! -path "$OVR_REL" -print0 | LC_ALL=C sort -z | xargs -0 md5sum)
}

expected_overrides() {   # $1 = output file
    local base out="$1"; base="$(awk '$1=="base"{print $2}' "$OVRSPEC")"
    [ -n "$base" ] || fail "no 'base' line in $OVRSPEC"
    git -c safe.directory='*' -C "$REPO" show "$base:port/overrides/gow2_overrides.cpp" | tr -d '\r' > "$out"
    sed -n 's/^tail //p; s/^tail$//p' "$OVRSPEC" >> "$out"
    local p
    for p in ${GOW2_OVR_PATCHES:-}; do
        [ -f "$REPO/$p" ] || fail "allowed patch $p not found"
        patch -s --no-backup-if-mismatch "$out" < "$REPO/$p" || fail "allowed patch $p does not apply to the expected gow2_overrides.cpp"
        echo "inputs-guard: allowed patch $p"
    done
}

check_overrides() {
    [ -f "$OVRSPEC" ] || fail "no $OVRSPEC (expected base of gow2_overrides.cpp)"
    local tmp; tmp="$(mktemp)"
    expected_overrides "$tmp"
    if ! diff -q "$tmp" <(tr -d '\r' < "$INPUTS/$OVR_REL") >/dev/null; then
        diff "$tmp" <(tr -d '\r' < "$INPUTS/$OVR_REL") | head -20 >&2 || true
        rm -f "$tmp"; fail "$OVR_REL differs from port/overrides @ base + include tail + [${GOW2_OVR_PATCHES:-no patches}]"
    fi
    rm -f "$tmp"
}

case "$MODE" in
check)
    [ -f "$MANIFEST" ] || fail "no manifest $MANIFEST: an unknown snapshot is not built (write one only after checking it)"
    if ! diff -q "$MANIFEST" <(list_md5) >/dev/null; then
        diff "$MANIFEST" <(list_md5) | head -20 >&2 || true
        fail "snapshot files differ from $MANIFEST"
    fi
    check_overrides
    echo "inputs-guard: OK $NAME ($(wc -l < "$MANIFEST") files = manifest, gow2_overrides.cpp = base $(awk '$1=="base"{print $2}' "$OVRSPEC") + tail${GOW2_OVR_PATCHES:+ + $GOW2_OVR_PATCHES})"
    ;;
write)
    BASE="${3:?base commit of port/overrides/gow2_overrides.cpp}"
    mkdir -p "$MDIR"
    [ -f "$OVRSPEC" ] || fail "write $OVRSPEC by hand first (base / tail lines), then rerun"
    grep -q "^base $BASE\$" "$OVRSPEC" || fail "$OVRSPEC base is not $BASE"
    GOW2_OVR_PATCHES="" check_overrides
    list_md5 > "$MANIFEST"
    echo "inputs-guard: wrote $MANIFEST ($(wc -l < "$MANIFEST") files)"
    ;;
*) fail "usage: $0 check|write <INPUTS> [base]" ;;
esac
