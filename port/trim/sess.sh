#!/bin/bash
# gow2-trim console session (handheld, FTP, runtime default clocks = max: no clock lines in env.txt; one lock hold, SESS_TOKEN
# scheme of port/comb10/sess.sh; console script port/comb8/console_hw_c8.sh, unchanged: it re-reads CURRENT_DEFAULT,
# restores the default and reads its md5 back). Start only after the coordinator's go; waits (MAXW s, default 3600) until
# the lock has been free QGAP s (default 60).
#   t1: 3 interleaved fight pairs update_trim1 (1b) vs update_comb10a (1c, no PGO, md5 a6170cd8), ABBAAB; then
#       1y = update_trim1 with GOW_VU1PKT_KCHECK=1 (typed kernels vs the oracle) and
#       1x = update_trim1 with the GSWorker sampler (1000 Hz, sampler on core 3) + GOW_PC_SAMPLE_LR on memcpy / memmove
#            (one symbol in this ELF) and __aarch64_read_tp: the callers of the profile's "memmove 0.87" (proposal B)
#   t2: tie-break pair (1c 1b) when the t1 means are within TIE fps (default 2) or the pairs disagree in sign, while the
#       session is under CAP s (default 4200)
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
U=${UPD:-update_trim1}; B=${UPD2:-update_comb10a}
SY=port/trim/syms_$U.txt.gz
[ -f "$SY" ] || { echo "no $SY"; exit 1; }
rng() { zcat "$SY" | awk -v s="$1" '$3==s {a=$1; f=1; next} f && $1!=a {print a "-" $1; exit}' | sed 's/^0*//; s/-0*/-/'; }
LR="$(rng memcpy),$(rng __aarch64_read_tp)"
echo "LR ranges $LR"
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
free0=-1; last=""
while :; do
  [ "$(el)" -ge "${MAXW:-3600}" ] && { echo "$(date +%T) QUEUE TIMEOUT after $(el) s: not started"; exit 1; }
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  if [ -z "$h" ]; then [ $free0 -lt 0 ] && free0=$(el); else free0=-1; fi
  [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge "${QGAP:-60}" ] && { echo "$(date +%T) lock free ${QGAP:-60} s: go"; break; }
  sleep 5
done
lock_take "$L" "gow2-trim $(date '+%Y-%m-%d %H:%M') (session t1-t2)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh" CLOCK_ENV=
S="GOW_PC_SAMPLE=1000 GOW_PC_SAMPLE_THREADS=GSWorker GOW_PC_SAMPLE_CORE=3 GOW_PC_SAMPLE_LR=$LR"
UPD=$U UPD2=$B bash port/trim/runcon.sh t1 "1b 1c 1c 1b 1b 1c 1y 1x" "" "$S" "GOW_VU1PKT_KCHECK=1"
fps() { python -I port/gpu11/gssum.py "$1/log.txt" 2>/dev/null | grep " fight " | sed 's/.* fps \([0-9.]*\).*/\1/' | head -1; }
v=$(for s in "" _2 _3; do echo "$(fps port/trim/t1/run1b$s) $(fps port/trim/t1/run1c$s)"; done)
echo "t1 fight fps (trim1 comb10a): $(echo "$v" | tr '\n' ',')"
tie=$(echo "$v" | awk -v T="${TIE:-2}" 'NF==2 {n++; d=$1-$2; s+=d; if (d>0) p++; else m++} END {if (n<3) {print 1; exit} a=s/n; if (a<0) a=-a; print (a<T || (p>0 && m>0)) ? 1 : 0}')
if [ "$tie" = 1 ] && [ $(( $(date +%s) - s0 )) -lt "${CAP:-4200}" ]; then
  echo "close: tie-break pair t2"; UPD=$U UPD2=$B bash port/trim/runcon.sh t2 "1c 1b"
else echo "no tie-break (tie=$tie, session $(( $(date +%s) - s0 )) s)"; fi
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
