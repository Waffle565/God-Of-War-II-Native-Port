#!/bin/bash
# gow2-clip2: wait for the console lock, full check of update_clip6, then fights update_iopn5 / update_clip6
G2="/c/Users/lovas/Claude/God Of War II"; V="$G2/port/vu1clip"
while [ -f "$G2/port/switch/console.lock" ]; do sleep 20; done
sleep 5; while [ -f "$G2/port/switch/console.lock" ]; do sleep 20; done
cd "/c/Users/lovas/Claude/God Of War" || exit 1
bash "$V/console_clip.sh" update_clip6 "$V/con_7_1" "M 1 2" > "$V/con_7_1.log" 2>&1; echo "EXIT $?" >> "$V/con_7_1.log"
grep -E "readback|RESTORE FAILED|locked" "$V/con_7_1.log"
[ -f "$V/con_7_1/run1/log.txt" ] && echo "1 update_clip6: $(python3 "$V/fps.py" "$V/con_7_1/run1/log.txt" | tr '\n' ' ')"
if grep -q "RESTORE FAILED" "$V/con_7_1.log"; then
  for t in 1 2 3; do sleep 20; bash "$V/restore.sh" update_iopn5 "$V/con_7_1/restore$t" > "$V/con_7_1.restore$t.log" 2>&1
    grep -E "readback" "$V/con_7_1.restore$t.log"; grep -q "readback md5 6ada03ed0d53822e38ac809979b5a82a" "$V/con_7_1.restore$t.log" && break; done
fi
START=1 bash "$V/pair.sh" con_7 update_iopn5 update_clip6
echo SEQ_DONE
