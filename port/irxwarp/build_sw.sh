#!/bin/bash
# warp-sw (2026-12-26, test package only): the GOW_WARP / GOW_MOVIE test hook (docs/fullcheck.md) on the Switch.
# Cause of "no [gow2-warp] lines on the console": Switch builds compile runner/gow2_overrides.cpp from the runner
# snapshot INPUTS (/root/g2sw/inputs-ee2, taken 2026-11-15/16), not from the ext branch and not from
# port/overrides/; the hook was added later (6981d05, 2026-11-28), so no Switch build has it.
# This build = update_irxpwr2's state (ext gow2-irxwarp = gow2-irxpwr2 0fe51e6, same recipe as port/irxpwr/build_sw.sh)
# + the snapshot's gow2_overrides.cpp with port/irxwarp/warp_hook.patch (= git diff 5108cf5 6981d05 of
# port/overrides/gow2_overrides.cpp; the hook only, nothing else of the PC file). All OVERLAY mounts (the inputs overlay sits on inputs-ee2's own path in the private namespace, so
# VU1_PREGEN and every other path stay the same as update_irxpwr2's): the snapshot (inputs-ee2) and the irxpwr / irxfix / comb9 trees are not written; only gow2_overrides.cpp recompiles + link.
# NOT a default candidate. Do not run while an irxpwr / irxfix build runs.
# usage (Git Bash): bash port/irxwarp/build_sw_locked.sh update_irxwarp1 ; output port/switch/out/<name>, log port/irxwarp/build_<name>.log
# cleanup: rm -rf /root/irxwarp-ov /root/elf_<name>.elf; rmdir /root/src-irxwarp /root/irxwarp-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/irxwarp/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
T=irxwarp; O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw $O/iu $O/iw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
export PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/g2sw/inputs-ee2,upperdir=$O/iu,workdir=$O/iw /root/g2sw/inputs-ee2
  F=/root/g2sw/inputs-ee2/runner/gow2_overrides.cpp
  if ! grep -q gow2WarpPoll \$F; then patch --no-backup-if-mismatch \$F < '$G2/port/irxwarp/warp_hook.patch'; fi
  grep -c gow2WarpPoll \$F
  mount -t overlay overlay -o lowerdir=/root/irxpwr-ov/su:/root/irxfix-ov/su:/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/irxpwr-ov/bu:/root/irxfix-ov/bu:/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  GOW2_OVR_PATCHES=port/irxwarp/warp_hook.patch KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=2 nice -n 19 bash '$G2/tools/switch/build_private.sh' $T ${2:-gow2-irxwarp}"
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
