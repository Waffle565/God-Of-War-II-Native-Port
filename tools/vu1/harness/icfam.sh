#!/bin/bash
# gow2-vu1sw: A57 cost of one family on a per-family recording: icfam.sh <fam mask hex> <records> <harness> [TOP]
# (copies the harness to <harness>_<tag> so several can run at once; prints icount.sh's summary)
cd /root/vu1h
m=$1; rec=$2; h=$3; tag=${4:-$(basename $rec .rec)}
cp $h ${h}_$tag
GOW_VU1N_REPLAY_FAMS=$m GOW_VU1N_REPLAY_FAMONLY=1 TOP=${TOP:-12} bash "$(dirname "${BASH_SOURCE[0]}")/icount.sh" $rec ${h}_$tag 2>&1 | cut -c1-140
rm -f ${h}_$tag ${h}_$tag.dis
