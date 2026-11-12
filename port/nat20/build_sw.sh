#!/bin/bash
# gow2-nat20 (from port/nat18/build_sw.sh, port/hw/build_sw.sh + port/nat12/build_sw.sh): Switch build of ext branch gow2-switch in the nat
# agents' private copies (/root/src-nat20 + /root/nat20-switch-build, tools/switch/build_private.sh, JOBS 2) with
# /root/g2sw/inputs-nat20 (= inputs-hw + this repo's port/overrides/gow2_overrides.cpp, checked by diff: a stale copy
# ships without the native save store), then the code-only update package.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/nat20/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
[ -d /root/src-nat20 ] || cp -a /root/src-gow2 /root/src-nat20
[ -d /root/nat20-switch-build ] || cp -a /root/gow2-switch-build /root/nat20-switch-build
IN=/root/g2sw/inputs-nat20
[ -d $IN ] || cp -a /root/g2sw/inputs-hw $IN
cp "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
diff -q "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
INPUTS=$IN JOBS=2 bash "$G2/tools/switch/build_private.sh" nat20 ${BRANCH:-gow2-nat20}
ELF=/root/elf_nat20.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_nat20.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
bash "$G2/tools/switch/prune_elf.sh" || true
echo BUILD_DONE
