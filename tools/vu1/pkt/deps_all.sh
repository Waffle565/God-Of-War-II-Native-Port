#!/bin/bash
# gow2-pkt: deps.sh over every nrun kind of par_f1 (kinds from paths: 2..40, 254, 255), summaries to /root/g2pkd/all.txt
cd /root/g2pkd 2>/dev/null || mkdir -p /root/g2pkd
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
: > /root/g2pkd/all.txt
for k in $(seq 2 40) 254 255; do
  bash "$HERE/deps.sh" $k >> /root/g2pkd/all.txt 2>&1
done
echo done >> /root/g2pkd/all.txt
