#!/usr/bin/env bash
# gow2-hw4 PC runs (copy of port/hw/run.sh + A) (minimized, unfocused, pad_run.sh), from port/iopnat/inv.sh.
# usage: port/hw/run.sh <B|C|S|M> <name> [ENV=VALUE ...]
#   A: boot, title, New Game, scenes, intro movie, combat tutorial, fights (480 s, no Skip Cutscenes)
#   B: Skip Cutscenes, New Game, debug save menu: format (missing card) + save (200 s)
#   S: like B on an existing card (save into the next slot, no format prompt)
#   C: Skip Cutscenes, Load from the main menu (120 s)
#   M: New Game + the intro movie at once (GOW_MOVIE_NOW), movie / scratchpad / IO diagnostics (200 s)
# CARD_FROM=<card image> copies a card to <run>/card.ps2 first; STORE_FROM=<dir> copies a store to <run>/card.saves.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
"$ROOT/port/hw/diskcheck.sh" || exit 1
sc=$1; name=$2; shift 2
D="$ROOT/port/hw4/$name"; rm -rf "$D"; mkdir -p "$D"
EXE="${GOW_RUNNER:-$ROOT/ext/PS2Recomp-gstex/out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe}"
W=$(cygpath -w "$D")
grep -aq GOW_AUDIO_OUT "$EXE" || { echo "runner without the GOW_AUDIO_OUT mute (ext 92639e9): no PC run"; exit 1; }
common=(GOW_AUDIO_OUT=0 GOW_RUNNER="$EXE" GOW_RUNDIR="$D" GOW_MC0="$W\card.ps2" GOW_MC2_TRACE=1 GOW_SILENT=1)
SK=(GOW_PNACH="$(cygpath -w "$ROOT/port/vu1rec/skip.pnach")" "GOW_PNACH_SECTIONS=Skip Cutscenes")
case $sc in
A) secs=${SECS:-480}
   g="15:x,22:x"; for t in $(seq 200 10 290); do g="$g,$t:x"; done
   k=0; for t in $(seq 300 2 470); do k=$((k+1)); case $((k%4)) in 0) b=lleft*1;; 1|3) b=square*0.2;; 2) b=triangle*0.2;; esac; g="$g,$t:$b"; done
   g="${GUION:-$g}"; caps="${CAPS:-20,60,120,200,250,320,400,470}"; extra=() ;;
B) secs=${SECS:-200}
   g="${GUION:-15:x,22:x,30:x,35:x,63:x,67:up,69:x,75:x,80:x,85:x,90:x}"; caps="${CAPS:-40,62,66,70,74,78,84,90,100,120}"
   extra=("${SK[@]}" GOW_DEBUG_SAVE=${SAVEAT:-60}) ;;
S) secs=${SECS:-200}
   g="${GUION:-15:x,22:x,30:x,35:x,63:x,66:down,68:x,72:x,76:x,80:x,85:x,90:x}"; caps="${CAPS:-40,62,65,67,70,74,78,84,90,100,120}"
   extra=("${SK[@]}" GOW_DEBUG_SAVE=${SAVEAT:-60}) ;;
M) secs=${SECS:-200}
   g="${GUION:-15:x,19:x,23:x}"; caps="${CAPS:-30,45,60,75,90,105,120,135,150,165,180,195}"
   extra=(GOW_MOVIE_NOW=1 GOW_MPEG_DIAG=1 GOW_SPR_DIAG=1 GOW_IO_HIST=30 GOW_AUDIO_STATS=1) ;;
C) secs=${SECS:-120}
   g="${GUION:-15:x,22:down,24:x,30:x,34:x,40:x}"; caps="${CAPS:-20,26,32,38,50,80}"
   extra=("${SK[@]}") ;;
esac
[ -n "${CARD_FROM:-}" ] && cp "$CARD_FROM" "$D/card.ps2"
[ -n "${STORE_FROM:-}" ] && cp -r "$STORE_FROM" "$D/card.saves"
env "${common[@]}" "$ROOT/tools/pad_run.sh" "$secs" "hw4/$name" "${extra[@]}" GOW_PAD_GUION="$g" GOW_PAD_CAPTURAS="$caps" "$@"
