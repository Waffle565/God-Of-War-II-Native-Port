#!/usr/bin/env bash
# pcsx2-fix: port/pcsx2cmp/portrun.sh on the gow2-cmp runner (port/cmp/bin), own lock. PC run of the port for the PCSX2 comparison (docs/pcsx2-compare.md): silent, background window, no host pad, the
# Switch default's GPU mesh configuration (gs_mesh.h __SWITCH__ defaults: mask 0x3FFF35, TAIL=1, AFAIL=1, part B on).
# CMPBIN=<dir under port/cmp> (default bin): which runner copy (bin0 = the pcsx2cmp baseline copy).
# usage: port/cmp/run.sh <name> <secs> <pad script> <capture times> [ENV=VALUE ...]
#   CARD_FROM=<.ps2>: copied to <run>/card.ps2 first (slot 1; GOW_NATIVE_MC2=0 keeps the card image as the save medium,
#   so PCSX2 can read the same file). Shots: <run>/gow_pad_test_<n>.png. Refuses to start while its own runner runs.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NAME=$1; SECS=$2; GUION=$3; CAPS=$4; shift 4
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -dc '0-9')
[ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
# only this tool's copy of the runner (its own exe path); `env` spawns it as a separate Windows process
PSSEL='Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -like "*\port\cmp\bin*\ps2EntryRunner.exe" }'
mine() { powershell -NoProfile -c "@($PSSEL).Count" | tr -dc '0-9'; }
killmine() { powershell -NoProfile -c "$PSSEL | ForEach-Object { taskkill /PID \$_.ProcessId /T /F }" >/dev/null 2>&1; }
[ "$(mine)" != 0 ] && { echo "a pcsx2cmp runner is still running"; exit 1; }
[ -n "${CARD_FROM:-}" ] && CARD_FROM="$(cd "$(dirname "$CARD_FROM")" && pwd)/$(basename "$CARD_FROM")"
D="$ROOT/port/cmp/runs/$NAME"; rm -rf "$D"; mkdir -p "$D"; cd "$D"
W="$(cygpath -w "$D")"
[ -n "${CARD_FROM:-}" ] && { cp "$CARD_FROM" "$D/card.ps2" || exit 1; }
env GOW_PC_NOPAD=1 GOW_AUDIO_OUT=0 GOW_SILENT=1 GOW_WINDOW_BACKGROUND=1 GOW_PAD_TEST=1 GOW_FPS_LOG=5 \
    GOW_GPU_MESH=0x3FFF35 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_NATIVE_MC2=0 \
    GOW_PAD_GUION="$GUION" GOW_PAD_CAPTURAS="$CAPS" GOW_MC0="$W\\card.ps2" "$@" \
    "$ROOT/port/cmp/${CMPBIN:-bin}/ps2EntryRunner.exe" "$(cygpath -w "$ROOT/disc/SCUS_974.81")" > "$D/run.log" 2>&1 &
pid=$!
trap 'killmine; kill -9 $pid 2>/dev/null' EXIT INT TERM
sleep "$SECS"
killmine; kill -9 $pid 2>/dev/null; wait 2>/dev/null
for f in gow_pad_test_*.ppm; do
    [ -f "$f" ] && python -I "$ROOT/tools/ppm2png.py" "$f" "${f%.ppm}.png" && rm -f "$f"
done
grep -c "gow2-pad:test" "$D/run.log"; grep "gow2-fps" "$D/run.log" | tail -1
echo "run: $D"
