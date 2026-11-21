#!/bin/bash
# gow2-nat34: make update_nat34c the console default once the console lock is free: CURRENT_DEFAULT committed first (only
# if it is still update_iopn35b and docs/status.md has no other uncommitted change), then a restore-only console_hw
# session (phase "none": its restore installs CURRENT_DEFAULT and reads the md5 back). usage: inst34.sh
G2="/c/Users/lovas/Claude/God Of War II"; L="$G2/port/switch/console.lock"
while [ -f "$L" ]; do sleep 10; done
cd "$G2" || exit 1
cur=$(grep "^CURRENT_DEFAULT:" docs/status.md | head -1)
case "$cur" in "CURRENT_DEFAULT: update_iopn35b "*) ;; *) echo "CURRENT_DEFAULT is no longer update_iopn35b: ${cur:0:80}"; exit 1;; esac
[ -z "$(git diff --name-only docs/status.md)" ] || { echo "docs/status.md has uncommitted changes: stop"; exit 1; }
M=$(md5sum port/switch/out/update_nat34c/atmosphere/contents/0100D0D0600C0000/exefs/main | cut -d' ' -f1)
[ "$M" = 72c9785ad3c1c8aa3842d8fbd1e59803 ] || { echo "update_nat34c main md5 $M unexpected"; exit 1; }
NEW="CURRENT_DEFAULT: update_nat34c main_md5=$M source=ext gow2-nat34 4414121 (= gow2-switch fb40159 / update_iopn35b + gow2-nat34: the VU1 worker's env switches as plain globals, the set-up groups' and the buffered kernels' cold paths out of line; gow2-nat34 checks c1 \`1b Pb Pb 1b 1x 1y\` and c2 \`M M 1 2 3 1b Pb\`: ACCEPT ok, 0 989 ERROR / OUT OF DATA, movie ended=1 x2, missing_audible 0, save / load / migrated card -> gameplay; VU1 run -3.9 % gameplay / -5 % fight, fight fps 1b 47.2 / 48.0 vs Pb 46.6 / 44.7 (c1))"
python -I - "$NEW" <<'EOF'
import sys
p = 'docs/status.md'; b = open(p, 'rb').read().decode('utf-8'); lines = b.split('\n')
i = next(k for k, l in enumerate(lines) if l.startswith('CURRENT_DEFAULT:'))
lines[i] = sys.argv[1]; open(p, 'wb').write('\n'.join(lines).encode('utf-8'))
EOF
[ "$(git diff --numstat docs/status.md | awk '{print $1+$2}')" = 2 ] || { echo "unexpected diff: stop"; git checkout docs/status.md; exit 1; }
git add docs/status.md && git -c user.name=Waffle565 -c user.email=lovascodaniele@gmail.com commit -q -m "status: CURRENT_DEFAULT = update_nat34c (gow2-nat34 4414121 = gow2-switch fb40159 + gow2-nat34; checks c1 / c2 passed, VU1 run -4..5 %)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" || exit 1
git log --oneline -1
cd "$G2/port/nat34" && UPD=update_nat34c bash runcon.sh inst none
grep -E "readback|restored|locked|^exit" inst.log
