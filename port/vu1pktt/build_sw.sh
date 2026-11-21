#!/bin/bash
# gow2-pktt: Switch build of ext gow2-switch (default SRC / BUILD_DIR / INPUTS, JOBS=2) + the code-only update package.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash ".../port/vu1pktt/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
BRANCH=${BRANCH:-gow2-switch} JOBS=2 bash "$G2/tools/switch/build_switch.sh"
cp /root/gow2-switch-build/ps2xRuntime/ps2EntryRunner.elf /root/elf_g2$1.elf
ELF=/root/gow2-switch-build/ps2xRuntime/ps2EntryRunner.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
echo BUILD_DONE
