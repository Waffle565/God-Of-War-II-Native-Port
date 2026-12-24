#!/bin/bash
# gow2-ee2 (from port/ee1/build_sw.sh): Switch build of ext branch gow2-ee2 with the recompiler's register locals.
# Private copies /root/src-ee2 + /root/ee2-switch-build (tools/switch/build_private.sh, JOBS 1);
# /root/g2sw/inputs-ee2 = inputs-iop (the default's inputs) with runner/sub_*.cpp from /root/ee2-out-$OUT (port/ee2/gen_out.sh,
# register_locals = true), this repo's port/overrides/gow2_overrides.cpp (checked by diff) + port/ee1/gow2_ee_native.cpp as
# runner/gow2_ee_native.inc (included at the end of the overrides copy), the check-mode glue of port/ee2/gen_check.py
# (CHECK_N hottest functions), then the update package.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/ee2/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
OUT=/root/ee2-out-${OUT:-rl}; PLAIN=/root/ee2-out-plain
free -g | sed -n 2p
df -h / | tail -1
# (gow2-ee1's copies are taken over: same base, only the changed files rebuild)
[ -d /root/src-ee2 ] || { [ -d /root/src-ee1 ] && mv /root/src-ee1 /root/src-ee2 || cp -a /root/src-clip /root/src-ee2; }
[ -d /root/ee2-switch-build ] || { [ -d /root/ee1-switch-build ] && mv /root/ee1-switch-build /root/ee2-switch-build || cp -a /root/clip-switch-build /root/ee2-switch-build; }
IN=/root/g2sw/inputs-ee2
[ -d $IN ] || cp -a /root/g2sw/inputs-iop $IN
# the generated functions: plain = the default's inputs (checked), register locals from the recompiler
for f in $PLAIN/sub_*.cpp; do g=$(basename $f); diff -q --strip-trailing-cr $f /root/g2sw/inputs-iop/runner/$g >/dev/null || { echo "plain $g differs from inputs-iop"; exit 1; }; done
for f in $OUT/sub_*.cpp; do g=$(basename $f); cmp -s $f $IN/runner/$g || cp $f $IN/runner/$g; done
echo "register locals: $(grep -l 'register locals (ps2xRecomp' $IN/runner/sub_*.cpp | wc -l) functions"
cp "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
diff -q "$G2/port/overrides/gow2_overrides.cpp" $IN/runner/gow2_overrides.cpp
printf '\n// gow2-ee1: hand-written native EE functions (port/ee1/gow2_ee_native.cpp, docs/ee-native.md)\n#include "gow2_ee_native.inc"\n' >> $IN/runner/gow2_overrides.cpp
cp "$G2/port/ee1/gow2_ee_native.cpp" $IN/runner/gow2_ee_native.inc
cp "$G2/port/eenat/dry.h" $IN/runner/eenat_dry.h  # eenat-L00: the dry environment moved out of gow2_ee_native.cpp
rm -f $IN/runner/ee1xf_*.inc $IN/runner/ee2plain_*.inc
python3 -I "$G2/port/ee2/gen_check.py" $PLAIN $OUT "$G2/port/ee2/check_fns.csv" ${CHECK_N:-60} $IN/runner
KEEP=99 INPUTS=$IN JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" ee2 ${BRANCH:-gow2-ee2}
ELF=/root/elf_ee2.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_ee2.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
cd /root && ls -t elf_update_ee2*.elf 2>/dev/null | tail -n +3 | xargs -r rm -f
echo BUILD_DONE
