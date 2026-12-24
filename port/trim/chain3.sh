#!/usr/bin/env bash
# gow2-trim2: rebuild port/trim/bin after the DISPLAY2 cherry-pick (ext gow2-trim 0a22bc0), then on BUILD_OK remove the holds
# and run pcqsup.sh for the remaining units (s6r, l2). Output port/trim/chain3.out.
cd "$(dirname "$0")/../.."
echo "build start $(date +%T)"; bash port/trim/pcbuild_bg.sh; echo "build end $(date +%T)"
tail -2 port/trim/pcbuild.out; cat port/trim/pcbuild_peak.txt
grep -q BUILD_OK port/trim/pcbuild.out || { echo "build failed: no pcq"; exit 1; }
md5sum port/trim/bin/ps2EntryRunner.exe | tee port/trim/bin.md5
rm -f port/trim/pcq.hold.ext port/trim/pcq.hold
UNITS="s6r l2" bash port/trim/pcqsup.sh > port/trim/pcqsup.out 2>&1
echo CHAIN3_DONE
