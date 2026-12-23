#!/usr/bin/env bash
# gow2-fc10: wait (up to GATE_MAX_S, default 10 h) until gate.ps1 says CLEAR on two checks 5 min apart (a gap between
# two trim steps is not taken for the end), then start the suite (start.sh) and the detached watcher (fc10.py watch,
# alerts -> port/fc10/alerts.txt). Log port/fc10/gate.out. Exit 0 = started, 2 = timeout, 3 = suite already running.
cd "$(dirname "$0")/../.."
O=port/fc10; G="$(cygpath -w "$PWD/$O/gate.ps1")"
t0=$(date +%s); ok=0; last=""
while :; do
  s=$(powershell -NoProfile -File "$G" 2>&1 | tr -d '\r')
  [ "$s" != "$last" ] && echo "$(date '+%F %T') $s" >> $O/gate.out; last=$s
  if [[ $s == CLEAR* ]]; then ok=$((ok + 1)); else ok=0; fi
  [ $ok -ge 2 ] && break
  [ $(( $(date +%s) - t0 )) -ge ${GATE_MAX_S:-36000} ] && { echo "$(date '+%F %T') GATE_TIMEOUT" >> $O/gate.out; exit 2; }
  sleep 300
done
[ -f $O/run.on ] && { echo "$(date '+%F %T') suite already running" >> $O/gate.out; exit 3; }
bash $O/start.sh >> $O/gate.out 2>&1
W="$(cygpath -w "$PWD")"
powershell -NoProfile -c "\$p = Start-Process -FilePath python -ArgumentList 'port/fc10/fc10.py','watch' -WorkingDirectory '$W' -WindowStyle Hidden -RedirectStandardOutput '$W\port\fc10\watch.out' -RedirectStandardError '$W\port\fc10\watch.err' -PassThru; \$p.PriorityClass = 'BelowNormal'; 'watcher pid ' + \$p.Id" >> $O/gate.out 2>&1
echo "$(date '+%F %T') GATE_STARTED" >> $O/gate.out
