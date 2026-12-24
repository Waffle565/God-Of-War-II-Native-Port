#!/usr/bin/env bash
# nor-gng: the PC write / skip census (GOW_MESH_CENSUS=1 GOW_NORGNG=1) on fullcheck items with port/norgng/bin
# (ext gow2-norgng), only between fc10 suite items: port/fc10/hold.req (created only if absent, removed only if ours),
# wait for the suite's HOLD line (or no suite running), then one item at a time through fullcheck.py (pc_lock per run,
# PC_LOCK_SLOTS=1, GOW_WINDOW_DISPLAY2=1 from pc_lock.sh, audio off, no pad focus). Results: port/norgng/fc/runs/<item>/run.log.
# usage: bash port/norgng/census.sh <item> [item...]
cd "$(dirname "$0")/../.."
O=port/norgng; FCD=port/fc10
export GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1 GOW_WINDOW_DISPLAY2=1
export GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1
export GOW_MESH_CENSUS=1 GOW_NORGNG=${NG_MODE:-2}  # 1 = mode A (all static blocks), 2 = mode B (vertex-source pages)
export PC_LOCK_SLOTS=1 PC_LOCK_MINRAM_GB=8 FC_P2REUSE=1
export FC_OUT="$PWD/$O/fc" FCBIN="$PWD/$O/bin"
mine=0
if [ ! -f $FCD/hold.req ]; then touch $FCD/hold.req; mine=1; fi
trap '[ $mine = 1 ] && rm -f $FCD/hold.req' EXIT
# the suite holds at its next item boundary: wait for a HOLD line newer than the last START (or no suite running)
while :; do
  [ -f $FCD/run.on ] || break
  last=$(grep -E " (START|HOLD|RELEASE) " $FCD/progress.txt | tail -1)
  case "$last" in *HOLD*) break ;; esac
  sleep 30
done
echo "$(date '+%F %T') suite held: $(tail -1 $FCD/progress.txt)"
for it in "$@"; do
  tasklist //FI "IMAGENAME eq larp.exe" 2>/dev/null | grep -qi larp && { echo "larp.exe runs: stop"; exit 1; }
  echo "$(date '+%F %T') START $it"
  python -u port/fullcheck/fullcheck.py run --no-pcsx2 --redo --only "^${it}\$" 2>&1 | tail -3
  sl=$(echo "$it" | sed 's/[^A-Za-z0-9]\+/_/g')
  mkdir -p $O/res; cp "$FC_OUT/runs/$sl/run.log" "$O/res/m${GOW_NORGNG}_$sl.log" 2>/dev/null
  echo "$(date '+%F %T') END $it"
done
