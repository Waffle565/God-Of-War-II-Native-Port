#!/usr/bin/env bash
# cpu-cut1 (port/cpu1/README.md): PC oracle exactness of GOW_GS_DRAWCACHE with port/cpu1/${PCBIN:-bin} (pcbuild.sh).
# = port/gsl1/checks.sh's method. Stages (one PC run each; ONLY=<letters> picks):
#   a: check mode GOW_GS_DRAWCACHE=2 (+ GOW_PERF_DIAG=1 for the 5 s [gs-drawcache] line): bad 0, bad_lookup 0 expected
#   c: shipping form GOW_GS_DRAWCACHE=1 fight tee RAWCPU=1 (0 / 121 expected)
#   d: shipping form GOW_GS_DRAWCACHE=1 fight tee without RAWCPU (0 / 121 expected)
#   z: flag off (GOW_GS_DRAWCACHE unset) fight tee without RAWCPU: the A/A control of the exe (0 / 121 expected)
# Each stage only between fullcheck items: port/fc10/pause.ps1 (the comb10 suite, if any), no bin_fc10 runner alive, the run
# under port/hw/pc_lock.sh with GOW_WINDOW_DISPLAY2=1 and audio off (run.sh: GOW_AUDIO_OUT=0), then port/fc10/resume.ps1.
# NOT RUN by cpu-cut1 (PC busy: the user is playing). Run only when the PC is free.
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/cpu1/${PCBIN:-bin}" GOW_WINDOW_DISPLAY2=1 GOW_AUDIO_OUT=0
source port/hw/pc_lock.sh
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64"
fc10_alive() { powershell -NoProfile -c "@(Get-Process ps2EntryRunner -ErrorAction SilentlyContinue | Where-Object { \$_.Path -like '*bin_fc10*' }).Count" | tr -d '\r'; }
stage() { # <letter> <command...>
  local s=$1; shift
  while :; do
    pc_lock_wait "cpu-cut1 (checks $s)" 14400 || exit 1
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
S=${ONLY:-acdz}
case $S in *a*) stage a bash port/gen/run.sh cpu1a 330 GOW_GPU_MESH=$M GOW_PERF_DIAG=1 GOW_GS_DRAWCACHE=2 $C
  grep -a "gs-drawcache\]" $R/cpu1a/run.log | tail -3; grep -a "gow2-fps" $R/cpu1a/run.log | tail -1;; esac
case $S in *c*) stage c bash port/gen/tee.sh tee_cpu1c $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64 GOW_GS_DRAWCACHE=1;; esac
case $S in *d*) stage d bash port/gen/tee.sh tee_cpu1d $M GOW_EE_PACE_STEPS=64 GOW_GS_DRAWCACHE=1;; esac
case $S in *z*) stage z bash port/gen/tee.sh tee_cpu1z $M GOW_EE_PACE_STEPS=64;; esac
echo ALL_DONE
