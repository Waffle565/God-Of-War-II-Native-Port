#!/usr/bin/env bash
# gow2-trim2: after port/trim/seed.sh (SEED_DONE in port/trim/seed.out): pcbuild_bg.sh (1 compiler, BelowNormal, no /Zi /debug,
# cl / link suspended while Windows free RAM < 5 GB, peak -> port/trim/pcbuild_peak.txt), then on BUILD_OK port/trim/pcq.sh with
# lowprio.ps1 keeping the trim runners at BelowNormal. Output port/trim/chain2.out.
cd "$(dirname "$0")/../.."
until grep -q "SEED_EXIT" port/trim/seed.out; do sleep 15; done
grep -q "SEED_DONE" port/trim/seed.out || { echo "seed failed"; exit 1; }
echo "build start $(date +%T)"; bash port/trim/pcbuild_bg.sh; echo "build end $(date +%T)"
cat port/trim/pcbuild.out; cat port/trim/pcbuild_peak.txt
grep -q BUILD_OK port/trim/pcbuild.out || { echo "build failed: no pcq"; exit 1; }
md5sum port/trim/bin/ps2EntryRunner.exe | tee port/trim/bin.md5
M=port/trim/lowprio.on; touch $M
powershell -NoProfile -WindowStyle Hidden -File port/trim/lowprio.ps1 -Marker "$(cygpath -m "$PWD/$M")" -PeakLog "" > /dev/null 2>&1 &
echo "pcq start $(date +%T)"; bash port/trim/pcq.sh; echo "pcq exit $? $(date +%T)"
rm -f $M; echo CHAIN_DONE
