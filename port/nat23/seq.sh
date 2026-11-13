#!/bin/bash
# gow2-nat23: the candidate check of update_nat23b + paired fights + the TV bit 34 / 35 A/B (bits clear = 0xFFFFFFF3FFFFFFFF)
cd "/c/Users/lovas/Claude/God Of War II/port/nat23" || exit 1
CLR="GOW_VU1PKT_TV=0xFFFFFFF3FFFFFFFF"
bash runcon.sh con2 "Pb 1b M 1 2 3"
bash runcon.sh con3 "Pb 1b"
bash runcon.sh con4 "1b" "$CLR"
bash runcon.sh con5 "1b"
bash runcon.sh con6 "1b" "$CLR"
bash runcon.sh con7 "1b"
echo SEQ_DONE
