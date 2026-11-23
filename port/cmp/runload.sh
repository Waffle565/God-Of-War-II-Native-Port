#!/usr/bin/env bash
# pcsx2-fix: port/cmp/run.sh with the card load flow, retried (up to 3x) when the title missed the pad script (no 3 -> 5)
# usage: port/cmp/runload.sh <name> <secs> <pad script> <captures> [ENV=..]
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
for i in 1 2 3; do
  CARD_FROM="$ROOT/port/pcsx2cmp/cards/rhodes.ps2" bash "$ROOT/port/cmp/run.sh" "$@" GOW_DEBUG_SAVE=99999 | tail -1
  grep -q "game state 3 -> 5" "$ROOT/port/cmp/runs/$1/run.log" && { echo "load flow ok (try $i)"; exit 0; }
  echo "title missed the pad script (try $i)"
done
exit 1
