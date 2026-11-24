#!/usr/bin/env bash
# gow2-cmp3: after t7, the standard PC checks on bin7 (checks.sh) then the menu route (menucheck.sh bin_cmp3), one runner at a time
cd "$(dirname "$0")/../.."
wf() { while powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; do sleep 20; done; }
until grep -q "^== " port/cmp3/t8.out 2>/dev/null; do sleep 20; done
BIN=port/cmp3/bin8 bash port/cmp3/checks.sh > port/cmp3/checks8.out 2>&1
for s in 1 2 3 4; do wf; bash port/pcsx2cmp/menucheck.sh bin_cmp3 $s >> port/cmp3/menu8.out 2>&1; done
echo ALLDONE >> port/cmp3/menu8.out
