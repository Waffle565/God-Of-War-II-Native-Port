#!/usr/bin/env bash
# WSL, after tools/switch/build_switch.sh: a code-only update for an installed GoW II NSP (as GoW1's make_update.sh).
# Atmosphère's loader takes a title's ExeFS from sdmc:/atmosphere/contents/<title id>/exefs/ when that folder exists, so
# only the program (no game data) has to reach the console.
# usage: make_update.sh [<name>]   output: port/switch/out/<name, default update>/atmosphere/contents/0100D0D0600C0000/exefs
# Delete that exefs folder on the SD card after installing a newer full NSP, or the older program keeps overriding it.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PATH=/opt/devkitpro/tools/bin:$PATH
TITLE=0100D0D0600C0000
OUT="$HERE/../out/${1:-update}"
EXEFS="$OUT/atmosphere/contents/$TITLE/exefs"
rm -rf "$OUT"
mkdir -p "$EXEFS"
elf2nso "${ELF:-/root/gow2-switch-build/ps2xRuntime/ps2EntryRunner.elf}" "$EXEFS/main"
npdmtool "$HERE/gow2.json" "$EXEFS/main.npdm"
ls -la "$EXEFS"
