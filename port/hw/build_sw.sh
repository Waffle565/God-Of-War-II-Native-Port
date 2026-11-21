#!/bin/bash
# gow2-hw1: Switch build of ext branch $BRANCH (default gow2-hw) with /root/g2sw/inputs-hw (= inputs-iopn6, the
# runner / IOP / VU1 snapshot matching port/output, + this repo's port/overrides/gow2_overrides.cpp), then the update package.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/hw/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
IN=/root/g2sw/inputs-hw
[ -d $IN ] || cp -a /root/g2sw/inputs-iopn6 $IN
cp "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
BRANCH=${BRANCH:-gow2-hw} SRC=/root/src-hw BUILD_DIR=/root/hw-switch-build INPUTS=$IN JOBS=2 \
    bash "$G2/tools/switch/build_switch.sh"
cp /root/hw-switch-build/ps2xRuntime/ps2EntryRunner.elf /root/elf_$1.elf
ELF=/root/hw-switch-build/ps2xRuntime/ps2EntryRunner.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
bash "$G2/tools/switch/prune_elf.sh"
echo BUILD_DONE
