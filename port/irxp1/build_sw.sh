#!/bin/bash
# irxp1 (2026-12-26, test package only, docs/fullcheck.md "Bot left stick"): update_irxwarp1 (ext gow2-irxwarp =
# irxpwr2 + thermal stop, + the warp hook patch on the snapshot's gow2_overrides.cpp) + ext gow2-irxwarp-p1 ef35a63:
# env GOW_PAD_P1_ONLY=1 reads only P1 (No1, the bot) in ps2_pad.cpp. Same recipe as port/irxwarp/build_sw.sh, its own
# OVERLAY layers on top of irxwarp's (only ps2_pad.cpp's unity chunk recompiles + link); the snapshot and the
# irxwarp / irxpwr / irxfix / comb9 trees are not written. The input guard (tools/switch/inputs_guard.sh) allows only
# port/irxwarp/warp_hook.patch on gow2_overrides.cpp. NOT a default candidate.
# usage (Git Bash): bash port/irxp1/build_sw_locked.sh update_irxp1 ; output port/switch/out/<name>, log port/irxp1/build_<name>.log
# cleanup: rm -rf /root/irxp1-ov /root/elf_<name>.elf; rmdir /root/src-irxp1 /root/irxp1-switch-build
# 2026-12-26: /root/irxwarp-ov + /root/irxpwr-ov (lower layers) are archived on D: untar first (docs/storage.md "irx test-package cleanup")
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/irxp1/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
T=irxp1; O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw $O/iu $O/iw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
export PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/g2sw/inputs-ee2,upperdir=$O/iu,workdir=$O/iw /root/g2sw/inputs-ee2
  F=/root/g2sw/inputs-ee2/runner/gow2_overrides.cpp
  if ! grep -q gow2WarpPoll \$F; then patch --no-backup-if-mismatch \$F < '$G2/port/irxwarp/warp_hook.patch'; fi
  grep -c gow2WarpPoll \$F
  mount -t overlay overlay -o lowerdir=/root/irxwarp-ov/su:/root/irxpwr-ov/su:/root/irxfix-ov/su:/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/irxwarp-ov/bu:/root/irxpwr-ov/bu:/root/irxfix-ov/bu:/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  GOW2_OVR_PATCHES=port/irxwarp/warp_hook.patch KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=2 nice -n 19 bash '$G2/tools/switch/build_private.sh' $T ${2:-gow2-irxwarp-p1}"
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
