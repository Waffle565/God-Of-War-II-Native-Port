#!/usr/bin/env bash
# gow2-fullcheck: one PC run of the port (docs/fullcheck.md), called by fullcheck.py under the PC run lock.
# usage: run_port.sh <run dir> <secs> <pad script> <capture times> [ENV=VALUE ...]
#   CARD_FROM=<.ps2> copied to <run>/card.ps2 (slot 1, GOW_NATIVE_MC2=0: the card image is the save medium, as in PCSX2).
#   FCBIN=<dir> runner dir (default port/fullcheck/bin). Silent, background window, no host pad (scripted pad only), the
#   Switch default's GPU mesh configuration (as port/pcsx2cmp/portrun.sh). Watches the process every 2 s: an early exit
#   is written to <run>/exit.txt ("exit <code> at <s>"), else "killed at <s>". Kills only its own exe (whole tree).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
D=$1; SECS=$2; GUION=$3; CAPS=$4; shift 4
BIN="${FCBIN:-$ROOT/port/fullcheck/bin}"
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 3; }
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -dc '0-9')
[ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 4; }
# gow2-iopnat3 (2026-12-23): killmine kills only THIS run's exe tree, by its Windows pid (/proc/<pid>/winpid). The old
# selector (every *\fullcheck\bin*\ps2EntryRunner.exe) killed the run in the other PC lock slot whenever a run ended:
# "exit 1 at <s>" CRASH results (taskkill's exit code) since the 2-slot lock. Fallback without a winpid: the exe path of
# this run's own FCBIN only.
WP=""
PSSEL='Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -eq "'"$(cygpath -w "$BIN")"'\ps2EntryRunner.exe" }'
killmine() {
  if [ -n "$WP" ]; then taskkill //PID "$WP" //T //F >/dev/null 2>&1
  else powershell -NoProfile -c "$PSSEL | ForEach-Object { taskkill /PID \$_.ProcessId /T /F }" >/dev/null 2>&1; fi
}
[ -n "${CARD_FROM:-}" ] && CARD_FROM="$(cd "$(dirname "$CARD_FROM")" && pwd)/$(basename "$CARD_FROM")"
rm -rf "$D"; mkdir -p "$D"; cd "$D"
W="$(cygpath -w "$D")"
[ -n "${CARD_FROM:-}" ] && { cp "$CARD_FROM" "$D/card.ps2" || exit 1; }
# cpu2-chk (2026-12-25, docs/pc-test-windows.md): PC_DESKTOP=<name> runs the exe on that separate hidden desktop
# (port/hw/gowdesk/gowdesk.exe run: CreateDesktop + STARTUPINFO.lpDesktop, env / std handles / exit code passed through).
LAUNCH=(); [ -n "${PC_DESKTOP:-}" ] && LAUNCH=("$ROOT/port/hw/gowdesk/gowdesk.exe" run "$PC_DESKTOP")
env GOW_PC_NOPAD=1 GOW_AUDIO_OUT=0 GOW_SILENT=1 GOW_WINDOW_BACKGROUND=1 GOW_PAD_TEST=1 GOW_FPS_LOG=5 \
    GOW_GPU_MESH=0x3FFF35 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_NATIVE_MC2=0 GOW_DEBUG_SAVE=99999 GOW_THREAD_WATCH=${FC_WATCH:-15} \
    GOW_PAD_GUION="$GUION" GOW_PAD_CAPTURAS="$CAPS" GOW_MC0="$W\\card.ps2" "$@" \
    "${LAUNCH[@]}" "$BIN/ps2EntryRunner.exe" "$(cygpath -w "$ROOT/disc/SCUS_974.81")" > "$D/run.log" 2>&1 &
pid=$!
WP=$(cat /proc/$pid/winpid 2>/dev/null || true)
trap 'killmine; kill -9 $pid 2>/dev/null' EXIT INT TERM
t0=$(date +%s); res=""
while :; do
  sleep 2
  now=$(( $(date +%s) - t0 ))
  if ! kill -0 $pid 2>/dev/null; then wait $pid; res="exit $? at $now"; break; fi
  [ $now -ge "$SECS" ] && { res="killed at $now"; break; }
done
killmine; kill -9 $pid 2>/dev/null; wait 2>/dev/null
echo "$res" > "$D/exit.txt"
echo "run $D: $res, shots $(ls gow_pad_test_*.ppm 2>/dev/null | wc -l)"
