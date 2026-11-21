#!/usr/bin/env bash
# Inventory / A-B runs of the gow2-iop PC build (docs/iop-native.md). Minimized, unfocused (pad_run.sh).
# usage: port/iopnat/inv.sh <A|B|C> <name> [ENV=VALUE ...]
#   A: boot -> title -> New Game -> scenes -> intro movie -> combat tutorial -> fight (480 s, no Skip Cutscenes)
#   B: Skip Cutscenes, New Game, debug save menu on a fresh card copy: format + save (180 s)
#   C: Skip Cutscenes, Load from the card B wrote (120 s)
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
sc=$1; name=$2; shift 2
D="$ROOT/port/iopnat/$name"; mkdir -p "$D"
EXE="${GOW_RUNNER:-$ROOT/ext/PS2Recomp-iop/out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe}"
W=$(cygpath -w "$D")
common=(GOW_RUNNER="$EXE" GOW_RUNDIR="$D" GOW_MC0="$W\card.ps2" GOW_AUDIO_PCM="$W\audio.pcm")
case $sc in
A) secs=480
   g="15:x,22:x"; for t in $(seq 200 10 290); do g="$g,$t:x"; done
   k=0; for t in $(seq 300 2 470); do k=$((k+1)); case $((k%4)) in 0) b=lleft*1;; 1|3) b=square*0.2;; 2) b=triangle*0.2;; esac; g="$g,$t:$b"; done
   caps="20,60,120,200,250,320,400,470"; extra=() ;;
B) secs=${SECS:-200}
   g="${GUION:-15:x,22:x,30:x,35:x,63:x,67:up,69:x,75:x,80:x,85:x,90:x}"; caps="${CAPS:-40,62,66,70,74,78,84,90,100,120}"
   extra=(GOW_PNACH="$(cygpath -w "$ROOT/port/vu1rec/skip.pnach")" "GOW_PNACH_SECTIONS=Skip Cutscenes" GOW_DEBUG_SAVE=${SAVEAT:-60}) ;;
C) secs=${SECS:-120}
   g="${GUION:-15:x,22:down,24:x,30:x,34:x,40:x}"; caps="${CAPS:-20,26,32,38,50,80}"
   extra=(GOW_PNACH="$(cygpath -w "$ROOT/port/vu1rec/skip.pnach")" "GOW_PNACH_SECTIONS=Skip Cutscenes") ;;
esac
[ -n "${CARD_FROM:-}" ] && cp "$CARD_FROM" "$D/card.ps2"
env "${common[@]}" "$ROOT/tools/pad_run.sh" "$secs" "iopnat/$name" "${extra[@]}" GOW_PAD_GUION="$g" GOW_PAD_CAPTURAS="$caps" "$@"
