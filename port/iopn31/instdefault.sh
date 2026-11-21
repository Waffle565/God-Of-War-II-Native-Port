#!/usr/bin/env bash
# gow2-iopn31: when the console lock is free, commit CURRENT_DEFAULT = update_iopn31c (first), then a restore-only
# console session (phase "none": installs CURRENT_DEFAULT, md5 read back).
G2="/c/Users/lovas/Claude/God Of War II"; L="$G2/port/switch/console.lock"
while [ -f "$L" ]; do sleep 3; done
cd "$G2" || exit 1
grep -q "^CURRENT_DEFAULT: update_nat29i " docs/status.md || { echo "CURRENT_DEFAULT changed meanwhile: $(grep '^CURRENT_DEFAULT:' docs/status.md | cut -c1-80); not switched"; exit 1; }
python -I port/iopn31/setdefault.py docs/status.md || exit 1
git add docs/status.md && git -c user.name=Waffle565 -c user.email=lovascodaniele@gmail.com commit -q -m "status: CURRENT_DEFAULT = update_iopn31c (gow2-switch 05cfcef = update_nat29i + gow2-iop iopn31; full handheld check r2 passed)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" && git log --oneline -1
UPD=update_iopn31c bash port/iopn31/runcon.sh inst none
cat port/iopn31/inst.log | grep -v "^ \|Traceback\|TimeoutError"
