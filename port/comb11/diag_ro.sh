#!/bin/bash
# perf-comb11: READ-ONLY console diagnosis after the 23:16 run that launched the old base build (FTP list / get only).
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; source port/hw/console_lock.sh; L=port/switch/console.lock
lock_take "$L" "perf-comb11 $(date '+%Y-%m-%d %H:%M') (read-only diagnosis)" >/dev/null || { echo "lock busy"; exit 1; }
trap 'lock_release "$L"' EXIT
RED="$G2/port/hw/redact_run.py"; D="$G2/port/comb11/diag"; mkdir -p "$D"
Fg() { (cd "/c/Users/lovas/Claude/God Of War" || exit 1; for k in 1 2 3; do timeout 300 python -I "$RED" python -I tools/switch_ftp.py "$@" && exit 0; sleep 5; done; exit 1); }
for p in atmosphere atmosphere/config atmosphere/contents/0100D0D0600C0000 atmosphere/contents/0100D0D0600C0000/exefs \
         atmosphere/contents/0100D0D0600A0000 atmosphere/contents/0100D0D0600A0000/exefs atmosphere/crash_reports atmosphere/fatal_errors; do
  echo "== ls $p"; Fg ls "$p" 2>&1 | tail -n 25; done
for f in atmosphere/config/override_config.ini atmosphere/config/system_settings.ini; do
  echo "== get $f"; Fg get "$f" "$D/$(basename $f)" >/dev/null 2>&1 && cat "$D/$(basename $f)" | grep -v '^;' | grep -v '^$' | head -30 || echo "(not present)"; done
for f in main main.npdm; do Fg get atmosphere/contents/0100D0D0600C0000/exefs/$f "$D/g2_$f" >/dev/null 2>&1; done
md5sum "$D"/g2_main* port/switch/out/update_irxfix/atmosphere/contents/0100D0D0600C0000/exefs/main*
echo DIAG_DONE
