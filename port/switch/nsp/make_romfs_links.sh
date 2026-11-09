#!/usr/bin/env bash
# Git Bash (Windows): port/switch/nsp/romfs/disc-usa as NTFS hard links to disc/ (no 8 GB copy), without memory card
# files and test leftovers. build_nsp.sh packs it as the NSP's RomFS (the runtime looks for romfs:/disc-usa/SCUS_974.81).
# GoW II has no language overlays (the USA disc is English only).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$HERE/../../../disc"
DST="$HERE/romfs/disc-usa"
rm -rf "$HERE/romfs"
mkdir -p "$DST"
cd "$SRC"
find . -type d ! -path './mc0*' ! -path './mc1*' | while read -r d; do mkdir -p "$DST/$d"; done
find . -type f ! -name '*.mcd' ! -name '*.bak' ! -name 'Mcd*.ps2' ! -name '*.png' ! -name '*.ppm' ! -path './mc0/*' ! -path './mc1/*' |
    while read -r f; do ln "$f" "$DST/$f"; done
find "$DST" -type f | wc -l
