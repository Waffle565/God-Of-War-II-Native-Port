#!/bin/bash
# c11d (2026-12-28): copy of port/cpu2ab/console_hw_walk.sh + phase N (NO env.txt on the SD, as an installed default runs):
# N_INSTALL=1 (default) installs the test package UPD first, N_INSTALL=0 launches the installed default as it is. The
# card is claude's own per-account card: CARD_PATH must be switch/gow2/users/<claude uid>/play.mcd (a copy of CARD_SRC put
# there; removed again with its play.saves by cleanup_tests). Title menu PROBE_S s (default 90), close. Checks on the
# pulled log: no "[switch] env" line (no env.txt was read), "[switch] saves: sdmc:/<CARD> (existing card)" (the per-account
# lookup found claude's folder), the build check (EXPECT_SHADERS) and the default-flag markers (printed, judged by the caller).
# sw-cpu2ab level walk / thermal stop (2026-12-25): copy of console_hw_heat.sh; finish() closes the game only while it
# still runs (the thermal stop of update_irxpwr2 ends it by itself: a HOME / X / A sequence on the bare HOME menu
# would launch the first tile).
# After r22_t_T (hbmenu took over GoW II's title id at launch, so tile / picker / title checks passed and the stale
# log.txt of r21 passed the save-path check): (5) switch/gow2/log.txt is deleted before every launch; (6) a POSITIVE
# check before any game key: the GoW II title-menu logo must be on screen (gamecheck.py; polled up to 30 s, hbmenu
# named when shotcheck hbmenu matches), else HOME-close + LAUNCH CHECK FAIL (the session stops); (7) every env.txt
# carries GOW_RUN_NONCE=<run>-<epoch>-<random>, and the pulled log must echo "[switch] env GOW_RUN_NONCE=<it>".
# sw-cpu2ab heat hour (2026-12-25): copy of console_hw_ab.sh; phase 1 (New Game, debug save into the hw_test card copy,
# fight) takes STAY_CMD in place of the FSECS attack loop (reload_cycle.sh: checkpoint restarts keep the fight going).
# sw-cpu2ab (2026-12-25): copy of port/comb8/console_hw_c8.sh; NOSTORE=1 (default here) skips the save-store pulls
# (ftp_tree gettree of hw_test / hw_mig .saves and the card_after / mig_after gets: inspection only, they timed out
# and cost most of the per-run overhead). Cleanup / restore / readback unchanged.
# gow2-comb8: copy of port/iopnat/console_hw_sess.sh + phase 1c (port/pgo/console_hw_pgo.sh's: the same fight on a
# second test package UPD2, here the previous candidate update_comb7, installed as "test2"; ACCEPT judged on it too).
# gow2-iopnat: copy of port/comb4/console_hw_clk.sh with a session-wide lock (SESS_TOKEN). gow2-comb4: copy of port/ram/console_hw_ram.sh; CLOCK_ENV (default "GOW_EMC_MHZ=max GOW_GPU_MHZ=max") = the clock lines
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
CARD=${CARD_PATH:-switch/gow2/hw_test.mcd}
MIG=${MIG_PATH:-switch/gow2/hw_mig.mcd} # (fair-series 2026-12-26: MIG_PATH / CARD_PATH put the test cards in claude's own folder, e.g. switch/gow2/users/<claude uid>/hw_mig.mcd; the stores sit next to them)
source tools/switch_lib.sh
# privacy (gow2-iopn33): the console address / FTP login never reach the terminal or a run file. Every console tool
# runs through port/hw/redact_run.py (its stdout / stderr redacted, exit code kept), and all of this script's own
# output is filtered too (sw_* helpers of tools/switch_lib.sh call python directly).
RED="$G2/port/hw/redact_run.py"
exec > >(python -I "$RED") 2>&1
B() { local k; for k in 1 2 3; do timeout 60 python -I "$RED" python -I tools/switch_bot.py "$@" 2>/dev/null && return 0; sleep 3; done; return 1; }
F() {
  local tool=tools/switch_mtp.py to=300 wait=10
  [ "$SW_T" = ftp ] && { tool=tools/switch_ftp.py; to=600; wait=3; }
  local k; for k in 1 2 3; do timeout $to python -I "$RED" python -I $tool "$@" && return 0; [ "$1" = rm ] && return 1; sleep $wait; done; return 1
}
TREE() { python -I "$RED" python -I "$G2/port/hw/ftp_tree.py" "$@"; }
GAME_TID=0100D0D0600C0000
# Launch check (coordinator 2026-12-25, fair review docs/fair-readiness.md of the GoW1 repo: switch_lib's sw_launch starts the
# FIRST home tile and picks the profile by position). Replaces sw_launch (FTP only); no key is sent past a failed check:
#  1. the app closed by sw_ready must be none / GoW II (else the tile order is unknown: stop, no key);
#  2. the highlighted first tile must be GoW II's icon (port/cpu2ab/shotcheck.py tile vs ref/tile_gow2.jpg) before A;
#  3. after A the picker must show with the 5th card = the test user "Claude" highlighted (shotcheck user) before its A;
#     a mismatch backs out of the picker (B) and stops;
#  4. the running title must be GoW II (0100D0D0600C0000) and the fresh log.txt must be GoW II's of this boot with the
#     save path of the env.txt test card ("[switch] saves: GOW_MC0=sdmc:/switch/gow2/..."; with GOW_MC0 set no account is
#     looked up, so the user folders under switch/gow2/users are never opened). Any failure: HOME-close whatever runs, exit.
#     (sw-cpu2ab, coordinator option (a) 2026-12-25: the running game holds log.txt open for writing, sys-ftpd answers 450,
#     so the save-path half of check 4 runs in finish() on the log pulled after close; a wrong / missing path prints
#     "LAUNCH CHECK FAIL" there, which marks the run invalid and makes sess.sh stop the session.)
SC="$G2/port/cpu2ab/shotcheck.py"
launch_fail() { echo "LAUNCH CHECK FAIL: $1"; local t; t=$(B title); case "$t" in ""|0|0000000000000000) ;; *) sw_home_close "$2" ;; esac; return 1; }
sw_launch() {
  local S=$1 t k
  [ "$SW_T" = ftp ] || { echo "LAUNCH CHECK FAIL: transfer $SW_T (FTP only)"; return 1; }
  case "$SW_CLOSED" in none|$GAME_TID) ;; *) echo "LAUNCH CHECK FAIL: app $SW_CLOSED was closed, tile order unknown (no key sent)"; return 1 ;; esac
  B shot "$S/0_tile.jpg" >/dev/null
  if ! python "$SC" tile "$S/0_tile.jpg"; then # (fair-long2 2026-12-26: GoW 1 was the first tile after the user's play; find GoW II's
    # tile among the 4 visible slots with GoW1 port/g1long/tile_g1.py ICON=icon_gow2.png, move the selection there, check again)
    local TG="/c/Users/lovas/Claude/God Of War/port/g1long/tile_g1.py" o g s ok=0
    for k in 1 2 3 4 5 6; do B shot "$S/0_home.jpg" >/dev/null; o=$(ICON=icon_gow2.png python "$TG" "$S/0_home.jpg"); echo "$o"
      g=$(printf '%s' "$o" | sed -n 's/.*g1=\(-\?[0-9]\+\).*/\1/p'); s=$(printf '%s' "$o" | sed -n 's/.*sel=\(-\?[0-9]\+\).*/\1/p')
      [ "${g:--1}" -ge 0 ] && [ "${s:--1}" -ge 0 ] && break; sleep 0.7; done
    [ "${g:--1}" -ge 0 ] && [ "${s:--1}" -ge 0 ] && [ "$g" -ge "$s" ] || { echo "LAUNCH CHECK FAIL: GoW II tile or the selection not found (no key sent)"; return 1; }
    for k in $(seq $((g - s))); do B click DRIGHT; sleep 0.8; done
    for k in 1 2 3 4 5 6; do B shot "$S/0_tile.jpg" >/dev/null; ICON=icon_gow2.png python "$TG" "$S/0_tile.jpg" && { ok=1; break; }; sleep 0.7; done
    [ $ok = 1 ] || { echo "LAUNCH CHECK FAIL: GoW II tile not selected (no A sent)"; return 1; }
  fi
  B click A; sleep 6
  t=$(B title)
  case "$t" in ""|0|0000000000000000) ;; *) launch_fail "title $t running before the picker (no picker shown)" "$S"; return 1 ;; esac
  for k in $(seq ${SW_USER_RIGHTS:-4}); do B click DRIGHT; done
  sleep 1; B shot "$S/0_user.jpg" >/dev/null
  if ! python "$SC" user "$S/0_user.jpg"; then
    B click B; sleep 3; echo "LAUNCH CHECK FAIL: picker card is not the test user Claude (backed out with B)"
    launch_fail "profile" "$S"; return 1
  fi
  B click A; sleep 6
  t=$(B title)
  [ "$t" = "$GAME_TID" ] || { B shot "$S/fail.jpg" >/dev/null; launch_fail "running title $t is not GoW II" "$S"; return 1; }
  echo "launch check ok: GoW II (tile + title), user Claude (picker); save path checked after close"
}
mkdir -p "$R"
source "$G2/port/hw/console_lock.sh" # gow2-gpu12: atomic take, owner-only release
# gow2-iopnat: one lock for a whole session (port/iopnat/sess.sh takes it, SESS_TOKEN = its content): no take / release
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
cleanup_tests() {
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1
  for t in GameThread GSWorker GSStage GSThread; do F rm switch/gow2/pcs_$t.txt >/dev/null 2>&1; done # (gow2-ee2: a sample file left when the FTP dropped)
  for c in $CARD $MIG; do
    F rm $c >/dev/null 2>&1; F rm $c.bak >/dev/null 2>&1
    s=${c%.mcd}.saves
    for d in $s $s.bak $s.tmp; do # (gow2-nat19: retried until gone: an FTP 451 left a store that changed the next save menu)
      gone=0 # (gow2-nat23: gone only on a listing that worked: a timed-out LIST had left con1's store, the next save hit "Overwrite?")
      for t in 1 2 3 4 5; do TREE rmtree $d >/dev/null 2>&1; out=$(F ls ${d%/*} 2>/dev/null) && [ -n "$out" ] || { sleep 3; continue; }
        echo "$out" | grep -qE " ${d##*/}[[:space:]]*$" || { gone=1; break; }; sleep 2; done
      [ $gone = 1 ] || echo "STORE NOT VERIFIED GONE: $d"
    done
  done
}
restore() {
  trap - EXIT INT TERM
  sw_transfer >/dev/null
  t=$(B title); case "$t" in ""|0|0000000000000000) ;; *) sw_home_close "$R" ;; esac # launch check: close any app (GoW 1 too), not only GoW II
  [ "${NOSTORE:-1}" = 1 ] || TREE gettree switch/gow2/hw_test.saves "$R/store_after" >/dev/null 2>&1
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
    for x in "$@"; do echo "$x"; done
    echo "GOW_RUN_NONCE=$(basename "$(dirname "$f")")-$(date +%s)-$RANDOM"; } > "$f"
}
GC="$G2/port/cpu2ab/gamecheck.py"
game_check() { # <run dir>: the GoW II title menu must be on screen before any game key (r22_t_T: hbmenu under GoW II's id)
  local S=$1 k
  for k in 1 2 3 4 5 6 7 8 9 10; do
    B shot "$S/0_game_$k.jpg" >/dev/null
    if python "$GC" "$S/0_game_$k.jpg"; then echo "launch check ok: GoW II title menu on screen (shot $k)"; return 0; fi
    if python "$SC" hbmenu "$S/0_game_$k.jpg" >/dev/null; then launch_fail "the Homebrew menu is on screen under GoW II's title id (hbmenu override; no key sent)" "$S"; return 1; fi
    sleep 3
  done
  launch_fail "GoW II title menu not recognised within 30 s (no game key sent)" "$S"; return 1
}
start() { # <run dir> <env file>
  sw_ready "$1"; F put "$2" switch/gow2 >/dev/null || exit 1
  F rm switch/gow2/log.txt >/dev/null 2>&1 # (5) no stale log can pass the checks after close
  B pad pro >/dev/null
  sw_launch "$1" || exit 1
  B pad pro >/dev/null
  game_check "$1" || exit 1
}
savepath_check() { # <run dir>: check 4's save path, on the log of this run pulled after close (option (a))
  if [ -n "${NOENV_RUN:-}" ]; then # (c11d phase N: no env.txt, the per-account path)
    if grep -aq "^\[switch\] env " "$1/log.txt" 2>/dev/null; then echo "LAUNCH CHECK FAIL: phase N: the log shows env.txt lines (run invalid)"
    elif grep -aq "^\[switch\] saves: sdmc:/$CARD (existing card)" "$1/log.txt" 2>/dev/null; then echo "save path check ok (no env.txt): sdmc:/$CARD"
    else echo "LAUNCH CHECK FAIL: phase N: no '[switch] saves: sdmc:/$CARD (existing card)' line (run invalid)"; fi
    return 0
  fi
  local want; want=$(grep -a '^GOW_MC0=' "$1/env.txt" | head -1 | sed 's/^GOW_MC0=//')
  local nonce; nonce=$(grep -a '^GOW_RUN_NONCE=' "$1/env.txt" | head -1 | sed 's/^GOW_RUN_NONCE=//')
  if [ -z "$nonce" ] || ! grep -aq "^\[switch\] env GOW_RUN_NONCE=$nonce" "$1/log.txt" 2>/dev/null; then
    echo "LAUNCH CHECK FAIL: run nonce: log.txt has no '[switch] env GOW_RUN_NONCE=${nonce:-<none>}' (not this run's log; run invalid)"
  elif [ -n "$want" ] && [ -s "$1/log.txt" ] && grep -aq "^\[switch\] saves: GOW_MC0=$want (env.txt)" "$1/log.txt"; then
    echo "save path check ok: $want (run nonce ok)"
  else
    echo "LAUNCH CHECK FAIL: save path: log.txt of this run has no '[switch] saves: GOW_MC0=${want:-<none in env.txt>} (env.txt)' (run invalid)"
  fi
}
finish() { # <run dir>
  local ft; ft=$(B title)
  if [ "$ft" = "$GAME_TID" ]; then sw_close "$1"; sleep 2
  else echo "game already ended before finish (title ${ft:-none}): not closed"; SW_CLOSED=$GAME_TID; B shot "$1/ended.jpg" >/dev/null; fi
  F get switch/gow2/log.txt "$1/log.txt" >/dev/null || echo "log not pulled"
  savepath_check "$1"
  source "$G2/port/hw/build_check.sh"; build_check "$1" # (perf-comb11: the override really ran)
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
  if [ -n "${STAY_CMD:-}" ]; then bash "$STAY_CMD" "$S"; else
  t0=$(date +%s); k=0
  while [ $(( $(date +%s) - t0 )) -lt ${FSECS:-150} ]; do
    k=$((k+1)); case $((k % 6)) in 0) B click A >/dev/null ;; 1|3) B click Y >/dev/null ;; *) B click X >/dev/null ;; esac; sleep 1
  done; fi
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
  # sw-cpu2ab (long run part 2): STAY_CMD=<script> replaces the X / Y stay loop: bash <script> <run dir> (reload cycles)
  if [ -n "${STAY_CMD:-}" ]; then bash "$STAY_CMD" "$S"; else
  for i in $(seq 1 $(( ${LOAD_STAY:-0} / 10 ))); do B click X >/dev/null; sleep 4; B click Y >/dev/null; sleep 5; B shot "$S/stay_$i.jpg" >/dev/null; done; fi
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
   cp "${CARD_SRC:?CARD_SRC}" "$R/${CARD##*/}"; F put "$R/${CARD##*/}" ${CARD%/*} >/dev/null || exit 1
   F put "$G2/port/switch/logs/gpu4/gow2.pnach" switch/gow2 >/dev/null || exit 1
   envf "$S/env.txt" $CARD 60 1; run_save "$S"
   F get $CARD "$S/card.mcd" >/dev/null || echo "card not pulled"
   F rm $CARD >/dev/null 2>&1; F rm $CARD.bak >/dev/null 2>&1 ;;
Tp) # fair-heat4 (2026-12-25): temperature probe for the cold hour: boot to the title menu (no game key), PROBE_S s
   # (default 65) there, close; the meter lines of the pulled log give SoC / PCB / battery near idle
   [ $installed = test ] || install "$TEST" test
   S=$(rdir runTp); mkdir -p "$S"; envf "$S/env.txt" $CARD 9999 0 ${EXTRA_ENV:-}
   start "$S" "$S/env.txt"; sleep ${PROBE_S:-65}; B shot "$S/title_end.jpg" >/dev/null
   finish "$S"; grep -a "^\[switch-power\] t=" "$S/log.txt" | sed -n '1p;$p' ;;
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
   cp "${CARD_SRC:?CARD_SRC}" "$R/${CARD##*/}"; F put "$R/${CARD##*/}" ${CARD%/*} >/dev/null || exit 1
   F put "$G2/port/switch/logs/gpu4/gow2.pnach" switch/gow2 >/dev/null || exit 1
   envf "$S/env.txt" $CARD 60 1 ${EXTRA_ENV:-}; run_save "$S"
   [ "${NOSTORE:-1}" = 1 ] || { TREE gettree switch/gow2/hw_test.saves "$S/store" ; F get $CARD "$S/card_after.mcd" >/dev/null; }
   # heat hour: the limits over every segment so far (heat_check.py); a FAIL stops here (the EXIT trap restores the default)
   if [ -n "${HEATCHK:-}" ]; then python -I "$G2/port/cpu2ab/heat_check.py" "$R" | tee "$S/heat_check.txt"
     grep -q "^LIMITS: ok" "$S/heat_check.txt" || { echo "HEAT LIMIT FAIL: session stopped"; touch "$G2/port/cpu2ab/stop.req"; exit 1; }
     [ -f "$G2/port/cpu2ab/stop.req" ] && { echo "stop.req: heat session stopped"; exit 1; }
   fi ;;
Pb|1b|1x|1y|1c) # (gow2-comb8 / gow2-pgo: 1c = UPD2 as test2) (gow2-nat30: 1x = 1b with EXTRA_ENV2, dir run1x; gow2-ee1: 1y with EXTRA_ENV3) Pb (gow2-hw4): the same pad-script save + fight on the installed default (paired baseline)
   if [ $ph = Pb ]; then # (gow2-iopn24: after a test phase the default is put back first, so "1b Pb" alternates the order)
     if [ $installed != default ]; then DEFX="$G2/port/switch/out/$(def_now)/$EX"
       [ "$(md5sum "$DEFX/main" | cut -d' ' -f1)" = "$(def_md5)" ] || { echo "Pb: default main md5 != CURRENT_DEFAULT"; exit 1; }
       install "$DEFX" default; fi
     S=$(rdir runPb); cleanup_tests # (gow2-nat19: a store left by P / 1b made the save menu ask more)
   elif [ $ph = 1c ]; then [ $installed = test2 ] || install "$G2/port/switch/out/${UPD2:?UPD2}/$EX" test2; S=$(rdir run1c); cleanup_tests
   else [ $installed = test ] || install "$TEST" test; S=$(rdir run$ph); cleanup_tests; fi
   mkdir -p "$S"
   cp "${CARD_SRC:?CARD_SRC}" "$R/${CARD##*/}"; F put "$R/${CARD##*/}" ${CARD%/*} >/dev/null || exit 1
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
   sleep ${PB_TAIL:-200}; # (fair-series: PB_TAIL shortens the fight after the save)
   B shot "$S/fight_end.jpg" >/dev/null
   finish "$S"
   [ "${NOSTORE:-1}" = 1 ] || { TREE gettree switch/gow2/hw_test.saves "$S/store" ; F get $CARD "$S/card_after.mcd" >/dev/null; }
   F ls switch/gow2/hw_test.saves.bak/files/BASCUS-97481GOWII > "$S/bak_ls.txt" 2>&1; F ls switch/gow2 > "$S/gow2_ls.txt" 2>&1 ;;
N) case "$CARD" in switch/gow2/users/????????????????????????????????/play.mcd) ;; *) echo "phase N: CARD_PATH is not a per-account play.mcd: $CARD"; exit 1 ;; esac
   [ "${N_INSTALL:-1}" = 1 ] && { [ $installed = test ] || install "$TEST" test; }
   S=$(rdir runN); mkdir -p "$S"; cleanup_tests
   cp "${CARD_SRC:?CARD_SRC}" "$R/${CARD##*/}"; F put "$R/${CARD##*/}" ${CARD%/*} >/dev/null || exit 1
   sw_ready "$S"; F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/log.txt >/dev/null 2>&1
   F ls switch/gow2 > "$S/pre_ls.txt" 2>&1; grep -qE " env.txt[[:space:]]*$" "$S/pre_ls.txt" && { echo "phase N: env.txt still on the SD: stop"; exit 1; }
   echo "phase N: no env.txt on the SD (switch/gow2: $(awk '{print $NF}' "$S/pre_ls.txt" | tr '\n' ' '))"
   B pad pro >/dev/null; sw_launch "$S" || exit 1; B pad pro >/dev/null; game_check "$S" || exit 1
   sleep ${PROBE_S:-90}; B shot "$S/title_end.jpg" >/dev/null
   NOENV_RUN=1 ACCEPT_MIN_T=0 finish "$S"
   grep -a -m1 "^\[comb11d\] effective" "$S/log.txt" || echo "marker: no [comb11d] effective line"
   grep -a -m1 "^\[gpu-cut\] presents" "$S/log.txt" || echo "marker: no [gpu-cut] presents line"
   grep -a "^\[gpu-cut\] key" "$S/log.txt" | sort -u | head -3; grep -aq "^\[gpu-cut\] key" "$S/log.txt" || echo "marker: no [gpu-cut] key line"
   grep -a -m3 -E "\[mc2\] native save store|\[gow2-hw\] direct" "$S/log.txt" | cut -c1-100 ;;
K) # fair-series (2026-12-26): visitor-style random keys on the INSTALLED default (no install; test card path $CARD, which
   # CARD_PATH puts in claude's folder; no pnach, no debug save), STAY_CMD (rand_stay.sh) does the keys
   S=$(rdir runK); mkdir -p "$S"; cleanup_tests; envf "$S/env.txt" $CARD 9999 0 ${EXTRA_ENV:-}
   start "$S" "$S/env.txt"; bash "${STAY_CMD:?STAY_CMD}" "$S"; finish "$S" ;;
2) [ "${ON_DEFAULT:-0}" = 1 ] && [ $installed = default ] || { [ $installed = test ] || install "$TEST" test; } # (fair-series: ON_DEFAULT=1 loads on the installed default after Pb)
   # fair-heat4 (2026-12-25): LOAD2_ENV replaces EXTRA_ENV in phase 2 and LOAD2_PLAIN=1 drops STAY_CMD there (plain LOAD_STAY
   # X / Y stay; LOAD2_MOVES = DRIGHT presses in the Load menu, default 1: it opens on the newest save, r25): "1 2" in group h = auto-stop in phase 1, then the Load of phase 1's save proves the store survived the stop
   S=$(rdir run2); mkdir -p "$S"; envf "$S/env.txt" $CARD 9999 1 ${LOAD2_ENV:-${EXTRA_ENV:-}}
   if [ "${LOAD2_PLAIN:-0}" = 1 ]; then STAY_CMD= run_load "$S" ${LOAD2_MOVES:-1}; else run_load "$S" ${LOAD2_MOVES:-1}; fi ;; # (gow2-iopn32: EXTRA_ENV in 2 / 3 too)
3) [ $installed = test ] || install "$TEST" test
   S=$(rdir run3); mkdir -p "$S"
   cp "${MIG_SRC:?MIG_SRC}" "$R/${MIG##*/}"; F put "$R/${MIG##*/}" ${MIG%/*} >/dev/null || exit 1
   envf "$S/env.txt" $MIG 9999 1 ${EXTRA_ENV:-}; run_load "$S" 0
   [ "${NOSTORE:-1}" = 1 ] || { TREE gettree switch/gow2/hw_mig.saves "$S/store" ; F get $MIG "$S/mig_after.mcd" >/dev/null; } ;;
esac
done
