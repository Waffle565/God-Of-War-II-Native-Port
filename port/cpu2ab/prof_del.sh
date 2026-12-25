#!/bin/bash
# sw-cpu2ab (coordinator 2026-12-25): move GoW 1's switch/gow/prof_fight.txt to the PC. The PC copy
# (GoW1 repo port/swvu1/prof_fight_sd.txt, md5 dd4849feb5614a28a63d43c198bdfc9d, 28629 bytes, read twice by
# prof_read.sh) is checked against one more fresh download (one file per connection, retries); only when size and md5
# match is the SD file deleted, then the folder is listed again. Lock held.
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L="$PWD/port/switch/console.lock"
lock_take "$L" "sw-cpu2ab $(date '+%Y-%m-%d %H:%M') (prof_fight.txt to the PC)" >/dev/null || { echo "lock not taken: $(cat "$L")"; exit 1; }
trap 'lock_release "$L"' EXIT
RED="$PWD/port/hw/redact_run.py"; SO="$PWD/port/cpu2ab/save_one.py"; D="$PWD/port/cpu2ab/prof_read2"; rm -rf "$D"
PC="/c/Users/lovas/Claude/God Of War/port/swvu1/prof_fight_sd.txt"; WANT=dd4849feb5614a28a63d43c198bdfc9d
cd "/c/Users/lovas/Claude/God Of War"
python -I -u "$SO" switch/gow "$D" 'prof_fight.txt' 2>&1 | python -I -u "$RED"
a=$(md5sum "$D/prof_fight.txt" 2>/dev/null | cut -d' ' -f1); b=$(md5sum "$PC" | cut -d' ' -f1)
sa=$(stat -c %s "$D/prof_fight.txt" 2>/dev/null); sb=$(stat -c %s "$PC")
echo "SD $a $sa | PC $b $sb"
[ "$a" = "$WANT" ] && [ "$b" = "$WANT" ] && [ "$sa" = "$sb" ] || { echo "MISMATCH: not deleted"; exit 1; }
for k in 1 2 3; do timeout 120 python -I "$RED" python -I tools/switch_ftp.py rm switch/gow/prof_fight.txt && break; sleep 20; done
sleep 20
for k in 1 2 3; do out=$(timeout 120 python -I "$RED" python -I tools/switch_ftp.py ls switch/gow 2>&1) && [ -n "$out" ] && break; sleep 20; done
echo "$out" | sed 's/^.* \([^ ]*\)$/\1/' | tr '\n' ' '; echo
echo "$out" | grep -q "prof_fight.txt" && echo "STILL THERE" || echo "prof_fight.txt deleted"
