#!/usr/bin/env bash
# gow2-cmp4: after final15: s2 (VCHK=3 + SETCHK) again on bin15 (its first run was stopped: it started in the same second as another agent's run)
cd "$(dirname "$0")/../.."
until grep -q "^FINALDONE" port/cmp3/menu15.out 2>/dev/null; do sleep 20; done
busy() { powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; }
while :; do if busy; then sleep 3; continue; fi; sleep $((1 + RANDOM % 3)); busy || break; done
BIN=port/cmp3/bin15 ONLY=2 bash port/cmp3/checks.sh > port/cmp3/checks15b.out 2>&1
echo S2DONE >> port/cmp3/checks15b.out
