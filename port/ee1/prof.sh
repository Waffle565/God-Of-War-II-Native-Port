#!/bin/bash
# gow2-ee1 (copy of port/prof1/prof.sh, card = port/hw/con1/hw_test.mcd copy) gow2-prof1 console profiling session (run from the GoW1 repo root: tools/switch_lib.sh), handheld, on the INSTALLED
# CURRENT_DEFAULT (nothing new is installed; only env.txt switches). Scenario = console_hw.sh phase Pb (guest pad script:
# New Game with Skip Cutscenes, debug save into slot 2 of a test card COPY at 60 s, then ~140 s of attacks).
# usage: prof.sh <out dir> <run>...   run = <name>:<clocks d|m>:<extra env, ';'-separated>
#   e.g. prof.sh port/prof1/con1 "b1:d:" "s1:d:GOW_PC_SAMPLE=1000;GOW_PC_SAMPLE_THREADS=GameThread,GSWorker,GSStage,GSThread"
# Every exit (EXIT/INT/TERM) restores the default named by the CURRENT_DEFAULT line (put + md5 read-back), deletes the
# test env.txt / pnach / card / store / pcs files and removes port/switch/console.lock.
set -u
G2="/c/Users/lovas/Claude/God Of War II"
R=$1; shift
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
def_now() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/^CURRENT_DEFAULT: *//; s/ .*//"; }
def_md5() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/.*main_md5=//; s/ .*//"; }
CARD=switch/gow2/prof_test.mcd
PCS="GameThread GSWorker GSStage GSThread IopRun"
source tools/switch_lib.sh
RED="$G2/port/hw/redact_run.py"
exec > >(python -I "$RED") 2>&1
B() { for k in 1 2 3; do timeout 60 python -I "$RED" python -I tools/switch_bot.py "$@" 2>/dev/null && return 0; sleep 3; done; return 1; }
F() {
  local tool=tools/switch_mtp.py to=300 wait=10
  [ "$SW_T" = ftp ] && { tool=tools/switch_ftp.py; to=600; wait=3; }
  for k in 1 2 3; do timeout $to python -I "$RED" python -I $tool "$@" && return 0; [ "$1" = rm ] && return 1; sleep $wait; done; return 1
}
TREE() { python -I "$RED" python -I "$G2/port/hw/ftp_tree.py" "$@"; }
GAME_TID=0100D0D0600C0000
mkdir -p "$R"
source "$G2/port/hw/console_lock.sh" # gow2-gpu12: atomic take, owner-only release
lock_take "$LOCK" "gow2-ee1 $(date '+%Y-%m-%d %H:%M') (profiling on the installed default)" || exit 1
cleanup_card() { # the test card and its stores (+ gow2-hw4's orphan hw_test.saves, coordinator 2026-11-13)
  F rm $CARD >/dev/null 2>&1; F rm $CARD.bak >/dev/null 2>&1
  local s=${CARD%.mcd}.saves d k
  for d in $s $s.bak $s.tmp $s.bak.tmp switch/gow2/hw_test.saves; do   # sys-ftpd drops some commands: retry, check
    for k in 1 2 3; do F ls switch/gow2 2>/dev/null | grep -qE " ${d##*/}[[:space:]]*$" || break; TREE rmtree $d >/dev/null 2>&1; done
  done
}
cleanup_tests() {
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1
  for t in $PCS; do F rm switch/gow2/pcs_$t.txt >/dev/null 2>&1; done
  cleanup_card
}
restore() {
  trap - EXIT INT TERM
  sw_transfer >/dev/null
  t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$R"
  local d DEF; d=$(def_now); DEF="$G2/port/switch/out/$d/$EX"
  if [ -f "$DEF/main" ] && [ "$(md5sum "$DEF/main" | cut -d' ' -f1)" = "$(def_md5)" ]; then
    echo "restoring $d"
    F put "$DEF/main" $EX >/dev/null; F put "$DEF/main.npdm" $EX >/dev/null
    F get $EX/main "$R/readback_main" >/dev/null
    echo "readback md5 $(md5sum "$R/readback_main" | cut -d' ' -f1) default $(def_md5)"
    rm -f "$R/readback_main"
  else echo "DEFAULT $d missing or md5 != CURRENT_DEFAULT: not reinstalled"; fi
  cleanup_tests
  # coordinator rule 2026-11-13: logs copied to the PC are deleted from the SD; report the space
  for f in log.txt log_prev.txt; do F get switch/gow2/$f "$R/end_$f" >/dev/null 2>&1 && gzip -f "$R/end_$f" && F rm switch/gow2/$f >/dev/null 2>&1; done
  F ls switch/gow2 > "$R/final_ls.txt" 2>&1
  timeout 150 python -I "$RED" python -I "$G2/port/prof1/sdspace.py" 2>&1 | sed 's/^/sd end: /'
  extra=$(awk '{print $NF}' "$R/final_ls.txt" | tr -d '' | grep -v -x -E 'users|lang|logs' | tr '
' ' ')
  [ -n "$extra" ] && echo "SD switch/gow2 still has: $extra" || echo "SD switch/gow2: only users / lang / logs"
  lock_release "$LOCK"
  echo "restored"
}
trap restore EXIT INT TERM
sw_transfer
F get $EX/main "$R/pre_main" >/dev/null
pre=$(md5sum "$R/pre_main" | cut -d' ' -f1); rm -f "$R/pre_main"
echo "installed $pre, CURRENT_DEFAULT $(def_now) $(def_md5)"
timeout 150 python -I "$RED" python -I "$G2/port/prof1/sdspace.py" 2>&1 | sed 's/^/sd start: /'
[ "$pre" = "$(def_md5)" ] || { echo "installed main is not the default: stop"; exit 1; }
cleanup_tests   # leftovers of an earlier session
F put "$G2/port/switch/logs/gpu4/gow2.pnach" switch/gow2 >/dev/null || exit 1
g="15:x,20:x,25:x,30:x,35:x,40:x,45:x,50:x,r1+12:x,r1+20:lright*0.3,r1+23:x,r1+33:x,r1+37:x"
for k in $(seq 0 140); do case $((k % 6)) in 0) b=x;; 1|3) b=triangle;; *) b=square;; esac; g="$g,r1+$((45 + k)):$b*0.2"; done
for run in "$@"; do
  name=${run%%:*}; rest=${run#*:}; clk=${rest%%:*}; extra=${rest#*:}
  S="$R/$name"; mkdir -p "$S"
  cp "$G2/port/hw/con1/hw_test.mcd" "$R/prof_test.mcd"; F put "$R/prof_test.mcd" switch/gow2 >/dev/null || exit 1; rm -f "$R/prof_test.mcd"
  for t in $PCS; do F rm switch/gow2/pcs_$t.txt >/dev/null 2>&1; done
  { [ "$clk" = m ] && printf '%s\n' GOW_EMC_MHZ=max GOW_GPU_MHZ=max
    printf '%s\n' GOW_PERF_DIAG=1 "GOW_MC0=sdmc:/$CARD" PS2X_IOP_NATIVE_STATS=1 GOW_AUDIO_STATS=1 GOW_DEBUG_SAVE=60 \
      GOW_PNACH=sdmc:/switch/gow2/gow2.pnach "GOW_PNACH_SECTIONS=Skip Cutscenes" GOW_PAD_TEST=1 "GOW_PAD_GUION=$g"
    [ -n "$extra" ] && echo "$extra" | tr ';' '\n'; } > "$S/env.txt"
  sw_ready "$S"; F put "$S/env.txt" switch/gow2 >/dev/null || exit 1
  B pad pro >/dev/null
  sw_launch "$S" || exit 1
  B pad pro >/dev/null
  for i in $(seq 1 12); do sleep 10; [ $i = 4 ] || [ $i = 12 ] && B shot "$S/s_$i.jpg" >/dev/null; done
  sleep 200; B shot "$S/fight_end.jpg" >/dev/null
  sw_close "$S"; sleep 2
  F get switch/gow2/log.txt "$S/log.txt" >/dev/null || echo "log not pulled"
  for t in $PCS; do F get switch/gow2/pcs_$t.txt "$S/pcs_$t.txt" >/dev/null 2>&1 && gzip -f "$S/pcs_$t.txt"; done
  grep -a 'clocks (Hz' "$S/log.txt" 2>/dev/null | head -1
  gzip -f "$S/log.txt"; echo "run $name done"
  cleanup_card
done
