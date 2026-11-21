#!/bin/bash
# gow2-nat31: symlines.py on a run's pcs file (WSL). usage: sl.sh <pcs file (Windows-relative to port/nat31)> <lo> <hi> <regex> [N]
cd "/mnt/c/Users/lovas/Claude/God Of War II/port/nat31" && python3 symlines.py "$1" ${ELF:-/root/elf_update_nat29i.elf} "$2" "$3" "$4" ${5:-25}
