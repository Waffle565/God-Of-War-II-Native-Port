#!/bin/bash
# gow2-nat34: memorule over the replay recordings (.rec) too. usage (WSL root): rulerec.sh [recordings...]
REC='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
[ $# -eq 0 ] && set -- par_f1 rec_a rec_b rec_g1 rec_g2 rec_g3 rec_g4 rec_live rec_hw
for r in "$@"; do echo "== $r"; /root/vu1h/memorule_${HN:-pkx34} "$REC/$r.rec" 2>/dev/null | grep -E "complement|key-bad|^  kind|same read-set" | cut -c1-200; done
