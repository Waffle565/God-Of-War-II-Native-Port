#!/usr/bin/env bash
# WSL (root), after tools/switch/build_switch.sh: packs the GoW II Switch build into an installable NSP (title
# 0100D0D0600C0000, GoW1 is 0100D0D0600A0000: both can be installed side by side) with the extracted disc in its RomFS.
# Same flow as GoW1's port/switch/nsp/build_nsp.sh (docs/switch.md). Needs the user's own prod.keys (never commit or
# share them) and GoW1's hacBrewPack build (/root/nsp-tools, version patch).
# usage: build_nsp.sh <prod.keys>    output: port/switch/out/God of War II.nsp (~8.2 GB: game data, own console only)
# env: ELF, VERSION (content meta version, default 0), ROMFS (default port/switch/nsp/romfs, make_romfs_links.sh),
#      ICON (default icon.jpg), OUT (file name), REUSE_NSP (control-only package, below)
set -euo pipefail
KEYS="${1:?usage: build_nsp.sh <path to prod.keys>}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTDIR="$HERE/../out"
DKP=/opt/devkitpro
ELF="${ELF:-/root/gow2-switch-build/ps2xRuntime/ps2EntryRunner.elf}"
PACK="${PACK:-/root/nsp-tools/hacBrewPack/hacbrewpack}"
TITLE=0100D0D0600C0000
APP_NAME="God of War II"
OUT="${OUT:-}"
export HBP_TITLE_VERSION="${VERSION:-0}"
WORK=/root/gow2-nsp
export PATH="$DKP/tools/bin:$PATH"

[ -f "$KEYS" ] || { echo "error: no keys at $KEYS" >&2; exit 1; }
[ -f "$ELF" ] || { echo "error: no Switch build at $ELF (tools/switch/build_switch.sh)" >&2; exit 1; }
[ -x "$PACK" ] || { echo "error: hacBrewPack not built at $PACK (GoW1 docs/switch.md)" >&2; exit 1; }
ROMFS="${ROMFS:-$HERE/romfs}"
[ -f "$ROMFS/disc-usa/SCUS_974.81" ] || { echo "error: no $ROMFS/disc-usa (run make_romfs_links.sh in Git Bash)" >&2; exit 1; }

rm -rf "$WORK"
mkdir -p "$WORK/exefs" "$WORK/control" "$OUTDIR"
elf2nso "$ELF" "$WORK/exefs/main"
npdmtool "$HERE/gow2.json" "$WORK/exefs/main.npdm"
nacptool --create "$APP_NAME" "Waffle565" "0.1.0" "$WORK/control/control.nacp"
# nacptool fills 12 of the 16 language entries: copy entry 0 into the rest (name shown on every console language)
python3 -I - "$WORK/control/control.nacp" <<'EOF'
import sys
path = sys.argv[1]
data = bytearray(open(path, "rb").read())
for i in range(1, 16):
    data[i * 0x300:(i + 1) * 0x300] = data[0:0x300]
open(path, "wb").write(data)
EOF
# icon: port/switch/icons/gow2_icon_v2_storm.png (the user's icon over a Nano Banana sky) -> 256x256, baseline 4:2:0 JPEG
for lang in AmericanEnglish BritishEnglish Japanese French German LatinAmericanSpanish Spanish Italian Dutch CanadianFrench Portuguese Russian Korean TraditionalChinese SimplifiedChinese BrazilianPortuguese; do
    cp "${ICON:-$HERE/icon.jpg}" "$WORK/control/icon_$lang.dat"
done

# REUSE_NSP=<the installed NSP of this title>: a control-only package (new icon or name, ~0.5 MB), as GoW1's (archived copy: /mnt/d/Claude Archive/GoW-Archive/gow2/port/switch/out/God of War II.nsp)
# build_nsp.sh. The content meta (VERSION above the installed one) lists that NSP's program NCA, not rebuilt: the
# package holds a 0-byte placeholder of that name, so install it with sphaira, "skip if already installed" on.
if [ -n "${REUSE_NSP:-}" ]; then
    python3 -I "$HERE/pfs0.py" "$REUSE_NSP" "$WORK/reuse" >/dev/null
    tr -d '\r' < "$KEYS" | awk -F' *= *' 'NF==2 && (length($2)==32 || length($2)==64)' > "$WORK/reuse/k.keys"
    /root/nsp-tools/hactool/hactool -k "$WORK/reuse/k.keys" --section0dir="$WORK/reuse/meta" "$WORK"/reuse/*.cnmt.nca >/dev/null 2>&1
    rm -f "$WORK/reuse/k.keys"
    export HBP_REUSE_PROGRAM=$(python3 -I - "$WORK"/reuse/meta/*.cnmt <<'PYEOF'
import struct, sys
d = open(sys.argv[1], 'rb').read()
ext, count = struct.unpack_from('<HH', d, 0xE)
for i in range(count):
    r = d[0x20 + ext + i * 0x38:0x20 + ext + (i + 1) * 0x38]
    if r[54] == 1:  # Program
        print('%s:%d' % (r[:32].hex(), int.from_bytes(r[48:54], 'little')))
PYEOF
)
    [ -n "$HBP_REUSE_PROGRAM" ] || { echo "error: no program record in $REUSE_NSP" >&2; exit 1; }
    echo "reusing program $HBP_REUSE_PROGRAM"
    mkdir -p "$WORK/emptyromfs/disc-usa"
    ROMFS="$WORK/emptyromfs"
    OUT="${OUT:-God of War II control v$HBP_TITLE_VERSION.nsp}"
fi

# hacBrewPack aborts on key values that are not 32 or 64 hex digits: a filtered copy, deleted after packing
KEYS_OK="$WORK/prod.keys"
tr -d '\r' < "$KEYS" | awk -F' *= *' 'NF==2 && (length($2)==32 || length($2)==64)' > "$KEYS_OK"
trap 'rm -f "$KEYS_OK"' EXIT

cd "$WORK"
"$PACK" -k "$KEYS_OK" --titleid "$TITLE" --titlename "$APP_NAME" --titlepublisher "Waffle565" \
    --exefsdir "$WORK/exefs" --romfsdir "$ROMFS" --controldir "$WORK/control" --nologo \
    --tempdir "$WORK/temp" --ncadir "$WORK/nca" --backupdir "$WORK/backup" --nspdir "$OUTDIR"
OUT="${OUT:-God of War II.nsp}"
mv -f "$OUTDIR/$(echo "$TITLE" | tr 'A-F' 'a-f').nsp" "$OUTDIR/$OUT"
rm -rf "$WORK/temp" "$WORK/nca" "$WORK/backup"
ls -la "$OUTDIR"
