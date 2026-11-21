#!/bin/bash
# gow2-iopn42: Switch build of $BRANCH (default gow2-iopn42-sw) with the default's inputs /root/g2sw/inputs-ee2 (read-only:
# update_ee2b's generated EE code + overrides + gow2_ee_native.inc), own src / build dirs, then the update package.
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p; df -h /mnt/c | tail -1
trap 'KEEP=99 bash "$G2/tools/switch/prune_elf.sh"; ls -t /root/elf_update_iopn42*.elf 2>/dev/null | tail -n +3 | xargs -r rm -f' EXIT
IN=/root/g2sw/inputs-ee2
echo "inputs: $IN (overrides md5 $(md5sum $IN/runner/gow2_overrides.cpp | cut -c1-12))"
BRANCH=${BRANCH:-gow2-iopn42-sw} SRC=/root/src-gow2-iop BUILD_DIR=/root/gow2-iop-build INPUTS=$IN JOBS=${JOBS:-1} \
    bash "$G2/tools/switch/build_switch.sh"
cp /root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf /root/elf_$1.elf
ELF=/root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
echo BUILD_DONE
