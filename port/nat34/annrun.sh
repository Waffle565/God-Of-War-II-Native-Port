#!/bin/bash
# gow2-nat34: annot.py for tset::tagT of one run dir (fight segment). usage (WSL root): annrun.sh <run dir rel. to port/nat34> <out>
D="/mnt/c/Users/lovas/Claude/God Of War II/port/nat34"
python3 "$D/annot.py" "$D/$1/pcs_GSWorker.txt.gz" /root/elf_update_nat34c.elf 105000 330000 '^vu1pkt::tv::tset::tagT\(' 0 "$D/$2" > /dev/null 2>&1
wc -l "$D/$2"
