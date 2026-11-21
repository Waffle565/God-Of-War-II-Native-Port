#!/bin/bash
# gow2-iopn5: native run n5_nat vs shadow (oracle) run u5_shadow: traces without the getter lines (#6 / #8 / #10 / #13,
# read directly by the native code), PCM RMS per 10 s, compiled 989NOMID instructions per 5 s window
cd "$(dirname "$0")"
G2="$(cd ../.. && pwd)"
for r in u5_shadow n5_nat; do
  grep -Ev "^sd (6|8|10|13) " "$r/libsd.trace" | head -n 150000 > "$r/noget.trace"
done
python -I "$G2/tools/iop/sndtrace_cmp.py" u5_shadow/noget.trace n5_nat/noget.trace > u5n5_cmp_noget.txt 2>&1
python -I "$1" u5_shadow/audio.pcm n5_nat/audio.pcm 10 > u5n5_rms.txt
for r in t6_nat n5_nat; do
  grep -ao "compiled 989nomid_irx=[0-9]*" $r/run.log | cut -d= -f2 | awk -v r=$r '{s+=$1;n++} END {printf "%s windows %d compiled 989nomid avg %.2f M\n", r, n, s/n/1e6}'
  grep -ao "handwritten 989nomid_irx=[0-9]*" $r/run.log | cut -d= -f2 | awk -v r=$r '{s+=$1;n++} END {printf "%s handwritten 989nomid avg %.2f M\n", r, s/n/1e6}'
  grep -ao "interpreted=[0-9]*" $r/run.log | sort | uniq -c | head -3
  grep -a "audio-stats" $r/run.log | grep -o "missing_audible=[0-9]*" | sort | uniq -c | head -5
done
