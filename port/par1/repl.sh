#!/bin/bash
# gow2-par1: two simulated workers owning whole objects on the vu1par recording (port/vu1rec/par_f1.*)
# usage (WSL root): repl.sh <BY: hdr|obj|rnd|run> <group sizes> [mix]
P='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/par_f1'
BY=$1; ns=$2; m=${3:-0}
[ "$BY" = run ] && BY=
GOW_VU1N_REPLAY_PAR_BY=$BY GOW_VU1N_REPLAY_PAR_MASK="$P.mask" GOW_VU1N_REPLAY_PAR_MIX=$m GOW_VU1N_REPLAY_PAR_RESYNC=1 GOW_VU1N_REPLAY_PAR=$ns \
  /root/vu1h/par1x "$P.rec" 2>&1 | grep -E "vu1n-par\] n=.*runs=|outside the VIF mask: " | cut -c1-600
