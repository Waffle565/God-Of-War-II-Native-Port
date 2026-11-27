#!/usr/bin/env bash
# gow2-af: presented-output shots with the display anti-blur on (default) and off, load flow on the pcsx2cmp card:
# title -> Load -> slot list -> Load Complete -> gameplay -> Start (Power Up info, X glyph) -> X (Athena's Blades page).
# usage: port/af/shots.sh <tag>   (runner port/pcsx2cmp/bin_af = port/af/bin copy; runs port/pcsx2cmp/runs/af<tag>{1,0})
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh; pc_lock_wait "gow2-af (shots $1)" 7200 || exit 1; trap pc_lock_release EXIT
rm -rf port/pcsx2cmp/bin_af; mkdir -p port/pcsx2cmp/bin_af; cp port/af/bin/ps2EntryRunner.exe port/pcsx2cmp/bin_af/
G="48:ldown,50:x,54:x,58:x,76:start,82:x"; C="44,46,52,55,56,57,60,62,64,66,68,70,72,74,78,80,85,87"
for ab in 1 0; do
  free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
  PORTBIN=bin_af CARD_FROM=port/pcsx2cmp/cards/rhodes.ps2 timeout 200 bash port/pcsx2cmp/portrun.sh af$1$ab 92 "$G" "$C" \
    GOW_DEBUG_SAVE=99999 GOW_DISPLAY_ANTIBLUR=$ab | tail -2
  grep -a "display anti-blur" port/pcsx2cmp/runs/af$1$ab/run.log | head -2 | cut -c1-200
done
echo SHOTS_DONE
