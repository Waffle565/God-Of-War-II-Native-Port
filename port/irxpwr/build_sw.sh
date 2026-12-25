#!/bin/bash
# sw-cpu2ab (2026-12-25, heat-hour test package): Switch build of ext gow2-irxpwr 448be2a = gow2-irxfix 6947872 (the default update_irxfix) + merge gow2-pwr ad96bcc (meter GOW_PWR_LOG + governor GOW_DYNCLK, both off by default),
# with update_irxfix's recipe (port/irxfix/build_bg.sh PGO=1: worker-only PGO from /root/pgo-data, inputs-ee2, release deko3d).
# No copy: /root/src-irxpwr and /root/irxpwr-switch-build are OVERLAY mounts (private mount namespace): irxfix's upper
# (/root/irxfix-ov/su, /bu = update_irxfix's state) over gow2-comb9's /root/src-comb9 / /root/comb9-switch-build; changed
# files land in /root/irxpwr-ov, so only gow2-pwr's three runtime files recompile. Do not run while an irxfix build runs.
# NOT a default candidate; the installed default is not touched.
# usage (Git Bash): bash port/irxpwr/build_sw_locked.sh update_irxpwr1 [branch, default gow2-irxpwr; update_irxpwr2 = gow2-irxpwr2, the thermal stop] ; output port/switch/out/<name>, log port/irxpwr/build_<name>.log
# cleanup: rm -rf /root/irxpwr-ov /root/elf_<name>.elf; rmdir /root/src-irxpwr /root/irxpwr-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/irxpwr/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
T=irxpwr; O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
export PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/irxfix-ov/su:/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/irxfix-ov/bu:/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=2 nice -n 19 bash '$G2/tools/switch/build_private.sh' $T ${2:-gow2-irxpwr}"
ELF=/root/elf_$T.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_$T.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
du -sh $O
echo BUILD_DONE
) > "$LOG" 2>&1 &
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
