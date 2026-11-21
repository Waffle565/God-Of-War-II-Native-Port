#!/bin/bash
# gow2-iopn24: when the console is free: re-check CURRENT_DEFAULT, commit the new line, install it (port/hw4/install_default.sh)
G2="/c/Users/lovas/Claude/God Of War II"
cd "$G2" || exit 1
busy() { for p in $(ps -e | awk 'NR>1{print $1}'); do case "$(cat /proc/$p/cmdline 2>/dev/null | tr -d '\000')" in *nat2[45]/seq*|*runcon.sh*) return 0;; esac; done; return 1; }
until [ ! -f port/switch/console.lock ] && ! busy; do sleep 20; done
sleep 30; [ ! -f port/switch/console.lock ] && ! busy || exec bash "$0"
cur=$(grep "^CURRENT_DEFAULT:" docs/status.md | head -1)
case "$cur" in "CURRENT_DEFAULT: update_nat24b main_md5=3ff0158bef70a3ba10331be9a659275a"*) ;; *) echo "DEFAULT CHANGED: $cur"; exit 1;; esac
[ "$(md5sum port/switch/out/update_iopn24b/atmosphere/contents/0100D0D0600C0000/exefs/main | cut -d' ' -f1)" = 0a92ec8e5b119fcea98ebfd4053f885a ] || { echo "local md5 wrong"; exit 1; }
python - <<'PY'
p='docs/status.md'
s=open(p,encoding='utf-8',newline='').read()
old=[l for l in s.split('\n') if l.startswith('CURRENT_DEFAULT:')][0]
new='CURRENT_DEFAULT: update_iopn24b main_md5=0a92ec8e5b119fcea98ebfd4053f885a source=gow2-switch 8ce6ada (= dd287f3 nat24b + IOP 0x1486c from the fill thread ceab843 and iopn23\'s IOP pieces)'
s=s.replace(old,new,1)
open(p,'w',encoding='utf-8',newline='').write(s)
PY
git -c user.name=Waffle565 -c user.email=lovascodaniele@gmail.com commit -q docs/status.md -m "CURRENT_DEFAULT: update_iopn24b (gow2-switch 8ce6ada = dd287f3 + IOP ceab843; full handheld check passed, fps not worse than nat24b)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" || { echo "commit failed"; exit 1; }
git log --oneline -1
grep "^CURRENT_DEFAULT:" docs/status.md
cd "/c/Users/lovas/Claude/God Of War" && bash "$G2/port/hw4/install_default.sh" 2>&1 | sed -E "s/[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g"
echo NEWDEF_DONE
