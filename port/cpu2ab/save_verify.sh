#!/bin/bash
# sw-cpu2ab (coordinator 2026-12-25): after every session, read back the USER's own saves (GoW II switch/gow2/users,
# GoW 1 switch/gow/users + old play.mcd) against the protected backup manifests (D:\Claude Archive\GoW-Saves-Backup).
# Read-only (LIST / MDTM / RETR). Prints USER SAVES UNCHANGED / CHANGED per game; exit 3 when anything changed (the
# caller stops at once and leaves port/cpu2ab/stop.req). NOLOCK=1: the caller already holds the console lock.
cd "$(dirname "$0")/../.."
G2="$PWD"; O="$G2/port/cpu2ab"
if [ -z "${NOLOCK:-}" ]; then
  source port/hw/console_lock.sh; L="$G2/port/switch/console.lock"
  lock_take "$L" "sw-cpu2ab $(date '+%Y-%m-%d %H:%M') (user save read-back)" >/dev/null || { echo "lock not taken"; exit 1; }
  trap 'lock_release "$L"' EXIT
fi
D="D:/Claude Archive/GoW-Saves-Backup"; RED="$G2/port/hw/redact_run.py"; SO="$O/save_one.py"
# Reference manifests (fair-long2 2026-12-26: new backup 2026-12-26_1149; the GoW 1 one = that backup's manifest without
# env.txt, GoW1 port/g1long/manifests.local/: real account ids, local and gitignored, GoW1 docs/publishing.md). A missing manifest is a BLOCKING failure (stop.req, exit 4), never a manual re-check.
M2="${GOW2_MANIFEST:-$D/GoW2/2026-12-26_1149/manifest.txt}"; M1="${GOW1_MANIFEST:-C:/Users/lovas/Claude/God Of War/port/g1long/manifests.local/gow1_users_play_2026-12-26_1149.txt}"
for m in "$M2" "$M1"; do [ -f "$m" ] || { touch "$O/stop.req"; echo "USER SAVE READ-BACK NOT OK: manifest missing ($m): STOP, stop.req set"; exit 4; }; done
cd "/c/Users/lovas/Claude/God Of War"
rc=0
VERIFY="$M2" python -I -u "$SO" switch/gow2/users "$O/.verify_tmp2" 2>&1 | python -I -u "$RED"; r=${PIPESTATUS[0]}; [ $r = 0 ] || rc=$r
sleep 10
VERIFY="$M1" python -I -u "$SO" switch/gow "$O/.verify_tmp1" 'users,play.mcd' 2>&1 | python -I -u "$RED"; r=${PIPESTATUS[0]}; [ $r = 0 ] || rc=$r
if [ $rc != 0 ]; then touch "$O/stop.req"; echo "USER SAVE READ-BACK NOT OK (exit $rc): STOP, stop.req set"; else echo "USER SAVE READ-BACK OK"; fi
exit $rc
