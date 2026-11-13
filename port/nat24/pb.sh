#!/bin/bash
# gow2-nat24: rebuild pkbench (x86 pkx24) after a tools change. usage (WSL root): pb.sh [hn]
cd '/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt' && bash build.sh x86 ${1:-pkx24} pkbench 2>&1 | grep -E 'error|rwx'
