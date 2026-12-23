#!/usr/bin/env bash
# PC check runs of the text overlay (docs/texts.md): minimized, unfocused, silent (GOW_AUDIO_OUT=0).
# The PC runtime has no ioman overlay (docs/switch.md "Button icons"), so the run uses a private disc folder: hard
# links to disc/PART*.PAK, the small files copied, GODOFWAR.TOC = the overlay's GODOFWAR_nx.toc, the overlay in lang/.
# usage: tools/texts/run_pc.sh <overlay dir> <scenario> <out dir> [ENV=VALUE ...]
#   T  title -> Options -> Controller Display -> back (90 s); GUION="15:down,17:x,26:x" = Load on an empty store
#   B  New Game, debug save menu ("r1+<s>" items: relative to it) on a missing store: create save data (240 s)
#   C  Load slot 1 from the main menu, then the debug save menu: overwrite slot 1 (CARD_FROM / STORE_FROM, 95 s)
# GUION / CAPS / SECS override the scenario's pad script, capture times, length. RUNNER=<exe> (default: a private
# copy of the gow2-hw runner in <out dir>/..). NXLANG=fr|de|it|es|ru runs that language's overlay (default en).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
"$ROOT/port/hw/diskcheck.sh" || exit 1
ov=$1; sc=$2; D=$3; shift 3
DISC="$(dirname "$D")/disc_texts"
mkdir -p "$DISC/lang"
for f in "$ROOT"/disc/*; do
    b=$(basename "$f"); [ -f "$f" ] || continue
    case $b in host_shot.png|Mcd00*) continue ;; PART*.PAK) [ -e "$DISC/$b" ] || ln "$f" "$DISC/$b" ;; *) cp -u "$f" "$DISC/" ;; esac
done
cp "$ROOT/disc/.disc_layout" "$ROOT/disc/.disc_meta" "$DISC/"
cp "$ov"/* "$DISC/lang/"
L=${NXLANG:-en}
if [ "$L" = en ]; then cp "$ov/GODOFWAR_nx.toc" "$DISC/GODOFWAR.TOC"; else cp "$ov/GODOFWAR_${L}_nx.toc" "$DISC/GODOFWAR.TOC"; fi
EXE="${RUNNER:-$(dirname "$D")/ps2EntryRunner.exe}"
[ -f "$EXE" ] || cp "$ROOT/port/comb10/bin/ps2EntryRunner.exe" "$EXE"  # was ext/PS2Recomp-gstex/out (deleted 2026-12-23, disk-list phase 3)
grep -aq GOW_AUDIO_OUT "$EXE" || { echo "runner without the GOW_AUDIO_OUT mute: no PC run"; exit 1; }
rm -rf "$D"; mkdir -p "$D"; W=$(cygpath -w "$D")
SK=(GOW_PNACH="$(cygpath -w "$ROOT/port/vu1rec/skip.pnach")" "GOW_PNACH_SECTIONS=Skip Cutscenes")
case $sc in
T) secs=${SECS:-90}; g="${GUION:-15:down,17:down,19:x,22:down,23.5:down,25:down,26.5:down,28:down,29.5:down,31:x,36:triangle,39:triangle}"
   caps="${CAPS:-18,21,30,33,38,42}"; extra=() ;;
B) secs=${SECS:-240}; g="${GUION:-15:x,22:x,30:x,35:x,r1+4:x,r1+8:up,r1+10:x,r1+15:x,r1+19:x,r1+23:x}"
   caps="${CAPS:-$(seq -s, 60 2 236)}"; extra=("${SK[@]}" GOW_DEBUG_SAVE=${SAVEAT:-60}) ;;
C) secs=${SECS:-95}; g="${GUION:-15:down,17:x,21:x,25:x,29:x,r1+4:x,r1+8:x,r1+11:up,r1+13:x,r1+18:x,r1+22:x}"
   caps="${CAPS:-18,20,22,24,26,28,$(seq -s, 48 2 90)}"; extra=(GOW_DEBUG_SAVE=${SAVEAT:-45}) ;;
*) echo "scenario T|B|C"; exit 1 ;;
esac
[ -n "${CARD_FROM:-}" ] && cp "$CARD_FROM" "$D/card.ps2"
[ -n "${STORE_FROM:-}" ] && cp -r "$STORE_FROM" "$D/card.saves"
cd "$D"
env GOW_WINDOW_BACKGROUND=1 GOW_PAD_TEST=1 GOW_FPS_LOG=5 GOW_AUDIO_OUT=0 GOW_SILENT=1 GOW_MC0="$W\\card.ps2" \
    PS2X_DISC_OVERLAY=lang/${L}_${L}_nx.layout "${extra[@]}" GOW_PAD_GUION="$g" GOW_PAD_CAPTURAS="$caps" "$@" \
    "$EXE" "$(cygpath -w "$DISC/SCUS_974.81")" > "$D/run.log" 2>&1 &
pid=$!
sleep 2; winpid=$(cat /proc/$pid/winpid 2>/dev/null)
sleep "$secs"
kill -9 "$pid" 2>/dev/null  # this runner only (never by image name)
[ -n "$winpid" ] && taskkill //PID "$winpid" //F >/dev/null 2>&1  # the exe itself, should kill miss it
wait 2>/dev/null
for f in gow_pad_test_*.ppm; do
    [ -f "$f" ] && python -I "$ROOT/tools/ppm2png.py" "$f" "${f%.ppm}.png" && rm -f "$f"
done
grep -a -E '\[disc\] overlay|\[mc2\]|language' run.log | head -8
echo "out: $D"
