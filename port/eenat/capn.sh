#!/usr/bin/env bash
# eenat-CAP (2026-12-24): the capture runs C1..Cn (port/eenat/cap.md), c0.sh generalised to any fullcheck item.
# usage: bash port/eenat/capn.sh <name> <route> [secs, default 240]
#   route = a fullcheck item id (port/fullcheck/fullcheck.py items(): level:<L>, boss:<slug>, movie:<M>), menu (title
#           menus only: a down / X / circle walk from 48 s, BASECARD) or
#           save:<L> (that level's start card, native save store GOW_NATIVE_MC2=1, the debug save menu at 80 s ->
#           Yes -> slot -> overwrite -> Save Complete, then the pause menu, then the fight pattern)
# Exe port/eenat/<CAPBIN, default bin_cap2> (pcbuild.sh CAPTURE_TAIL=1: hot + tail functions wrapped) copied to
# port/fullcheck/bin_eenat. Pad: fullcheck's LOAD (+ X at 58 / 62 / 66 s), PLAY from 78 s, then the FIGHT pattern to the
# end; a warp level as fullcheck (GOW_WARP, PLAY 22 s later); a movie: GOW_MOVIE + LOAD only.
# Capture: GOW_EENAT_CAPTURE_N (default here 100) per function, GOW_EENAT_CAPTURE_MS (default here 1000).
# Rules: pc_lock (1 slot, RAM >= 10 GB), the comb10 suite held by the caller capbatch.sh, no fc10 runner alive; larp.exe = no start / kill the run; RAM >= 6 GB; nice 19; audio off; DISPLAY2 window.
# Output port/eenat/cap/<name>.bin (git-ignored), run dir port/eenat/<name>run.
set -u
cd "$(dirname "$0")/../.."
# never pause.ps1 (it cuts the running fc10 item): run through port/eenat/capbatch.sh, which holds the suite at an item
# boundary (hold.req) and sets CAP_NOPAUSE=1
[ "${CAP_NOPAUSE:-0}" = 1 ] || { echo "capn.sh: run it through port/eenat/capbatch.sh (suite hold at an item boundary)"; exit 1; }
NAME=$1; ROUTE=$2; SECS=${3:-240}
O=port/eenat; R=$PWD/$O/${NAME}run; CAP=$PWD/$O/cap/$NAME.bin; BIN=${CAPBIN:-bin_cap2}
mkdir -p $O/cap port/fullcheck/bin_eenat
cp $O/$BIN/ps2EntryRunner.exe port/fullcheck/bin_eenat/ || exit 1
larp() { powershell -NoProfile -c "@(Get-Process -Name larp -ErrorAction SilentlyContinue).Count" 2>/dev/null | tr -dc '0-9'; }
while [ "$(larp)" != 0 ]; do echo "$(date +%T) larp.exe running, waiting"; sleep 60; done
# card / env / pad script from fullcheck's own item logic: lines "CARD <path>", "ENV <k=v>", "PAD <script>"
SPEC=$(python -I - "$ROUTE" "$SECS" <<'EOF'
import sys; sys.path.insert(0, 'port/fullcheck'); import fullcheck as fc
route, secs = sys.argv[1], int(sys.argv[2])
def fight(t0):
    return ','.join('%d:%s' % (t, ('square*0.2' if (t // 2) % 4 else 'triangle*0.4') if t % 2 == 0 else ('lup*0.8' if t % 6 == 1 else 'square*0.2'))
                    for t in range(t0, secs - 10))
lv = {i['level']: i for i in fc.items() if i['kind'] == 'level'}
env = []
if route.startswith('save:'):
    L = route[5:]
    card = fc.card_for(L) if lv[L]['start'] else fc.BASECARD
    env += ['GOW_NATIVE_MC2=1', 'GOW_DEBUG_SAVE=80']
    pad = (fc.LOAD + ',58:x,62:x,66:x,r1+12:x,r1+20:lright*0.3,r1+23:x,r1+33:x,r1+37:x,'
           '160:select*0.3,163:ldown*0.3,165:ldown*0.3,167:x,171:circle*0.3,174:lup*0.3,176:lup*0.3,178:x,' + fight(184))
elif route == 'menu':
    # title menus only: from 48 s a walk of down / X / circle presses (options, load list, back), no gameplay
    card = fc.BASECARD
    cyc = ['ldown*0.3', 'x', 'ldown*0.3', 'x', 'lright*0.3', 'circle*0.3', 'ldown*0.3', 'x', 'lup*0.3', 'x', 'circle*0.3', 'circle*0.3']
    pad = ','.join('%d:%s' % (t, cyc[(t - 48) // 3 % len(cyc)]) for t in range(48, secs - 10, 3))
elif route == 'menu2':
    # eenat-CAP2: menus only, never an X inside the load list. Main menu (cursor on New Game at 48 s): New Game / Load /
    # Options / Treasures. Per cycle: Load list (look, back), Options with X on 4 sub items (each backed out),
    # Treasures (one X, back), New Game difficulty screen (back). '-' = 1 s pause.
    card = fc.BASECARD
    cyc = (['ldown*0.3', 'x', '-', 'lright*0.3', 'lright*0.3', 'lleft*0.3', 'circle*0.3', '-',
            'ldown*0.3', 'x', '-'] + ['x', '-', 'ldown*0.3', 'lright*0.3', 'circle*0.3', '-', 'ldown*0.3'] * 4 +
           ['circle*0.3', '-', 'ldown*0.3', 'x', '-', 'ldown*0.3', 'x', '-', 'circle*0.3', '-', 'circle*0.3', '-',
            'lup*0.3', 'lup*0.3', 'lup*0.3', 'x', '-', 'ldown*0.3', 'lup*0.3', 'circle*0.3', '-', '-'])
    pad = ','.join('%d:%s' % (t, cyc[(t - 48) % len(cyc)]) for t in range(48, secs - 10) if cyc[(t - 48) % len(cyc)] != '-')
else:
    it = [i for i in fc.items() if i['id'] == route]
    if not it: sys.exit('no fullcheck item ' + route)
    it = it[0]
    if it['kind'] == 'movie':
        card = fc.BASECARD; env += ['GOW_MOVIE=' + it['movie'], 'GOW_MOVIE_NOW=1']
        pad = fc.LOAD
    else:
        L = it['level']
        if it['start']:
            card = fc.card_for(L, entity=fc.BOSS_SPOT.get(it.get('res'))); t = 78
        else:
            card = fc.BASECARD; env.append('GOW_WARP=' + L); t = 100
        play = fc.PLAY if t == 78 else fc.PLAY.replace('78:', '100:').replace('82:', '104:')
        pad = fc.LOAD + ',58:x,62:x,66:x,' + play
        pad += ',' + fight(t + 24)
print('CARD ' + card.replace('\\', '/'))
for e in env: print('ENV ' + e)
print('PAD ' + pad)
EOF
) || { echo "CAP_SPEC_FAILED: $SPEC"; exit 1; }
CARD=$(echo "$SPEC" | sed -n 's/^CARD //p'); G=$(echo "$SPEC" | sed -n 's/^PAD //p')
mapfile -t XENV < <(echo "$SPEC" | sed -n 's/^ENV //p')
echo "capn $NAME: route $ROUTE, $SECS s, card $CARD, env ${XENV[*]:-none}"
export PC_LOCK_SLOTS=1 PC_LOCK_MINRAM_GB=10
export GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_DISPLAY2=1
source port/hw/pc_lock.sh
pc_lock_wait "eenat-CAP ($NAME capture)" 14400 || { echo CAP_LOCK_TIMEOUT; exit 1; }
trap 'pc_lock_release' EXIT
n=$(powershell -NoProfile -c "@(Get-CimInstance Win32_Process | Where-Object { \$_.ExecutablePath -like '*\port\fullcheck\bin_fc10\ps2EntryRunner.exe' }).Count" | tr -dc '0-9')
[ "$n" != 0 ] && { echo "CAP_ABORT: $n fc10 runner(s) alive"; exit 1; }
rm -f "$CAP"
# watcher: larp.exe -> kill (CAPTURE_ABORTED_LARP); a dry run stuck >= 12 s (glue watchdog line) -> its entry into
# $R.hang, kill (CAPTURE_HANG: the caller reruns with GOW_EENAT_CAPTURE_SKIP += that entry)
killcap() { powershell -NoProfile -c "Get-CimInstance Win32_Process | Where-Object { \$_.ExecutablePath -like '*\port\fullcheck\bin_eenat\ps2EntryRunner.exe' } | ForEach-Object { taskkill /PID \$_.ProcessId /T /F }" >/dev/null 2>&1; }
( while sleep 5; do [ -f "$R.done" ] && exit 0; if [ "$(larp)" != 0 ]; then echo "$(date +%T) larp.exe: killing the capture run"; touch "$R.larp"; killcap; exit 0; fi
    h=$(grep -ao 'dry run of 0x[0-9A-F]* running [0-9]* s' "$R/run.log" 2>/dev/null | awk '$6 >= 12 {print substr($4, 3)}' | tail -1)
    if [ -n "$h" ]; then echo "$(date +%T) dry run of 0x$h stuck: killing the capture run"; echo "$h" > "$R.hang"; killcap; exit 0; fi; done ) &
rm -f "$R.done" "$R.larp" "$R.hang"
t0=$(date +%s)
CARD_FROM="$CARD" FCBIN="$PWD/port/fullcheck/bin_eenat" nice -n 19 bash port/fullcheck/run_port.sh "$R" "$SECS" "$G" "90,150,$((SECS - 20))" \
  GOW_EENAT_CAPTURE="$(cygpath -w "$CAP")" GOW_EENAT_CAPTURE_N=${GOW_EENAT_CAPTURE_N:-100} GOW_EENAT_CAPTURE_MS=${GOW_EENAT_CAPTURE_MS:-1000} \
  GOW_EENAT_CAPTURE_TAIL_N=${GOW_EENAT_CAPTURE_TAIL_N:--1} \
  GOW_EENAT_CAPTURE_SKIP=${CAP_SKIP:-} PS2X_IOP_NATIVE_STATS=1 "${XENV[@]}"
touch "$R.done"
echo "run $(( $(date +%s) - t0 )) s; $(cat "$R/exit.txt" 2>/dev/null)"
[ -f "$R.larp" ] && { echo CAPTURE_ABORTED_LARP; exit 1; }
[ -f "$R.hang" ] && { echo "CAPTURE_HANG $(cat "$R.hang")"; exit 2; }
grep -E "^\[eenat\]|^\[mc2\]|game state" "$R/run.log" | tail -8
ls -l "$CAP"
echo CAP_DONE $NAME
