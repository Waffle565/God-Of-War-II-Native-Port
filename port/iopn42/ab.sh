#!/bin/bash
# gow2-iopn42: A/B of the overlay pool policy on one PC build: GOW_OVERLAY_POOL=0 / 1 with GOW_SND_TIMEDIAG=1 (slot histogram)
cd "$(dirname "$0")"; B=${B:-p7}
for v in 0 1; do
  free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB"; exit 1; }
  timeout 240 bash run1.sh "$(pwd)/$B" ab_${B}_$v 150 0 GOW_IOP_THREAD=0 GOW_SND_TIMEDIAG=1 GOW_OVERLAY_POOL=$v >/dev/null 2>&1
  L=runs/ab_${B}_$v/run.log
  echo "pool=$v: $(grep -ao 'w1410/33ec=[0-9.]*ms/[0-9]*' $L | sed 's/w1410\/33ec=//; s/ms\// /' | awk '{ms+=$1;c+=$2} END{printf "%.2f us/call (%d)", ms*1000/c, c}') $(grep -a 'fn 0b time' $L | awk '{for(i=1;i<=NF;i++){if($i=="soundSet"){split($(i+1),a,"ms/");s+=a[1];sn+=a[2]} if($i=="stream"){split($(i+1),b,"ms/");t+=b[1];tn+=b[2]}}} END{printf "soundSet %.2f us stream %.2f us", s*1000/sn, t*1000/tn}') err=$(grep -ac '989 ERROR' $L)"
  grep -a "overlay slots" $L | tail -2
  rm -f runs/ab_${B}_$v/card.ps2
done
echo AB_DONE
