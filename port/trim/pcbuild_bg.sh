#!/usr/bin/env bash
# gow2-trim2: copy of port/comb10/pcbuild_bg.sh (paths -> trim). gow2-comb10: pcbuild.sh at low priority with a peak-RAM log: lowprio.ps1 (BelowNormal for MSBuild / cl / link / cmake,
# summed working set incl. mspdbsrv -> port/trim/pcbuild_peak.txt) while the build runs. Output port/trim/pcbuild.out.
cd "$(dirname "$0")/../.."
M=port/trim/lowprio.on; touch $M
powershell -NoProfile -WindowStyle Hidden -File port/trim/lowprio.ps1 -Marker "$(cygpath -m "$PWD/$M")" -PeakLog "$(cygpath -m "$PWD/port/trim/pcbuild_peak.txt")" > /dev/null 2>&1 &
bash port/trim/pcbuild.sh > port/trim/pcbuild.out 2>&1; rc=$?
rm -f $M; echo "EXIT $rc" >> port/trim/pcbuild.out
