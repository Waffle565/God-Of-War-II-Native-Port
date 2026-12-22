#!/usr/bin/env bash
# gow2-c3 (from port/ram/pcbuild.sh): PC build of ext/PS2Recomp-c3 via port/c3/pcbuild.sh (-m:2), exe -> port/c3/<OUTBIN>,
# nice 19 with port/c3/pcguard.sh (free RAM < 4 GB -> suspend the build's process tree, >= 6 GB -> resume).
cd "$(dirname "$0")/../.."
OUTBIN=${OUTBIN:-bin}
L=port/c3/build_$OUTBIN.log
OUTBIN=$OUTBIN nice -n 19 bash port/c3/pcbuild.sh > "$L" 2>&1 &
B=$!
bash port/c3/pcguard.sh "$L" $B &
wait $B; echo "EXIT $?" >> "$L"
wait
