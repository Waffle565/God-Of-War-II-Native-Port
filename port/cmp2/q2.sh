#!/usr/bin/env bash
# gow2-cmp2 queue 2: port runs (runner bin_sh16 = gow2-sh f93ac7d) for the PCSX2 comparison: save slot page (V2), death screen (V4)
cd "$(dirname "$0")/../.."
until grep -q Q1_DONE port/cmp2/q1.out; do sleep 20; done
while powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; do sleep 20; done
export PORTBIN=bin_sh16
CARD_FROM=port/pcsx2cmp/cards/rhodes.ps2 timeout 200 bash port/pcsx2cmp/portrun.sh W2 95 "48:ldown,50:x,54:x,80:x" "74,76,84,86,88" GOW_DEBUG_SAVE=70 | tail -2
grep "gow2-save" port/pcsx2cmp/runs/W2/run.log | tail -6
CARD_FROM=port/pcsx2cmp/cards/lv_Rhod15.ps2 timeout 200 bash port/pcsx2cmp/portrun.sh W4 90 "48:ldown,50:x,54:x" "66,70,74,78,82" GOW_DEBUG_SAVE=99999 | tail -2
grep "gow2-save" port/pcsx2cmp/runs/W4/run.log | tail -6
echo Q2_DONE
