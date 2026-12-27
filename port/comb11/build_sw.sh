#!/bin/bash
# perf-comb11 (2026-12-27, TEST PACKAGE ONLY, never a default): ext gow2-comb11 (= gow2-gpucut: lot 1a GOW_GS_SETUP_STAGE + GPU
# cuts ATNEVER / KEYS / TILEBAR, merged with gow2-cullsoa: GOW_VU1_CULLSOA + gswwk's bench CPU; + the setupRows hoist), all
# flags off by default. Copy of port/cullsoa/build_sw.sh: overlay over cullsoa's upper (/root/cullsoa-ov) over gswwk's and
# gswb's. MODE=GEN: instrumented package (whole ps2_runtime, PS2X_PGO=GEN; counters dumped at env.txt GOW_PGO_DUMP_AT),
# overlay /root/comb11g-ov. MODE=USE: worker PGO USE on PGO_DIR (default /root/pgo-data-comb11: the merged profile), the two
# PGO sources, NO -Wno-error=coverage-mismatch, overlay /root/comb11-ov. The .gcda names carry /root/gow2-switch-build
# (build_private.sh's bind path), so GEN and USE match.
# usage (Git Bash): MODE=GEN|USE bash port/comb11/build_sw_locked.sh <update name>
# cleanup: rm -rf /root/comb11-ov /root/comb11g-ov /root/elf_<name>.elf; rmdir /root/src-comb11* /root/comb11*-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/comb11/build_$1.log"
MODE=${MODE:-USE}
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
for d in /root/cullsoa-ov/iu /root/cullsoa-ov/su /root/cullsoa-ov/bu /root/gswwk-ov/iu /root/gswwk-ov/su /root/gswwk-ov/bu /root/gswb-ov/iu /root/gswb-ov/su /root/gswb-ov/bu /root/irxwarp-ov/iu /root/irxwarp-ov/su /root/irxwarp-ov/bu /root/irxpwr-ov/bu /root/irxpwr-ov/su /root/irxfix-ov/su /root/src-comb9 /root/comb9-switch-build; do
    [ -d "$d" ] || { echo "missing lower layer $d"; exit 1; }
done
unset PS2X_DK_DEBUG PS2X_PGO_NOMISMATCH
if [ "$MODE" = GEN ]; then
  T=comb11g; export PS2X_PGO=GEN PS2X_PGO_DIR= PS2X_PGO_SOURCES=
elif [ "$MODE" = USE ]; then
  T=comb11; P=${PGO_DIR:-/root/pgo-data-comb11}; [ -d "$P" ] || { echo "no $P (merge first)"; exit 1; }
  export PS2X_PGO=USE PS2X_PGO_DIR=$P PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
else echo "MODE=GEN or USE"; exit 1; fi
O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw $O/iu $O/iw /root/src-$T /root/$T-switch-build
echo "MODE=$MODE PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/cullsoa-ov/iu:/root/gswwk-ov/iu:/root/gswb-ov/iu:/root/irxwarp-ov/iu:/root/g2sw/inputs-ee2,upperdir=$O/iu,workdir=$O/iw /root/g2sw/inputs-ee2
  F=/root/g2sw/inputs-ee2/runner/gow2_overrides.cpp
  rm -f \$F.orig
  if ! grep -q gow2WarpPoll \$F; then patch --no-backup-if-mismatch \$F < '$G2/port/irxwarp/warp_hook.patch'; fi
  grep -c gow2WarpPoll \$F
  mount -t overlay overlay -o lowerdir=/root/cullsoa-ov/su:/root/gswwk-ov/su:/root/gswb-ov/su:/root/irxwarp-ov/su:/root/irxpwr-ov/su:/root/irxfix-ov/su:/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/cullsoa-ov/bu:/root/gswwk-ov/bu:/root/gswb-ov/bu:/root/irxwarp-ov/bu:/root/irxpwr-ov/bu:/root/irxfix-ov/bu:/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  GOW2_OVR_PATCHES=port/irxwarp/warp_hook.patch KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=2 nice -n 19 bash '$G2/tools/switch/build_private.sh' $T gow2-comb11"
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
