#!/bin/bash
# gow2-nat8: waits for the console lock to clear, reads the default from docs/status.md, then the A / B sessions
G2="/c/Users/lovas/Claude/God Of War II"
while [ -f "$G2/port/switch/console.lock" ]; do sleep 30; done
sleep 30
DEF=$(grep -o 'THE console default now: update_[a-z0-9]*' "$G2/docs/status.md" | tail -1 | sed 's/.*: //')
[ -d "$G2/port/switch/out/$DEF" ] || { echo "no default package $DEF"; exit 1; }
echo "default $DEF"
START=${START:-20} DEFAULT_UPDATE=$DEF bash "$G2/port/vu1clip/pair.sh" con_n8 $DEF update_nat8d update_nat8d:GOW_VU1PKT_KTIME=1 \
  update_nat8d:GOW_VU1PKT_KTIME=1,GOW_VU1PKT_TV=0 update_nat8d $DEF
