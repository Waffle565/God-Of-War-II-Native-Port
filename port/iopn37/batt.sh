#!/usr/bin/env bash
# gow2-iopn37: PC battery (one instance at a time, silent): inline x2 (Switch mode), inline old batch, IOP thread, shadow, movie
cd "$(dirname "$0")"
B=${B:-b1}
run() { n=$1; s=$2; shift 2
  free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
  timeout $((s + 80)) bash run1.sh "$(pwd)/$B" $n $s 0 "$@" >/dev/null 2>&1
  L=runs/$n/run.log; bash sum.sh $n
  echo "  $n: $(grep -ao 'irx_reached=[0-9]*' $L | tail -1) windows=$(grep -ac 'instructions native=' $L) VPK=$(grep -ac 'VPK header [0-9]* (native' $L) iop_ms=$(grep -ao 'iop_ms=[0-9.]*' $L | tail -20 | cut -d= -f2 | tr '\n' ' ')"
  echo "  $n: $(grep -a 'IOP:native\] instructions' $L | tail -1 | grep -o 'time total=[^|]*')"
  echo "  $n: $(grep -a 'IOP:thread\] window' $L | tail -1 | grep -o 'audio clock.*')"
  echo "  $n: rate $(grep -ao 'rate<=[0-9.]*' $L | sort | tail -1) $(grep -a 'snd989-shadow\] calls' $L | tail -1 | cut -c1-200) smpd_mismatch_lines=$(grep -ac 'smpd-shadow\] mismatch' $L) snd_mismatch_lines=$(grep -ac 'snd989-shadow\] mismatch' $L) smpd_last: $(grep -a 'smpd-shadow\]' $L | grep -v mismatch | tail -3 | cut -c1-160 | tr '
' ';')"
  rm -f runs/$n/mc0/* runs/$n/mc1/* runs/$n/card.ps2 2>/dev/null; }
for t in ${TESTS:-i1 o1 th st sh mv}; do case $t in
  i1|i2|i3) run ${P:-x}_$t 150 GOW_IOP_THREAD=0 GOW_PERF_DIAG=1 ;;
  o1) run ${P:-x}_$t 150 GOW_IOP_THREAD=0 GOW_PERF_DIAG=1 GOW_IOP_AUDIO_BATCH=0 ;;
  th) run ${P:-x}_$t 150 GOW_PERF_DIAG=1 ;;
  sh) run ${P:-x}_$t 180 GOW_IOP_THREAD=0 GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1 ;;
  st) run ${P:-x}_$t 150 GOW_IOP_THREAD=0 GOW_PERF_DIAG=1 GOW_SOUND_THREAD=0 ;;
  mv) run ${P:-x}_$t 150 GOW_IOP_THREAD=0 GOW_MOVIE_NOW=1 ;;
esac; done
echo BATT_DONE
