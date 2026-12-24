#!/usr/bin/env bash
# gsw-lot1 (docs/gs-worker-lots.md lot 1): PC exactness of GOW_GS_SETUP_STAGE (lot 1a) + GOW_GS_LOT1_RING (lot 1b) with
# port/gsl1/${PCBIN:-bin}. Stages (one PC run each; ONLY=<letters> picks):
#   a: check mode (=2 both) + VCHK=3 + SETCHK ([gs-setstage-chk], [gs-lot1-ring], [gs-hw-vchk], setchk)
#   b: check mode (=2 both) + VCHK=4
#   c: shipping form (=1 both) fight tee RAWCPU=1 (0 / 121 expected)
#   d: shipping form (=1 both) fight tee without RAWCPU
# Each stage only between fullcheck items: port/fc10/pause.ps1 (the comb10 suite, if any), no bin_fc10 runner alive, the run
# under port/hw/pc_lock.sh with GOW_WINDOW_DISPLAY2=1 and audio off (run.sh: GOW_AUDIO_OUT=0), then port/fc10/resume.ps1.
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/gsl1/${PCBIN:-bin}" GOW_WINDOW_DISPLAY2=1 GOW_AUDIO_OUT=0
source port/hw/pc_lock.sh
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64"
CHK="GOW_GS_SETUP_STAGE=2 GOW_GS_LOT1_RING=2"; SHIP="GOW_GS_SETUP_STAGE=1 GOW_GS_LOT1_RING=1"
fc10_alive() { powershell -NoProfile -c "@(Get-Process ps2EntryRunner -ErrorAction SilentlyContinue | Where-Object { \$_.Path -like '*bin_fc10*' }).Count" | tr -d '\r'; }
stage() { # <letter> <command...>
  local s=$1; shift
  while :; do
    pc_lock_wait "gsw-lot1 (checks $s)" 14400 || exit 1
    paused=0; powershell -NoProfile -ExecutionPolicy Bypass -File port/fc10/pause.ps1 | grep -q '^paused' && paused=1
    [ "$(fc10_alive)" = 0 ] && break
    [ $paused = 1 ] && powershell -NoProfile -ExecutionPolicy Bypass -File port/fc10/resume.ps1 > /dev/null
    pc_lock_release; echo "fc10 runner alive: waiting"; sleep 60
  done
  "$@"
  [ $paused = 1 ] && powershell -NoProfile -ExecutionPolicy Bypass -File port/fc10/resume.ps1
  pc_lock_release
}
R=port/gen/runs
S=${ONLY:-abcd}
case $S in *a*) stage a bash port/gen/run.sh gsl1a 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_RAWKEY=2 $CHK $C
  grep -a "gs-setstage-chk\]" $R/gsl1a/run.log | tail -3; grep -a "gs-lot1-ring\]" $R/gsl1a/run.log | tail -2
  grep -a "gs-hw-vchk\]" $R/gsl1a/run.log | tail -2; grep -aE "setchk" $R/gsl1a/run.log | tail -2; grep -a "gow2-fps" $R/gsl1a/run.log | tail -1;; esac
case $S in *b*) stage b bash port/gen/run.sh gsl1b 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 GOW_GPU_MESH_VCHK_AT=150 $CHK $C
  grep -a "gs-setstage-chk\]" $R/gsl1b/run.log | tail -2; grep -a "gs-lot1-ring\]" $R/gsl1b/run.log | tail -2
  grep -a "gs-hw-vchk4\]" $R/gsl1b/run.log | tail -2 | cut -c1-250;; esac
case $S in *c*) stage c bash port/gen/tee.sh tee_gsl1c $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64 $SHIP;; esac
case $S in *d*) stage d bash port/gen/tee.sh tee_gsl1d $M GOW_EE_PACE_STEPS=64 $SHIP;; esac
echo ALL_DONE
