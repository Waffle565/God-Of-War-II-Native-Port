#!/usr/bin/env bash
# gow2-comb10: pcbuild.sh at low priority with a peak-RAM log: lowprio.ps1 (BelowNormal for MSBuild / cl / link / cmake,
# summed working set incl. mspdbsrv -> port/comb10/pcbuild_peak.txt) while the build runs. Output port/comb10/pcbuild.out.
cd "$(dirname "$0")/../.."
M=port/comb10/lowprio.on; touch $M
powershell -NoProfile -WindowStyle Hidden -File port/comb10/lowprio.ps1 -Marker "$(cygpath -m "$PWD/$M")" -PeakLog "$(cygpath -m "$PWD/port/comb10/pcbuild_peak.txt")" > /dev/null 2>&1 &
bash port/comb10/pcbuild.sh > port/comb10/pcbuild.out 2>&1; rc=$?
rm -f $M; echo "EXIT $rc" >> port/comb10/pcbuild.out
