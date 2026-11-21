#!/bin/bash
# gow2-iopn14: Switch build of gow2-switch HEAD with /root/g2sw/inputs (its iopn/ holds this agent's regenerated IOP
# files), then the code-only update package.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/iopnat/build_sw14.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
trap 'bash "$G2/tools/switch/prune_elf.sh"' EXIT
BRANCH=${BRANCH:-gow2-switch} SRC=/root/src-gow2-iop BUILD_DIR=/root/gow2-iop-build INPUTS=${INPUTS:-/root/g2sw/inputs-iopn6} JOBS=2 \
    bash "$G2/tools/switch/build_switch.sh"
cp /root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf /root/elf_$1.elf
ELF=/root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"

bash "$G2/tools/switch/prune_elf.sh"
echo BUILD_DONE
