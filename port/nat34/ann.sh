#!/bin/bash
# gow2-nat34: annot.py on one run dir / thread / symbol regex. usage (WSL root): ann.sh <run dir rel. to port/nat34> <thread> <regex> <out> [elf]
D="/mnt/c/Users/lovas/Claude/God Of War II/port/nat34"
python3 "$D/annot.py" "$D/$1/pcs_$2.txt.gz" ${5:-/root/elf_update_iopn35b.elf} 105000 330000 "$3" 0 "$D/$4" > /dev/null
head -1 "$D/$4"; wc -l < "$D/$4"
