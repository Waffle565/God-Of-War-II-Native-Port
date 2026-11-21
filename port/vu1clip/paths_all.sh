#!/bin/bash
# gow2-clip: runLit pc paths of the clip-path kinds on the recordings
cd '/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
for k in ${KINDS:-3 11 8 9 10 17}; do echo "#### kind $k"; N=${N:-8} W=${W:-200} bash paths.sh $k ${RECS:-par_f1 rec_g1 rec_g2 rec_hw}; done
