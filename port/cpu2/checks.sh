#!/usr/bin/env bash
# cpu2-chk: PC exactness gate of ext gow2-cpu2 b749749 (port/cpu2/README.md "PC gate") with port/cpu2/bin.
# Every run: fight route (port/gen/run.sh / tee.sh), GS worker on as on the Switch (PS2X_GS_WORKER=1
# GOW_GS_FINISH_ASINCRONO=1: the walk / W1a / VIF-a / OREF code runs only on the worker), the mesh env of port/cpu1/checks.sh,
# under port/hw/pc_lock.sh, audio off, no pad; port/hw/pc_window_env.sh at every launch: the exe on the separate hidden
# desktop gow_hidden (gowdesk) + the window rule, and the outside watcher on the user's desktop (~50 ms) for the whole
# stage: any visible runner window stops the script (docs/pc-test-windows.md).
# Stages (ONLY=<list of names>, space separated):
#   chk: a (DRAWCACHE=2) w2 (W1_SETUP=2) w3 (W1_SETUP=3 + VCHK=1) v2 (VIF_PLAN=2) vl (VIF_PLAN=2 + VU1_LAZY=1) o2 (GSOUT_REF=2)
#   tees (121 shots): td tw tv to (one flag =1 each), tall / tallr (all surviving =1, RAWCPU 0 / 1), tz (flags off control)
#   TFLAGS overrides the all-flags set.
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/cpu2/${PCBIN:-bin}" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
source port/hw/pc_lock.sh; source port/hw/pc_window_env.sh
M=0x3FFF35; W="PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64 $W"
ALL=${TFLAGS:-"GOW_GS_DRAWCACHE=1 GOW_W1_SETUP=1 GOW_VIF_PLAN=1 GOW_GSOUT_REF=1"}
R=port/gen/runs
larp() { powershell -NoProfile -c "@(Get-Process larp -ErrorAction SilentlyContinue).Count" | tr -d '\r'; }
ramok() { local r; r=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -dc '0-9'); [ "${r:-0}" -ge 6 ]; }
stage() { # <name> <command...>
  local s=$1; shift
  [ "$(larp)" != 0 ] && { echo "LARP running: stop before $s"; exit 9; }
  while ! ramok; do echo "free RAM < 6 GB: waiting"; sleep 60; done
  pc_lock_wait "cpu2-chk ($s)" 14400 || exit 1
  pc_window_setup "$BIN" || { pc_lock_release; echo "window rule refused: stop before $s"; exit 8; }
  local g=port/cpu2/watch_$s.log; pc_window_watch_start $g 1500
  echo "== stage $s $(date '+%T') (desktop ${PC_DESKTOP:-user} $WENV)"; "$@"; pc_lock_release
  pc_window_watch_stop $g || { cat $g; echo "WINDOW VISIBLE: stop"; exit 7; }
}
run() { # <name> <env...>: one 330 s check run + its counter lines
  local n=cpu2$1; shift
  bash port/gen/run.sh $n 330 GOW_GPU_MESH=$M $C $WENV "$@"
  grep -aE "gs-drawcache\]|w1-setup\]|vif-plan\]|gs-out-ref\]|gs-hw-vchk\]|setchk|gpu-mesh-setchk" $R/$n/run.log | grep -av "BAD #" | tail -4 | cut -c1-300
  grep -aE "BAD|differs" $R/$n/run.log | head -5 | cut -c1-300
  grep -a "gow2-fps" $R/$n/run.log | tail -1
}
teerun() { local n=tee_cpu2$1; shift; bash port/gen/tee.sh $n $M GOW_EE_PACE_STEPS=64 $W $WENV "$@"; }
for s in ${ONLY:-a w2 w3 v2 vl o2 td tw tv to tall tallr tz}; do
  case $s in
    a) stage a run a GOW_PERF_DIAG=1 GOW_GS_DRAWCACHE=2;;
    w2) stage w2 run w2 GOW_W1_SETUP=2;;
    w3) stage w3 run w3 GOW_W1_SETUP=3 GOW_GPU_MESH_VCHK=1;;
    v2) stage v2 run v2 GOW_VIF_PLAN=2;;
    vl) stage vl run vl GOW_VIF_PLAN=2 GOW_VU1_LAZY=1;;
    o2) stage o2 run o2 GOW_GSOUT_REF=2;;
    td) stage td teerun d GOW_GS_DRAWCACHE=1;;
    tw) stage tw teerun w GOW_W1_SETUP=1;;
    tv) stage tv teerun v GOW_VIF_PLAN=1;;
    to) stage to teerun o GOW_GSOUT_REF=1;;
    tall) stage tall teerun all $ALL;;
    tallr) stage tallr teerun allr GOW_GS_HW_RAWCPU=1 $ALL;;
    tz) stage tz teerun z;;
  esac
done
echo ALL_DONE
