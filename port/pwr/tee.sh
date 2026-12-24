#!/usr/bin/env bash
# gow2-pwr: one fight tee of port/pwr/bin (shipping form, no RAWCPU; as port/gsl1/checks.sh stage d), the PC check that
# the game is unchanged (the power code is Switch-only). Under port/hw/pc_lock.sh, GOW_WINDOW_DISPLAY2=1, audio off,
# no pad (run.sh), between fullcheck items (port/fc10/pause.ps1 / resume.ps1). Output port/pwr/tee.out.
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/pwr/bin" GOW_WINDOW_DISPLAY2=1 GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
source port/hw/pc_lock.sh
fc10_alive() { powershell -NoProfile -c "@(Get-Process ps2EntryRunner -ErrorAction SilentlyContinue | Where-Object { \$_.Path -like '*bin_fc10*' }).Count" | tr -d '\r'; }
while :; do
  pc_lock_wait "pwr-dyn (tee)" 14400 || exit 1
  paused=0; powershell -NoProfile -ExecutionPolicy Bypass -File port/fc10/pause.ps1 | grep -q '^paused' && paused=1
  [ "$(fc10_alive)" = 0 ] && break
  [ $paused = 1 ] && powershell -NoProfile -ExecutionPolicy Bypass -File port/fc10/resume.ps1 > /dev/null
  pc_lock_release; echo "fc10 runner alive: waiting"; sleep 60
done
bash port/gen/tee.sh tee_pwr1 0x3FFF35 GOW_EE_PACE_STEPS=64
[ $paused = 1 ] && powershell -NoProfile -ExecutionPolicy Bypass -File port/fc10/resume.ps1
pc_lock_release
echo TEE_DONE
