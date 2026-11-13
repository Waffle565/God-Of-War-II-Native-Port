#!/bin/bash
# gow2-nat27: symlines.py on a run's pcs file (WSL). usage: sl.sh <pcs file (Windows-relative to port/nat27)> <lo> <hi> <regex> [N]
cd "/mnt/c/Users/lovas/Claude/God Of War II/port/nat27" && python3 symlines.py "$1" ${ELF:-/root/prof26_nat25d.elf} "$2" "$3" "$4" ${5:-25}
