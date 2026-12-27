#!/bin/bash
# perf-cullsoa (2026-12-27, TEST PACKAGE ONLY, never a default): update_gswwk1 + ext gow2-cullsoa (GOW_VU1_CULLSOA, default 0).
# Overlay on gswwk's upper (/root/gswwk-ov, kept) over gswb's (/root/gswb-ov) as the top lower layers. ps2_vu1_core.cpp (a PGO
# source) changes: PS2X_PGO_NOMISMATCH=1 (-Wno-error=coverage-mismatch on it: the edited functions build without profile,
# so a bench gain is a lower bound). usage (Git Bash): bash port/cullsoa/build_sw_locked.sh update_cullsoa1
# cleanup: rm -rf /root/cullsoa-ov /root/elf_<name>.elf; rmdir /root/src-cullsoa /root/cullsoa-switch-build
# ---- gswwk's header:
# perf-gswwk (2026-12-27, TEST PACKAGE ONLY, never a default): update_gswb2 + ext gow2-gswwk (worker levers on the bench; was gswl1: lot 1a / 1b ported onto the
# bench: GOW_GS_SETUP_STAGE / GOW_GS_LOT1_RING, both off by default). Overlay on gswb's upper (/root/gswb-ov, kept) as the top
# lower layer: only gs_frontend / gs_hw_backend recompile + the link. No PGO source touched. Header below = gswb's.
# usage (Git Bash): bash port/gswl1/build_sw_locked.sh update_gswl1; cleanup: rm -rf /root/gswl1-ov /root/elf_<name>.elf; rmdir /root/src-gswl1 /root/gswl1-switch-build
# gswb (perf-gswb, 2026-12-27, TEST PACKAGE ONLY, never a default, never installed as one): update_irxp1 (irxwarp-p1 =
# irxpwr2 + thermal stop + warp hook patch + GOW_PAD_P1_ONLY) + ext gow2-gswb: the GS chain capture / replay bench
# (GOW_GSW_CAPTURE / GOW_GSW_REPLAY, off by default; docs/performance.md "GS chain bench"). Same recipe as
# port/irxp1/build_sw.sh, its own OVERLAY on top of irxp1's: only the 6 changed runtime objects (ps2_memory, ps2_runtime,
# gs_stage, gs_threaded_backend, gs_frontend, gs_dk; ps2_runtime is not a unity target) recompile + the link. No PGO
# source changed (ps2_vu1_core.cpp / ps2_vif1_interpreter.cpp untouched: the PGO profile stays valid). The input guard
# allows only port/irxwarp/warp_hook.patch on gow2_overrides.cpp; the snapshot overlay reads irxp1's upper first, so the
# patched gow2_overrides.cpp keeps irxp1's file time (its unity chunk is not rebuilt).
# perf-gswb2 (2026-12-27): /root/irxp1-ov was deleted after the irxp1 build (docs/fullcheck.md), so the layers start from
# irxwarp's: irxp1's one change (ps2_pad.cpp, GOW_PAD_P1_ONLY, in gow2-gswb's history) recompiles here too; the inputs
# lower is irxwarp-ov/iu (gow2_overrides.cpp with the same warp_hook.patch, irxwarp's file time: its chunk is not rebuilt).
# Needs the archived middle layers first (docs/storage.md "irx test-package cleanup"):
#   cd /root && tar -xf "/mnt/d/Claude Archive/GoW-Archive/wsl/gow2/root-irxpwr-irxwarp-ov-20261226.tar"
# usage (Git Bash): bash port/gswb/build_sw_locked.sh update_gswb1 ; output port/switch/out/<name>, log port/gswb/build_<name>.log
# cleanup: rm -rf /root/gswb-ov /root/elf_<name>.elf; rmdir /root/src-gswb /root/gswb-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/cullsoa/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
for d in /root/gswwk-ov/iu /root/gswwk-ov/su /root/gswwk-ov/bu /root/gswb-ov/iu /root/gswb-ov/su /root/gswb-ov/bu /root/irxwarp-ov/iu /root/irxwarp-ov/su /root/irxwarp-ov/bu /root/irxpwr-ov/bu /root/irxpwr-ov/su /root/irxfix-ov/su /root/src-comb9 /root/comb9-switch-build; do
    [ -d "$d" ] || { echo "missing lower layer $d (untar the irxpwr / irxwarp archive first, see the header)"; exit 1; }
done
T=cullsoa; O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw $O/iu $O/iw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
export PS2X_PGO_NOMISMATCH=1 PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/gswwk-ov/iu:/root/gswb-ov/iu:/root/irxwarp-ov/iu:/root/g2sw/inputs-ee2,upperdir=$O/iu,workdir=$O/iw /root/g2sw/inputs-ee2
  F=/root/g2sw/inputs-ee2/runner/gow2_overrides.cpp
  rm -f \$F.orig  # (a whiteout in the upper only, as gswb)
  if ! grep -q gow2WarpPoll \$F; then patch --no-backup-if-mismatch \$F < '$G2/port/irxwarp/warp_hook.patch'; fi
  grep -c gow2WarpPoll \$F
  mount -t overlay overlay -o lowerdir=/root/gswwk-ov/su:/root/gswb-ov/su:/root/irxwarp-ov/su:/root/irxpwr-ov/su:/root/irxfix-ov/su:/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/gswwk-ov/bu:/root/gswb-ov/bu:/root/irxwarp-ov/bu:/root/irxpwr-ov/bu:/root/irxfix-ov/bu:/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  GOW2_OVR_PATCHES=port/irxwarp/warp_hook.patch KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=2 nice -n 19 bash '$G2/tools/switch/build_private.sh' $T ${2:-gow2-cullsoa}"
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
