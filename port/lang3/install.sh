#!/bin/bash
# gow2-lang3: make update_lang3b the console default (after chk2 passed): CURRENT_DEFAULT line committed first, then
# exefs main + main.npdm put, md5 read-back. Run from the GoW1 repo root (tools/switch_lib.sh). Stops if the default
# changed from update_iopn38a meanwhile or the console is locked.
set -u
G2="/c/Users/lovas/Claude/God Of War II"; LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
NEW="$G2/port/switch/out/update_lang3b/$EX"
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
cur=$(grep '^CURRENT_DEFAULT:' "$G2/docs/status.md" | sed 's/^CURRENT_DEFAULT: *//; s/ .*//')
[ "$cur" = update_iopn38a ] || { echo "CURRENT_DEFAULT is $cur, not update_iopn38a: stop"; exit 1; }
[ "$(md5sum "$NEW/main" | cut -d' ' -f1)" = 25f8b175a72d0c079ed7d4919869beb8 ] || { echo "update_lang3b main md5 changed: stop"; exit 1; }
echo "gow2-lang3 $(date '+%Y-%m-%d %H:%M') (install update_lang3b)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
( cd "$G2" || exit 1
  [ -z "$(git diff --cached --name-only)" ] || { echo "index not clean: stop"; exit 1; }
  [ -z "$(git diff --name-only docs/status.md)" ] || { echo "docs/status.md has uncommitted edits: stop"; exit 1; }
  python -I - <<'PY'
p='docs/status.md'
b=open(p,'rb').read().decode('utf-8')
nl='\r\n' if '\r\n' in b else '\n'
new=('CURRENT_DEFAULT: update_lang3b main_md5=25f8b175a72d0c079ed7d4919869beb8 source=gow2-switch 336e648 (= update_iopn38a\'s '
     'IOP files + gow2-lang3 3c113e2: GOWDUB2 movie dubs, docs/lang-audio.md; inputs = inputs-iop; gow2-lang3 full handheld '
     'check chk2 `U P M 1 2 3 1b Pb`: ACCEPT ok x5, irx_reached=0, 0 989 ERROR / OUT OF DATA / MISSING FILE, missing_audible 0, '
     'Italian intro movie through its dub ended=1, save / Load / migrated card -> gameplay; fight fps 1b 43.6 vs Pb 44.5 (content))')
lines=b.split(nl)
idx=[i for i,l in enumerate(lines) if l.startswith('CURRENT_DEFAULT:')]
assert len(idx)==1
lines[idx[0]]=new
open(p,'wb').write(nl.join(lines).encode('utf-8'))
PY
  git add docs/status.md
  [ "$(git diff --cached --name-only)" = docs/status.md ] || { echo "unexpected staged files"; exit 1; }
  git diff --cached --stat
  git -c user.name=Waffle565 -c user.email=lovascodaniele@gmail.com commit -q -m "CURRENT_DEFAULT: update_lang3b (gow2-switch 336e648: iopn38 + GOWDUB2 movie dubs; gow2-lang3 chk2 passed)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" && git log --oneline -1 ) || exit 1
source tools/switch_lib.sh
RED="$G2/port/hw/redact_run.py"
exec > >(python -I "$RED") 2>&1
F() { for k in 1 2 3 4 5; do timeout 600 python -I "$RED" python -I tools/switch_ftp.py "$@" && return 0; sleep 3; done; return 1; }
sw_transfer >/dev/null
t=$(timeout 60 python -I "$RED" python -I tools/switch_bot.py title 2>/dev/null); [ "$t" = 0100D0D0600C0000 ] && sw_home_close "$G2/port/lang3"
F put "$NEW/main" $EX >/dev/null; F put "$NEW/main.npdm" $EX >/dev/null
mkdir -p "$G2/port/lang3/inst"; F get $EX/main "$G2/port/lang3/inst/main" >/dev/null
echo "installed main md5 $(md5sum "$G2/port/lang3/inst/main" | cut -d' ' -f1) (want 25f8b175a72d0c079ed7d4919869beb8)"
rm -rf "$G2/port/lang3/inst"
F ls switch/gow2 2>&1 | awk '{print $NF}' | tr '\n' ' '; echo
