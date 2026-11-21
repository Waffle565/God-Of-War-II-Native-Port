#!/bin/bash
# gow2-iopn38: Switch build of ext branch $BRANCH (default gow2-iop) with /root/g2sw/inputs-iop (+ this repo's
# port/overrides/gow2_overrides.cpp), then the update package (code only; make_update.sh adds the language patch).
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/iopn38/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p; df -h /mnt/c | tail -1
# prune: the shared script with KEEP=99 (nothing of the other agents), then only my own ELFs (the newest 2)
trap 'KEEP=99 bash "$G2/tools/switch/prune_elf.sh"; ls -t /root/elf_update_iopn38*.elf 2>/dev/null | tail -n +3 | xargs -r rm -f' EXIT
IN=/root/g2sw/inputs-iop
cp "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
echo "inputs: $IN (overrides md5 $(md5sum $IN/runner/gow2_overrides.cpp | cut -c1-12))"
BRANCH=${BRANCH:-gow2-iop} SRC=/root/src-gow2-iop BUILD_DIR=/root/gow2-iop-build INPUTS=$IN JOBS=${JOBS:-1} \
    bash "$G2/tools/switch/build_switch.sh"
cp /root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf /root/elf_$1.elf
ELF=/root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
echo BUILD_DONE
