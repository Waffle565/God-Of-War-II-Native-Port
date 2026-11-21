#!/usr/bin/env bash
# gow2-iopn30: effcheck pair (e1i IRX VPK / e1n native, LIBSD traces) then soak1 30 x 150 s, sequential (1 instance)
cd "$(dirname "$0")"
#TRACE=1 timeout 200 bash run1.sh "$PWD/b1" e1i 90 0 GOW_NATIVE_SND_VPK=0 >/dev/null 2>&1
#TRACE=1 timeout 200 bash run1.sh "$PWD/b1" e1n 90 0 >/dev/null 2>&1
#python -I ../../tools/iop/effcheck.py runs/e1i runs/e1n > effcheck.txt 2>&1
#rm -f runs/e1i/libsd.trace runs/e1n/libsd.trace
bash soak1.sh b2 150 t 30 > soak2.log 2>&1
