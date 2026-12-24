#!/usr/bin/env bash
# gow2-fc10: the FULL fullcheck suite (all 190 items, port/fullcheck/fullcheck.py) on the comb10 PC exe
# (port/comb10/bin, md5 138e34cf since 2026-12-24 = 5de768c2 + GOW_WINDOW_DISPLAY2), replacing the retired comb8 suite (docs/fullcheck.md "comb8 partial suite 2026-12-23"
# and "comb10 full suite"). Start it ONLY on the coordinator's / PC manager's go:  bash port/fc10/start.sh
#  - Switch defaults by env as gow2-comb10's pcq.sh: GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1;
#    GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1 (no focus stealing; run_port.sh sets them too).
#  - Every game run (port + PCSX2) through port/hw/pc_lock.sh (fullcheck.py takes it per run) with PC_LOCK_SLOTS=1: a
#    slot is taken only while no other ps2EntryRunner runs (one game run at a time), PC_LOCK_MINRAM_GB=5.
#  - One item at a time (`fullcheck.py run --only ^<item>$`), its own state: FC_OUT=port/fc10/fc (state.json, runs/,
#    shots/, report.md, index.html; the comb8 results stay in port/fullcheck/results_comb8_partial). fullcheck saves the
#    state after every item, so a stopped suite resumes at the first item without a result (just start it again).
#  - Before each item: wait while Windows free RAM < FC10_MINRAM_GB (default 6: run_port.sh itself refuses below 6 GB,
#    so the 5 GB rule always holds) or C: < 12 GB; port/fc10/stop.req -> stop between items.
#  - Priority: start.sh starts this at BelowNormal (children inherit it); lowprio.ps1 sets the runner
#    (port/fullcheck/bin_fc10) to FC10_RUNNER_PRIO every 10 s while port/fc10/run.on exists: default Normal since
#    2026-12-24 04:2x (coordinator: user asleep, builds BelowNormal / Idle, the game first), BelowNormal before.
#  - pause.ps1 logs "pause <epoch>" in port/fc10/pause.log: an item whose run spanned a pause is dropped and redone (its
#    wall-clock timings and fps log are broken), at most 3 attempts per item, then fc10.py giveup.
#  - FC_P2REUSE=1: the PCSX2 frames of port/pcsx2cmp/runs/FC_<run> are reused when present (PCSX2 is the same).
#  - The exe 138e34cf = comb10's 5de768c2 + only the window creation change GOW_WINDOW_DISPLAY2 (ext 3bffa1f).
# Outputs: port/fc10/progress.txt (START / END lines, FC10_DONE / FC10_STOPPED), port/fc10/run.out (fullcheck output),
# watcher port/fc10/results.txt + alerts.txt (python port/fc10/fc10.py watch).
cd "$(dirname "$0")/../.."
O=port/fc10; F=port/fullcheck
export PATH="$PWD/port/comb4/shim:$PATH"
export GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1
export GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1
export PC_LOCK_MINRAM_GB=5 PC_LOCK_SLOTS=1 FC_P2REUSE=1
export FC_OUT="$PWD/$O/fc" FCBIN="$PWD/$F/bin_fc10"
MINRAM=${FC10_MINRAM_GB:-6}
P=$O/progress.txt
log() { echo "$(date '+%F %T') $*" >> $P; }
[ -f $O/run.on ] && kill -0 "$(cat $O/run.pid 2>/dev/null)" 2>/dev/null && { echo "already running (pid $(cat $O/run.pid))"; exit 1; }
want=138e34cf498e11a728792d0de4471f28  # port/comb10/bin rebuilt 2026-12-24 with GOW_WINDOW_DISPLAY2 (ext 3bffa1f); was 5de768c2
if [ "$(md5sum < "$FCBIN/ps2EntryRunner.exe" 2>/dev/null | cut -c1-32)" != $want ]; then
  mkdir -p "$FCBIN"; cp port/comb10/bin/ps2EntryRunner.exe "$FCBIN/"
  [ "$(md5sum < "$FCBIN/ps2EntryRunner.exe" | cut -c1-32)" = $want ] || { log "FC10_STOPPED: runner md5 is not $want"; exit 1; }
fi
mkdir -p "$FC_OUT"; rm -f $O/stop.req
echo $$ > $O/run.pid; touch $O/run.on
trap 'rm -f $O/run.on' EXIT
powershell -NoProfile -WindowStyle Hidden -File $O/lowprio.ps1 -Marker "$(cygpath -m "$PWD/$O/run.on")" -Runner "${FC10_RUNNER_PRIO:-Normal}" > /dev/null 2>&1 &
ram() { powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" 2>/dev/null | tr -dc '0-9'; }
cfree() { df -BG /c | tail -1 | awk '{print $4}' | tr -dc '0-9'; }
log "suite start (pid $$, FC_OUT=$FC_OUT, FCBIN=$FCBIN)"
declare -A tries
while :; do
  [ -f $O/stop.req ] && { log "FC10_STOPPED (stop.req)"; exit 0; }
  it=$(python -u $O/fc10.py next 2>/dev/null | tr -d '\r')
  [ -z "$it" ] && break
  # port/fc10/nop2.req (PCSX2 not usable while the user is at the PC): an item needing a NEW PCSX2 reference is not run but
  # recorded UNCHECKED (never PASS) and queued in port/fc10/unchecked.txt for a rerun when the user is away
  if [ -f $O/nop2.req ] && [ "$(python $O/fc10.py needp2 "$it" | tr -d '\r')" = 1 ]; then
    python $O/fc10.py unchecked "$it"; log "END $it UNCHECKED (needs a new PCSX2 reference, nop2.req)"; continue
  fi
  n=$(( ${tries[$it]:-0} + 1 )); tries[$it]=$n
  if [ $n -gt 3 ]; then python -u $O/fc10.py giveup "$it" 3; log "END $it UNREACHED (giveup after 3 attempts)"; continue; fi
  w=0
  while :; do
    r=$(ram); c=$(cfree); low=0
    if [ -n "$r" ] && [ "$r" -lt "$MINRAM" ]; then low=1; fi
    if [ -n "$c" ] && [ "$c" -lt 12 ]; then low=1; fi
    [ $low = 0 ] && break
    [ $w = 0 ] && log "WAIT $it: free RAM ${r} GB (< $MINRAM) or C: ${c} GB (< 12)"
    w=1; sleep 60
    [ -f $O/stop.req ] && { log "FC10_STOPPED (stop.req)"; exit 0; }
  done
  t0=$(date +%s); log "START $it (attempt $n, free RAM $(ram) GB)"
  python -u $F/fullcheck.py run --only "$(python $O/fc10.py rx "$it" | tr -d '\r')" fc10 >> $O/run.out 2>&1
  st=$(python $O/fc10.py status "$it" | tr -d '\r')
  if [ -f $O/pause.log ] && awk -v t=$t0 '$1=="pause" && $2+0 >= t {f=1} END {exit !f}' $O/pause.log; then
    python $O/fc10.py drop "$it"; log "REDO $it: paused during its run (was $st)"; continue
  fi
  # coordinator 2026-12-24 04:2x: an UNREACHED item whose menu ran < 40 fps (PC busy) is a load artefact: redone (max 3
  # attempts in all) instead of failed; still UNREACHED after that -> kept, listed in rerun.txt
  if [ "$st" = UNREACHED ] && [ "$(python $O/fc10.py slowmenu "$it" | tr -d '\r')" = 1 ]; then
    if [ $n -lt 3 ]; then python $O/fc10.py drop "$it"; log "REDO $it: UNREACHED with a menu < 40 fps (attempt $n)"; continue; fi
    echo "$it UNREACHED after 3 attempts with a slow menu: rerun when the PC is quiet" >> $O/rerun.txt
  fi
  log "END $it $st ($(( $(date +%s) - t0 )) s)"
done
FC_OUT="$FC_OUT" python -u $F/fullcheck.py report > /dev/null 2>&1
log "FC10_DONE"
