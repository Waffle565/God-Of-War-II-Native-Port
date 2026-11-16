#!/bin/bash
# gow2-ee3: as build_sw.sh, on /root/g2sw/inputs-ee3 = inputs-ee2 with the generated code of /root/ee3-out-$OUT
# (port/ee3/gen_rl4.sh: + GPR-only register locals) and its check glue (port/ee2/gen_check.py, CHECK_N hottest).
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash ".../port/ee3/build_sw2.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
OUT=/root/ee3-out-${OUT:-rl4}; PLAIN=/root/ee2-out-plain
free -g | sed -n 2p
df -h / | tail -1
IN=/root/g2sw/inputs-ee3
[ -d $IN ] || cp -a /root/g2sw/inputs-ee2 $IN
for f in $OUT/sub_*.cpp; do g=$(basename $f); cmp -s $f $IN/runner/$g || { cp $f $IN/runner/$g; echo "new $g"; }; done
rm -f $IN/runner/ee1xf_*.inc $IN/runner/ee2plain_*.inc
python3 -I "$G2/port/ee2/gen_check.py" $PLAIN $OUT "$G2/port/ee2/check_fns.csv" ${CHECK_N:-60} $IN/runner
KEEP=99 INPUTS=$IN JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" ee3 ${BRANCH:-gow2-ee3}
ELF=/root/elf_ee3.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_ee3.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
cd /root && ls -t elf_update_ee3*.elf 2>/dev/null | tail -n +4 | xargs -r rm -f
echo BUILD_DONE
