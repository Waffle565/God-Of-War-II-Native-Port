#!/bin/bash
# gow2-iopn37: when the console lock is free: CURRENT_DEFAULT -> update_iopn37c (newdef.txt), committed first, then a
# restore-only console session (phases "none": console_hw.sh's restore installs CURRENT_DEFAULT and reads it back)
G2="/c/Users/lovas/Claude/God Of War II"; L="$G2/port/switch/console.lock"
while [ -f "$L" ]; do sleep 5; done
cd "$G2" || exit 1
cur=$(grep '^CURRENT_DEFAULT:' docs/status.md | sed 's/^CURRENT_DEFAULT: *//; s/ .*//')
[ "$cur" = update_nat34e ] || { echo "CURRENT_DEFAULT is $cur, not update_nat34e: stop"; exit 1; }
[ -z "$(git diff --cached --name-only)" ] || { echo "index not clean: stop"; exit 1; }
[ -z "$(git diff --name-only docs/status.md)" ] || { echo "docs/status.md has uncommitted edits (another agent?): stop"; exit 1; }
python -I - <<'PY'
p='docs/status.md'
b=open(p,'rb').read().decode('utf-8')
new=open('port/iopn37/newdef.txt',encoding='utf-8').read().strip('\n')
lines=b.split('\n')
idx=[i for i,l in enumerate(lines) if l.startswith('CURRENT_DEFAULT:')]
assert len(idx)==1
lines[idx[0]]=new
open(p,'wb').write('\n'.join(lines).encode('utf-8'))
PY
git add docs/status.md
[ "$(git diff --cached --name-only)" = docs/status.md ] || { echo "unexpected staged files"; exit 1; }
git diff --cached --stat
git -c user.name=Waffle565 -c user.email=lovascodaniele@gmail.com commit -q -m "CURRENT_DEFAULT: update_iopn37c (IOP threads as native body stacks, stack arguments as C++ values; gow2-iopn37 check r3 passed)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" && git log --oneline -1
grep '^CURRENT_DEFAULT:' docs/status.md | cut -c1-100
UPD=update_iopn37c bash port/iopn37/waitrun.sh inst none
echo INSTALL_DONE
