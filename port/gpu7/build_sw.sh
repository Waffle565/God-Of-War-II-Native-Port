#!/bin/bash
# gow2-gpu7 (copy of port/nat35/build_sw.sh): Switch build of ext branch gow2-gpu7 in a private copy (build_private.sh tag gpu7)
# agents' private copies (/root/src-clip + /root/clip-switch-build, tools/switch/build_private.sh, JOBS 2) with
# /root/g2sw/inputs-gpu7 (= inputs-hw + this repo's port/overrides/gow2_overrides.cpp, checked by diff: a stale copy
# ships without the native save store), then the code-only update package.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/gpu7/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
IN=/root/g2sw/inputs-gpu7
[ -d $IN ] || cp -a /root/g2sw/inputs-nat35 $IN
cp "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
diff -q "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
KEEP=99 INPUTS=$IN JOBS=${JOBS:-2} bash "$G2/tools/switch/build_private.sh" gpu7 ${BRANCH:-gow2-gpu7}
ELF=/root/elf_gpu7.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_gpu7.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
# gow2-gpu7: prune only my own ELFs (the newest 2 of elf_update_gpu7*), never another agent's
cd /root && ls -t elf_update_gpu7*.elf 2>/dev/null | tail -n +3 | xargs -r rm -f
echo BUILD_DONE
