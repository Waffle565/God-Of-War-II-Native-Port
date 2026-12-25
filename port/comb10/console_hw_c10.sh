#!/bin/bash
# gow2-comb10: copy of port/pgo/console_hw_pgo.sh + the session-wide lock (SESS_TOKEN) of port/comb8/console_hw_c8.sh;
# serves both comb10 sessions (s1 GEN profile + Load checks, s2 USE fights / KCHECK).
# gow2-pgo: copy of port/comb4/console_hw_clk.sh; after every run the instrumented build's counters
# (sdmc:/switch/gow2/pgo/*.gcda, written by the runtime at GOW_PGO_DUMP_AT) are pulled to <run>/pgo and deleted from
# the SD card (cleanup_tests deletes the folder too, so the SD ends with logs / users / lang + the default).
# gow2-comb4: copy of port/ram/console_hw_ram.sh; CLOCK_ENV (default "GOW_EMC_MHZ=max GOW_GPU_MHZ=max") = the clock lines
# of env.txt, CLOCK_ENV= (empty) writes none (the runtime's own default clocks, ext gow2-comb4 e0079f4).
# gow2-ram: copy of port/ee1/console_hw.sh with LOAD_STAY (phases 2 / 3 stay in the loaded level and shoot)
# gow2-hw1 console check (run from the GoW1 repo root), handheld, test card copies only (GOW_MC0 = a test path, never
# a user's users/<uid>/play.mcd). From gow2-iopn12's console_snd12.sh.
#   U: back up every users/<uid>/ save file (read only) to port/hw/user_saves_backup/<date>/
#   P: the CURRENT DEFAULT (installed, untouched): run 1 only, fight fps baseline (card image path)
#   Pb: the CURRENT DEFAULT: the same pad-script save + fight as 1b (paired fps baseline, gow2-hw4)
#   M: test update: New Game + intro movie at once (GOW_MOVIE_NOW), MPEG / audio stats, shots
#   1: test update: New Game (Skip Cutscenes), debug save into slot 2 of hw_test (card copy, migrated to hw_test.saves),
#      fight fps
#   2: test update: boot, Load slot 2 (the console's native save) -> gameplay
#   3: test update: boot on hw_mig.mcd (a copy of an existing console-written card, migrated at start), Load slot 1
# then restore: default back (read back by md5), test env.txt / pnach / cards / stores deleted, lock removed.
# usage: console_hw.sh <update name> <out dir> [phases, default "U P M 1 2 3"]
set -u
G2="/c/Users/lovas/Claude/God Of War II"
UPD=$1; R=$2; PHASES=${3:-U P M 1 2 3}
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
def_now() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/^CURRENT_DEFAULT: *//; s/ .*//"; }  # only the CURRENT_DEFAULT line (coordinator rule)
def_md5() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/.*main_md5=//; s/ .*//"; }
# TREE: defined after tools/switch_lib.sh (redacted)
CARD=switch/gow2/hw_test.mcd
MIG=switch/gow2/hw_mig.mcd
source tools/switch_lib.sh
# privacy (gow2-iopn33): the console address / FTP login never reach the terminal or a run file. Every console tool
# runs through port/hw/redact_run.py (its stdout / stderr redacted, exit code kept), and all of this script's own
# output is filtered too (sw_* helpers of tools/switch_lib.sh call python directly).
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
# gow2-iopnat: one lock for a whole session (port/comb10/sess*.sh takes it, SESS_TOKEN = its content): no take / release
# per run here, so other sessions cannot slip in between runs
if [ -n "${SESS_TOKEN:-}" ]; then
  [ "$(cat "$LOCK" 2>/dev/null)" = "$SESS_TOKEN" ] || { echo "session lock not held: $(cat "$LOCK" 2>/dev/null)"; exit 1; }
  lock_release() { :; }
else
  lock_take "$LOCK" "${AGENT:-gow2-hw4} $(date '+%Y-%m-%d %H:%M') ($UPD)" || exit 1
fi
installed=default
install() { # <exefs dir> <label>
  F put "$1/main" $EX >/dev/null || exit 1
  F put "$1/main.npdm" $EX >/dev/null || exit 1
  F get $EX/main "$R/inst_main" >/dev/null; echo "installed $2 md5 $(md5sum "$R/inst_main" | cut -d' ' -f1) (want $(md5sum "$1/main" | cut -d' ' -f1))"; rm -f "$R/inst_main"
  installed=$2
}
pgo_rm() { # (gow2-pgo) the counters folder, retried until a working listing no longer shows it
  for t in 1 2 3 4 5; do TREE rmtree switch/gow2/pgo >/dev/null 2>&1; out=$(F ls switch/gow2 2>/dev/null) && [ -n "$out" ] || { sleep 3; continue; }
    echo "$out" | grep -qE " pgo[[:space:]]*$" || return 0; sleep 2; done
  echo "PGO FOLDER NOT VERIFIED GONE"; }
cleanup_tests() {
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1
  for t in GameThread GSWorker GSStage GSThread; do F rm switch/gow2/pcs_$t.txt >/dev/null 2>&1; done # (gow2-ee2: a sample file left when the FTP dropped)
  pgo_rm
  [ -n "${REC_SRC:-}" ] && F rm "switch/gow2/${REC_SRC##*/}" >/dev/null 2>&1 # (gow2-pgo) phase R's recording
  for c in $CARD $MIG; do
    F rm $c >/dev/null 2>&1; F rm $c.bak >/dev/null 2>&1
    s=${c%.mcd}.saves
    for d in $s $s.bak $s.tmp; do # (gow2-nat19: retried until gone: an FTP 451 left a store that changed the next save menu)
      gone=0 # (gow2-nat23: gone only on a listing that worked: a timed-out LIST had left con1's store, the next save hit "Overwrite?")
      for t in 1 2 3 4 5; do TREE rmtree $d >/dev/null 2>&1; out=$(F ls switch/gow2 2>/dev/null) && [ -n "$out" ] || { sleep 3; continue; }
        echo "$out" | grep -qE " ${d##*/}[[:space:]]*$" || { gone=1; break; }; sleep 2; done
      [ $gone = 1 ] || echo "STORE NOT VERIFIED GONE: $d"
    done
  done
}
restore() {
  trap - EXIT INT TERM
  sw_transfer >/dev/null
  t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$R"
  TREE gettree switch/gow2/hw_test.saves "$R/store_after" >/dev/null 2>&1
  local d DEF; d=$(def_now); DEF="$G2/port/switch/out/$d/$EX"
  [ -f "$DEF/main" ] || { echo "DEFAULT $d NOT FOUND: console left with $installed"; lock_release "$LOCK"; exit 1; }
  [ "$(md5sum "$DEF/main" | cut -d' ' -f1)" = "$(def_md5)" ] || { echo "DEFAULT $d main md5 != CURRENT_DEFAULT main_md5: not installed, console left with $installed"; lock_release "$LOCK"; exit 1; }
  echo "restoring $d"
  F put "$DEF/main" $EX >/dev/null; F put "$DEF/main.npdm" $EX >/dev/null
  F get $EX/main "$R/readback_main" >/dev/null
  echo "readback md5 $(md5sum "$R/readback_main" | cut -d' ' -f1) default $(md5sum "$DEF/main" | cut -d' ' -f1)"
  rm -f "$R/readback_main"
  cleanup_tests
  F ls switch/gow2 > "$R/final_ls.txt" 2>&1
  lock_release "$LOCK"
  echo "restored"
  exit 0 # (gow2-nat23: a TERM used to run restore and then go on with the next phase, without the lock)
}
trap restore EXIT INT TERM
sw_transfer
envf() { # <file> <card> <debug save s> [pnach: 1/0] [extra...]
  local f=$1 card=$2 ds=$3 pn=${4:-1}; shift 4
  { printf '%s\n' ${CLOCK_ENV-GOW_EMC_MHZ=max GOW_GPU_MHZ=max} GOW_PERF_DIAG=1 "GOW_MC0=sdmc:/$card" PS2X_IOP_NATIVE_STATS=1 \
      GOW_AUDIO_STATS=1 GOW_MC2_TRACE=1 "GOW_DEBUG_SAVE=$ds"
    [ "$pn" = 1 ] && printf '%s\n' GOW_PNACH=sdmc:/switch/gow2/gow2.pnach "GOW_PNACH_SECTIONS=Skip Cutscenes"
    for x in "$@"; do echo "$x"; done; } > "$f"
}
start() { # <run dir> <env file>
  sw_ready "$1"; F put "$2" switch/gow2 >/dev/null || exit 1
  B pad pro >/dev/null
  sw_launch "$1" || exit 1
  B pad pro >/dev/null
}
finish() { # <run dir>
  sw_close "$1"; sleep 2
  F get switch/gow2/log.txt "$1/log.txt" >/dev/null || echo "log not pulled"
  if [ $installed = test ]; then # (gow2-pgo) this run's counters: file by file (sizes from the listing), missing / short
    # ones fetched again, up to 8 rounds (a whole-tree pull lost files to FTP timeouts and took minutes per try)
    local lst want got=0 r n sz
    mkdir -p "$1/pgo"
    lst=$(F ls switch/gow2/pgo 2>/dev/null | awk '$NF ~ /[.]gcda$/ {print $5, $NF}')
    want=$(printf '%s\n' "$lst" | grep -c "[.]gcda$")
    for r in 1 2 3 4 5 6 7 8; do
      [ "$want" -gt 0 ] || break
      got=0
      while read -r sz n; do
        [ -n "$n" ] || continue
        [ "$(stat -c %s "$1/pgo/$n" 2>/dev/null)" = "$sz" ] || { rm -f "$1/pgo/$n"; F get "switch/gow2/pgo/$n" "$1/pgo/$n" >>"$1/pgo_err.txt" 2>&1 </dev/null; }
        [ "$(stat -c %s "$1/pgo/$n" 2>/dev/null)" = "$sz" ] && got=$((got + 1))
      done <<< "$lst"
      [ "$got" -ge "$want" ] && break
    done
    rm -f "$1/pgo"/*.part
    echo "pgo: $got of $want .gcda pulled ($1); $(grep -a 'pgo. dump' "$1/log.txt" 2>/dev/null | tr '\n' ' ')"
    pgo_rm
  fi
  if grep -q "GOW_PC_SAMPLE" "$1/env.txt" 2>/dev/null; then # (gow2-nat30: a sampler run on a test build: its pcs files)
    for t in GameThread GSWorker GSStage GSThread; do F get switch/gow2/pcs_$t.txt "$1/pcs_$t.txt" >/dev/null 2>&1 && gzip -f "$1/pcs_$t.txt"; F rm switch/gow2/pcs_$t.txt >/dev/null 2>&1; done
  fi
  if [ $installed = test ] || [ $installed = test2 ]; then # default acceptance (docs/status.md): both master-override lines in the log
    local miss=""
    grep -aq "\[mc2\] native save store" "$1/log.txt" 2>/dev/null || miss="$miss native-save-store"
    grep -aq "\[gow2-hw\] direct hardware calls: on" "$1/log.txt" 2>/dev/null || miss="$miss direct-hardware"
    # gpu-mile3: a crash / hang must not pass (update_mile4 crashed ~10 s after boot and still printed ACCEPT ok): the
    # game's own perf line ([gow-perf] t=, GOW_PERF_DIAG=1 in every env.txt) has to reach ACCEPT_MIN_T s (default 60)
    local lastT
    lastT=$(grep -ao "\[gow-perf\] t=[0-9]*" "$1/log.txt" 2>/dev/null | tail -1 | sed 's/.*t=//')
    [ "${lastT:-0}" -ge "${ACCEPT_MIN_T:-60}" ] 2>/dev/null || miss="$miss alive(last-perf-t=${lastT:-none},crash-or-hang)"
    if [ -z "$miss" ]; then echo "ACCEPT ok ($1)"; else echo "ACCEPT MISSING$miss ($1)"; fi
  fi
}
run_save() { # <run dir>: New Game, save into slot 2, fight
  local S=$1
  start "$S" "$S/env.txt"
  t0=$(date +%s)
  while [ $(( $(date +%s) - t0 )) -lt 50 ]; do B click A >/dev/null; sleep 5; done
  sleep $(( 70 - ($(date +%s) - t0) ))
  B shot "$S/save_1.jpg" >/dev/null; B click A >/dev/null; sleep 6
  B shot "$S/save_2.jpg" >/dev/null; B click DRIGHT >/dev/null; sleep 2
  B shot "$S/save_3.jpg" >/dev/null; B click A >/dev/null; sleep 10
  B shot "$S/save_4.jpg" >/dev/null; B click A >/dev/null; sleep 4
  B shot "$S/save_5.jpg" >/dev/null; B click A >/dev/null; sleep 4
  B shot "$S/fight_start.jpg" >/dev/null
  t0=$(date +%s); k=0
  while [ $(( $(date +%s) - t0 )) -lt ${FSECS:-150} ]; do
    k=$((k+1)); case $((k % 6)) in 0) B click A >/dev/null ;; 1|3) B click Y >/dev/null ;; *) B click X >/dev/null ;; esac; sleep 1
  done
  B shot "$S/fight_end.jpg" >/dev/null
  finish "$S"
}
run_load() { # <run dir> <slot moves right>
  local S=$1 moves=$2
  start "$S" "$S/env.txt"
  for i in $(seq 1 8); do B shot "$S/menu_$i.jpg" >/dev/null; sleep 3; done
  B click DDOWN >/dev/null; sleep 1; B shot "$S/load_1.jpg" >/dev/null; B click A >/dev/null; sleep 6   # Load
  B shot "$S/load_2.jpg" >/dev/null
  for m in $(seq 1 $moves); do B click DRIGHT >/dev/null; sleep 2; done
  B shot "$S/load_3.jpg" >/dev/null
  B click A >/dev/null; sleep 20
  B shot "$S/load_4.jpg" >/dev/null; B click A >/dev/null; sleep 20
  B shot "$S/load_5.jpg" >/dev/null
  # gow2-ram: LOAD_STAY=<s>: stay in the loaded level, a shot every 10 s, X / square presses (attack) in between
  for i in $(seq 1 $(( ${LOAD_STAY:-0} / 10 ))); do B click X >/dev/null; sleep 4; B click Y >/dev/null; sleep 5; B shot "$S/stay_$i.jpg" >/dev/null; done
  finish "$S"
  # gow2-comb4: LOADCHK = the Load reached gameplay (game state 9 -> 11); update_comb3 hung at 9 (docs/runtime-ram.md)
  if grep -aq "game state 9 -> 11" "$S/log.txt" 2>/dev/null; then echo "LOADCHK ok ($S)"; else echo "LOADCHK FAIL ($S): no game state 9 -> 11"; fi
}
rdir() { # <name>: $R/<name>, or $R/<name>_2, _3 ... when a phase repeats (gow2-iopn28: "Pb 1b 1b Pb" kept only the last two)
  local d="$R/$1" k=2; while [ -e "$d" ]; do d="$R/$1_$k"; k=$((k + 1)); done; echo "$d"; }
U_DIR="$G2/port/hw/user_saves_backup/$(date +%Y-%m-%d)"
TEST="$G2/port/switch/out/$UPD/$EX"
for ph in $PHASES; do
case $ph in
U) mkdir -p "$U_DIR"; F ls switch/gow2/users > "$U_DIR/users_ls.txt" 2>&1
   TREE gettree switch/gow2/users "$U_DIR/users" ; TREE tree switch/gow2/users > "$U_DIR/tree.txt" 2>&1
   cat "$U_DIR/tree.txt" ;;
P) S=$(rdir runP); mkdir -p "$S"
   F get $EX/main "$R/pre_main" >/dev/null; echo "installed before P: $(md5sum "$R/pre_main" | cut -d' ' -f1), default $(def_now) $(md5sum "$G2/port/switch/out/$(def_now)/$EX/main" | cut -d' ' -f1)"; rm -f "$R/pre_main"
   cp "${CARD_SRC:?CARD_SRC}" "$R/hw_test.mcd"; F put "$R/hw_test.mcd" switch/gow2 >/dev/null || exit 1
   F put "$G2/port/switch/logs/gpu4/gow2.pnach" switch/gow2 >/dev/null || exit 1
   envf "$S/env.txt" $CARD 60 1; run_save "$S"
   F get $CARD "$S/card.mcd" >/dev/null || echo "card not pulled"
   F rm $CARD >/dev/null 2>&1; F rm $CARD.bak >/dev/null 2>&1 ;;
M) [ $installed = test ] || install "$TEST" test
   S=$(rdir runM); mkdir -p "$S"; envf "$S/env.txt" $CARD 9999 0 GOW_MOVIE_NOW=1 GOW_MPEG_DIAG=1 GOW_MOVIE_DIAG=1 GOW_SPR_DIAG=1 ${EXTRA_ENV:-}
   start "$S" "$S/env.txt"
   for i in 1 2 3 4; do B shot "$S/title_$i.jpg" >/dev/null; sleep 4; done
   t0=$(date +%s)
   while [ $(( $(date +%s) - t0 )) -lt 40 ]; do B click A >/dev/null; sleep 5; done   # New Game, difficulty
   for i in $(seq 1 10); do sleep 12; B shot "$S/movie_$i.jpg" >/dev/null; done       # the movie, no input
   finish "$S" ;;
1) [ $installed = test ] || install "$TEST" test
   S=$(rdir run1); mkdir -p "$S"
   cp "${CARD_SRC:?CARD_SRC}" "$R/hw_test.mcd"; F put "$R/hw_test.mcd" switch/gow2 >/dev/null || exit 1
   F put "$G2/port/switch/logs/gpu4/gow2.pnach" switch/gow2 >/dev/null || exit 1
   envf "$S/env.txt" $CARD 60 1; run_save "$S"
   TREE gettree switch/gow2/hw_test.saves "$S/store" ; F get $CARD "$S/card_after.mcd" >/dev/null ;;
Pb|1b|1x|1y|1c) # (gow2-pgo: 1c = the same fight on a second test package UPD2, e.g. the non-PGO build of the same branch) (gow2-nat30: 1x = 1b with EXTRA_ENV2, dir run1x; gow2-ee1: 1y with EXTRA_ENV3) Pb (gow2-hw4): the same pad-script save + fight on the installed default (paired baseline)
   if [ $ph = Pb ]; then # (gow2-iopn24: after a test phase the default is put back first, so "1b Pb" alternates the order)
     if [ $installed != default ]; then DEFX="$G2/port/switch/out/$(def_now)/$EX"
       [ "$(md5sum "$DEFX/main" | cut -d' ' -f1)" = "$(def_md5)" ] || { echo "Pb: default main md5 != CURRENT_DEFAULT"; exit 1; }
       install "$DEFX" default; fi
     S=$(rdir runPb); cleanup_tests # (gow2-nat19: a store left by P / 1b made the save menu ask more)
   elif [ $ph = 1c ]; then [ $installed = test2 ] || install "$G2/port/switch/out/${UPD2:?UPD2}/$EX" test2; S=$(rdir run1c); cleanup_tests
   else [ $installed = test ] || install "$TEST" test; S=$(rdir run$ph); cleanup_tests; fi
   mkdir -p "$S"
   cp "${CARD_SRC:?CARD_SRC}" "$R/hw_test.mcd"; F put "$R/hw_test.mcd" switch/gow2 >/dev/null || exit 1
   F put "$G2/port/switch/logs/gpu4/gow2.pnach" switch/gow2 >/dev/null || exit 1
   # the guest pad script drives the menus relative to the save request (r1+<s>), then attacks for the fight
   g="15:x,20:x,25:x,30:x,35:x,40:x,45:x,50:x,r1+12:x,r1+20:lright*0.3,r1+23:x,r1+33:x,r1+37:x"
   # gpu-sh7: PAD_PAUSE_AT=<s> [PAD_PAUSE_SECS=20]: Start at r1+<s>, Start again <secs> later (no attacks in between):
   # the paused scene is the same in every run (repeatable GPU / GS-thread load, docs/profile.md "Pause window")
   P0=${PAD_PAUSE_AT:-}; PS=${PAD_PAUSE_SECS:-20}
   for k in $(seq 0 140); do case $((k % 6)) in 0) b=x;; 1|3) b=triangle;; *) b=square;; esac
     [ -n "$P0" ] && [ $((45 + k)) -ge $((P0 - 1)) ] && [ $((45 + k)) -le $((P0 + PS + 1)) ] && continue
     g="$g,r1+$((45 + k)):$b*0.2"; done
   [ -n "$P0" ] && g="$g,r1+$P0:start*0.3,r1+$((P0 + PS)):start*0.3"
   if [ $ph = 1x ]; then XE=${EXTRA_ENV2:-}; elif [ $ph = 1y ]; then XE=${EXTRA_ENV3:-}; else XE=${EXTRA_ENV:-}; fi
   envf "$S/env.txt" $CARD 60 1 GOW_PAD_TEST=1 "GOW_PAD_GUION=$g" $XE # (gow2-nat19: EXTRA_ENV, e.g. GOW_VU1PKT_TV=...)
   start "$S" "$S/env.txt"
   for i in $(seq 1 12); do sleep 10; B shot "$S/s_$i.jpg" >/dev/null
     # gpu-sh24: BURST_AT=<i> BURST_RUNS="run1b_3 runPb_3": right after s_<i>, BURST_N (10) shots back to back (b_1 ..) in
     # the named run dirs only (a shimmer look during camera moves; the other runs keep the plain timing)
     if [ "$i" = "${BURST_AT:-0}" ] && [[ " ${BURST_RUNS:-} " == *" ${S##*/} "* ]]; then
       for j in $(seq 1 ${BURST_N:-10}); do B shot "$S/b_$j.jpg" >/dev/null; done; fi
   done
   sleep 200; B shot "$S/fight_end.jpg" >/dev/null
   finish "$S"
   TREE gettree switch/gow2/hw_test.saves "$S/store" ; F get $CARD "$S/card_after.mcd" >/dev/null
   F ls switch/gow2/hw_test.saves.bak/files/BASCUS-97481GOWII > "$S/bak_ls.txt" 2>&1; F ls switch/gow2 > "$S/gow2_ls.txt" 2>&1 ;;
R) # (gow2-pgo) VU1 replay check on the test build: REC_SRC (a recording from D:\Claude Archive\GoW-Archive\gow2\port\vu1rec, was port/vu1rec, exact-engine hashes) uploaded,
   # GOW_VU1N_REPLAY runs every record through this build's native blocks at the first VU1 run ("[vu1n-replay] N records,
   # M differ"), then the title; the recording is deleted again
   [ $installed = test ] || install "$TEST" test
   S=$(rdir runR); mkdir -p "$S"; cleanup_tests
   F put "${REC_SRC:?REC_SRC}" switch/gow2 >/dev/null || exit 1
   envf "$S/env.txt" $CARD 9999 0 "GOW_VU1N_REPLAY=sdmc:/switch/gow2/${REC_SRC##*/}" ${EXTRA_ENV:-}
   start "$S" "$S/env.txt"
   for i in 1 2 3 4 5 6; do sleep 20; B shot "$S/r_$i.jpg" >/dev/null; done
   finish "$S"
   F rm "switch/gow2/${REC_SRC##*/}" >/dev/null 2>&1
   echo "replay: $(grep -a 'vu1n-replay\]' "$S/log.txt" 2>/dev/null | tail -1)" ;;
2) [ $installed = test ] || install "$TEST" test
   S=$(rdir run2); mkdir -p "$S"; envf "$S/env.txt" $CARD 9999 1 ${EXTRA_ENV:-}; run_load "$S" 1 ;; # (gow2-iopn32: EXTRA_ENV in 2 / 3 too)
3) [ $installed = test ] || install "$TEST" test
   S=$(rdir run3); mkdir -p "$S"
   cp "${MIG_SRC:?MIG_SRC}" "$R/hw_mig.mcd"; F put "$R/hw_mig.mcd" switch/gow2 >/dev/null || exit 1
   envf "$S/env.txt" $MIG 9999 1 ${EXTRA_ENV:-}; run_load "$S" 0
   TREE gettree switch/gow2/hw_mig.saves "$S/store" ; F get $MIG "$S/mig_after.mcd" >/dev/null ;;
esac
done
