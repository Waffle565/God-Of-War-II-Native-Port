#!/bin/bash
# cpu2-gen: merge.sh over the eight GEN runs (f1 / f2 / r / x, arms on / off), WSL paths with spaces quoted.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/cpu2/merge_all.sh"
D="/mnt/c/Users/lovas/Claude/God Of War II/port/cpu2"
args=(); for r in f1 f2 r x; do for a in on off; do args+=("$D/${r}_$a"); done; done
bash "$D/merge.sh" "${args[@]}" && du -sh /root/pgo-data-cpu2 /root/pgo-data
