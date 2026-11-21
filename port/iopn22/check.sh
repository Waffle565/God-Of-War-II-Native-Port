#!/bin/bash
# gow2-iopn20: verification of one pair run <tag> (port/iopnat/<tag>_shadow, <tag>_nat)
cd "$(dirname "$0")/runs"
G2="$(cd ../../.. && pwd)"
T=$1
for r in ${T}_shadow ${T}_nat; do
  grep -Ev "^sd (6|8|10|13) " "$r/libsd.trace" | head -n 150000 > "$r/noget.trace"
done
python -I "$G2/tools/iop/sndtrace_cmp.py" ${T}_shadow/noget.trace ${T}_nat/noget.trace > ../${T}_cmp_noget.txt 2>&1
tail -5 ../${T}_cmp_noget.txt | head -2
echo "shadow mismatch lines:"; grep -a "mismatches [1-9]" ${T}_shadow/run.log | grep -v "fn02 .* 0 mismatches\|0 mismatches" | cut -c1-200 | head -5
grep -a "\[smpd-shadow\] fn00" ${T}_shadow/run.log | tail -1 | cut -c1-240
grep -a "\[snd989-shadow\] calls/mismatches" ${T}_shadow/run.log | tail -1 | grep -o " 68[^ ]* [0-9/]*\| 4d[^ ]* [0-9/]*"
grep -a "reached" ${T}_shadow/run.log ${T}_nat/run.log | tail -2 | grep -o "smpdFn[^ ]*" | tr "\n" " "; echo
grep -a "\[smpd-shadow\]" ${T}_shadow/run.log | grep -ai "MISMATCH\|want\|unpredicted\|cycles [0-9]" | head -5
for r in ${T}_shadow ${T}_nat; do
  echo "$r: interpreted>0 windows $(grep -ao "interpreted=[0-9]*" $r/run.log | grep -vc "=0$") of $(grep -aoc "interpreted=" $r/run.log)"
  grep -a "audio-stats" $r/run.log | grep -o "missing_audible=[0-9]*" | sort | uniq -c
  grep -ac "989 ERROR\|OUT OF DATA" $r/run.log
done
grep -a "\[snd989-shadow\] calls/mismatches" ${T}_shadow/run.log | tail -1 | grep -o "reached.*" | cut -c1-900
python -I "$G2/tools/iop/effcheck.py" ${T}_shadow ${T}_nat
rm -f ${T}_shadow/libsd.trace ${T}_nat/libsd.trace
