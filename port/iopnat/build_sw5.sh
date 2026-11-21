#!/bin/bash
# gow2-iopn5: Switch build of an ext branch with this agent's IOP inputs (inputs-iopn5 = /root/g2sw/inputs with the
# regenerated iopn files), then the code-only update package.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/iopnat/build_sw5.sh" <branch> <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
BRANCH=$1 SRC=/root/src-gow2-iop BUILD_DIR=/root/gow2-iop-build INPUTS=/root/g2sw/inputs-iopn5 JOBS=2 \
    bash "$G2/tools/switch/build_switch.sh"
cp /root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf /root/elf_$2.elf
ELF=/root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf bash "$G2/port/switch/nsp/make_update.sh" "$2"
md5sum "$G2/port/switch/out/$2/atmosphere/contents/0100D0D0600C0000/exefs/main"
echo BUILD_DONE
