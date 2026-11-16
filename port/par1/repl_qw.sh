#!/bin/bash
cd /root
P='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/par_f1'
GOW_VU1N_REPLAY_PAR_QW=1 GOW_VU1N_REPLAY_PAR_BY=${1:-hdr} GOW_VU1N_REPLAY_PAR_MASK="$P.mask" GOW_VU1N_REPLAY_PAR_MIX=1 GOW_VU1N_REPLAY_PAR_RESYNC=1 GOW_VU1N_REPLAY_PAR=1 \
  /root/vu1h/par1x "$P.rec" 2>&1 | grep -E "vu1n-par-bucket|vu1n-par-qw|vu1n-par\] n=" | cut -c1-1500
