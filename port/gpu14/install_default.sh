#!/bin/bash
# gow2-gpu14: after the console lock is free: CURRENT_DEFAULT = update_gpu14b (commit), then one console_hw.sh "Pb"
# session (a fight on the new default; its restore installs it and reads the md5 back). Retries on a lock race.
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
end=$((SECONDS + 240 * 60))
while [ -f "$LOCK" ] && [ $SECONDS -lt $end ]; do sleep 15; done
[ -f "$LOCK" ] && { echo "lock never cleared"; exit 1; }
cd "$G2" || exit 1
if ! grep -q "^CURRENT_DEFAULT: update_gpu14b " docs/status.md; then
  python -I port/gpu14/setdefault.py docs/status.md || exit 1
  git add docs/status.md
  git diff --cached --stat
  git -c user.name=Waffle565 -c user.email=lovascodaniele@gmail.com commit -q -m "CURRENT_DEFAULT = update_gpu14b (gow2-switch a2ad80f = 07dfbc9 + gow2-gpu14; user OK 2026-11-17)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" || exit 1
fi
UPD=update_gpu14b MAXMIN=240 bash "$G2/port/gpu14/waitrun.sh" i1 "Pb" "GOW_PERF_DIAG=1"
