#!/bin/bash
# cpu2w (2026-12-26, test package only, port/cpu2/README.md "Restart 2026-12-26"): update_cpu2's recipe (worker-only
# PGO USE with the cpu2 profile /root/pgo-data-cpu2, inputs-ee2, release deko3d) on ext gow2-cpu2w = gow2-cpu2 1d6b2d0 +
# merge gow2-irxwarp-p1 ef35a63 (power meter, thermal stop, GOW_PAD_P1_ONLY; clean merge), plus the warp hook patch on
# the snapshot's gow2_overrides.cpp (as port/irxp1/build_sw.sh). Purpose: the crowd fight (GOW_WARP=SPIR37 / SPIR38)
# as the worst-scene A/B of the cpu2 flags, B and T arms in this one package. The two PGO sources (VU1 core, VIF
# interpreter) are the same as gow2-cpu2's, so the profile stays valid. Own OVERLAY over cpu2's (lower: /root/cpu2-ov
# over /root/irxfix-ov over comb9's pair, read-only); recompiles only the merged runtime files + the overrides chunk.
# NOT a default candidate. HEAVY: only with a build slot from the coordinator (bash port/cpu2w/build_sw_locked.sh).
# usage: bash port/cpu2w/build_sw_locked.sh update_cpu2w ; output port/switch/out/<name>, log port/cpu2w/build_<name>.log
# cleanup: rm -rf /root/cpu2w-ov /root/elf_<name>.elf; rmdir /root/src-cpu2w /root/cpu2w-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/cpu2w/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
for d in /root/cpu2-ov/su /root/cpu2-ov/bu /root/irxfix-ov/su /root/irxfix-ov/bu /root/src-comb9 /root/comb9-switch-build /root/pgo-data-cpu2; do
  [ -d "$d" ] || { echo "missing lower layer $d"; exit 1; }
done
T=cpu2w; O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw $O/iu $O/iw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
export PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data-cpu2 PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/g2sw/inputs-ee2,upperdir=$O/iu,workdir=$O/iw /root/g2sw/inputs-ee2
  F=/root/g2sw/inputs-ee2/runner/gow2_overrides.cpp
  if ! grep -q gow2WarpPoll \$F; then patch --no-backup-if-mismatch \$F < '$G2/port/irxwarp/warp_hook.patch'; fi
  grep -c gow2WarpPoll \$F
  mount -t overlay overlay -o lowerdir=/root/cpu2-ov/su:/root/irxfix-ov/su:/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/cpu2-ov/bu:/root/irxfix-ov/bu:/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  GOW2_OVR_PATCHES=port/irxwarp/warp_hook.patch KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=\${JOBS:-2} nice -n 19 bash '$G2/tools/switch/build_private.sh' $T ${2:-gow2-cpu2w}"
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
