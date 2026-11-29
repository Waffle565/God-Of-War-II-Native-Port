#!/usr/bin/env bash
# gow2-ram: PC build of ext/PS2Recomp-cmp (branch gow2-ram, off gow2-switch 99d7b3c) via port/fullcheck/pcbuild.sh
# (copies port/overrides/gow2_overrides.cpp incl. the GOW_WARP / GOW_MOVIE hook); exe -> port/fullcheck/<OUTBIN>.
# Runs nice 19 with port/ram/pcguard.sh (free RAM < 4 GB -> suspend the build's process tree, >= 6 GB resume).
cd "$(dirname "$0")/../.."
OUTBIN=${OUTBIN:-bin_ram}
L=port/ram/build_$OUTBIN.log
WT=ext/PS2Recomp-cmp OUTBIN=$OUTBIN nice -n 19 bash port/fullcheck/pcbuild.sh > "$L" 2>&1 &
B=$!
bash port/ram/pcguard.sh "$L" $B &
wait $B; echo "EXIT $?" >> "$L"
wait
