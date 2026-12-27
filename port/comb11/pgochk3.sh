#!/bin/bash
# perf-comb11 (WSL root): per-function counter sums of ps2_vu1_core.gcda: is m2 (old + new merge) = old + new on the
# functions with equal checksums, and = new on the changed / new ones?
GD=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcov-dump; W=/root/pgo-chk
P='#root#gow2-switch-build#ps2xRuntime#CMakeFiles#ps2_runtime.dir#src#lib#vu#ps2_vu1_core.gcda'
sums() { $GD -l "$1/$P" 2>/dev/null | awk '/FUNCTION ident=/ {match($0, /ident=[0-9]*, lineno_checksum=0x[0-9a-f]*, cfg_checksum=0x[0-9a-f]*/); id = substr($0, RSTART + 6, RLENGTH - 6); gsub(/[ ,]/, "", id); next}
  /: *[0-9]+:( [0-9]+)+ *$/ && id != "" {n = split($0, a, ":"); m = split(a[n], v, " "); for (i = 1; i <= m; i++) s[id] += v[i]}
  END {for (k in s) printf "%s %.0f\n", k, s[k]}' | sort; }
sums $W/new > $W/c_new; sums /root/pgo-data > $W/c_old; sums /root/pgo-data-comb11 > $W/c_m2
join $W/c_new $W/c_old > $W/c_no; join $W/c_no $W/c_m2 | awk '{n++; if ($4 == $2 + $3) eq++; else if ($4 == $2) nw++; else if ($4 == $3) od++; else ot++; tn += $2; to += $3; tm += $4}
  END {printf "common %d: m2=new+old %d, =new %d, =old %d, other %d; totals new %.3g old %.3g m2 %.3g\n", n, eq, nw, od, ot, tn, to, tm}'
join -v1 $W/c_new $W/c_old | join - $W/c_m2 | awk '{n++; if ($3 == $2) eq++; tn += $2; tm += $3} END {printf "new-only / changed %d: m2=new %d; totals new %.3g m2 %.3g\n", n, eq, tn, tm}'
