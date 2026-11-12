#!/bin/bash
# gow2-nat8: paired fights update_nat8g vs the default, then the full check of update_nat8g (movie, fight + save, load)
G2="/c/Users/lovas/Claude/God Of War II"
START=70 bash "$G2/port/vu1clip/nat8_runs.sh" DEF update_nat8g update_nat8g DEF
while [ -f "$G2/port/switch/console.lock" ]; do sleep 30; done
sleep 60
DEF=$(grep -o 'THE console default now: update_[a-z0-9]*' "$G2/docs/status.md" | tail -1 | sed 's/.*: //')
cd "/c/Users/lovas/Claude/God Of War" || exit 1
TRANSFER=ftp DEFAULT_UPDATE=$DEF bash "$G2/port/vu1clip/console_clip.sh" update_nat8g "$G2/port/vu1clip/con_n8_full" "M 1 2" > "$G2/port/vu1clip/con_n8_full.log" 2>&1
echo "full check exit $?"; grep -E "readback|RESTORE|locked" "$G2/port/vu1clip/con_n8_full.log"
for r in runM run1 run2; do f="$G2/port/vu1clip/con_n8_full/$r/log.txt"; [ -f "$f" ] && echo "$r: $(wc -l < "$f") lines"; done
f="$G2/port/vu1clip/con_n8_full/run1/log.txt"; [ -f "$f" ] && echo "fight: $(python3 "$G2/port/vu1clip/fps.py" "$f" | tr '\n' ' ')"
echo FINAL_DONE
