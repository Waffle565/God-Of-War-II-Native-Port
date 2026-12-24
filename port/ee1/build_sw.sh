#!/bin/bash
# gow2-ee1 (from port/lang3/build_sw.sh): Switch build of ext branch gow2-ee1 in the private copies /root/src-ee1 +
# /root/ee1-switch-build (made once from the clip pair; tools/switch/build_private.sh, JOBS 1) with
# /root/g2sw/inputs-ee1 = inputs-iop (the default's inputs) + this repo's port/overrides/gow2_overrides.cpp (checked by
# diff) + port/ee1/gow2_ee_native.cpp as runner/gow2_ee_native.inc, included at the end of the overrides copy (a new
# .cpp in the runner would shift the unity batches and rebuild most of the generated code), then the update package.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/ee1/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
[ -d /root/src-ee1 ] || cp -a /root/src-clip /root/src-ee1
[ -d /root/ee1-switch-build ] || cp -a /root/clip-switch-build /root/ee1-switch-build
IN=/root/g2sw/inputs-ee1
[ -d $IN ] || cp -a /root/g2sw/inputs-iop $IN
cp "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
diff -q "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
printf '\n// gow2-ee1: hand-written native EE functions (port/ee1/gow2_ee_native.cpp, docs/ee-native.md)\n#include "gow2_ee_native.inc"\n' >> $IN/runner/gow2_overrides.cpp
cp "$G2/port/ee1/gow2_ee_native.cpp" $IN/runner/gow2_ee_native.inc
cp "$G2/port/eenat/dry.h" $IN/runner/eenat_dry.h  # eenat-L00: the dry environment moved out of gow2_ee_native.cpp
# register-locals versions (port/ee1/gen_xf.py from port/output): the generated files they came from must be the build's
for f in "$G2"/port/ee1/xf/ee1xf_sub_*.inc; do
  g=$(basename "$f" .inc); g=${g#ee1xf_}
  cmp -s "$G2/port/output/$g.cpp" "$IN/runner/$g.cpp" || { echo "xf source $g differs from the build's runner"; exit 1; }
done
cp "$G2"/port/ee1/xf/*.inc $IN/runner/
KEEP=99 INPUTS=$IN JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" ee1 ${BRANCH:-gow2-ee1}
ELF=/root/elf_ee1.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_ee1.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
# prune only my own ELFs (the newest 2 of elf_update_ee1*)
cd /root && ls -t elf_update_ee1*.elf 2>/dev/null | tail -n +3 | xargs -r rm -f
echo BUILD_DONE
