#!/bin/bash
# gow2-nat21: wait (up to ~170 s) until no compiler runs (another build done). usage (WSL root): waitcc.sh
for i in $(seq 1 34); do n=$(pgrep -f cc1plus | wc -l); [ "$n" = 0 ] && break; sleep 5; done
echo "cc1plus=$n"; pgrep -fa qemu-aarch64 | head -1 | cut -c1-100
