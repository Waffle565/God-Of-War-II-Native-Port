#!/bin/bash
# gow2-nat26: symlines.py on a run's pcs file (WSL). usage: sl.sh <pcs file (Windows-relative to port/nat26)> <lo> <hi> <regex> [N]
cd "/mnt/c/Users/lovas/Claude/God Of War II/port/nat26" && python3 symlines.py "$1" ${ELF:-/root/prof26_nat25d.elf} "$2" "$3" "$4" ${5:-25}
