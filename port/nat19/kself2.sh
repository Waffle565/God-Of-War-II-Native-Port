#!/bin/bash
# gow2-nat19: rebuild + run only kself (x86 pkx, then aarch64 pka through qemu), N cases (default 100000)
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'; N=${1:-100000}
bash "$H/sync.sh" kself > /root/vu1h/nat19_k86.log 2>&1 || { tail -5 /root/vu1h/nat19_k86.log; exit 1; }
echo "x86: $(/root/vu1h/kself_pkx $N 1 2>&1 | tail -1)"
ARCH=arm HN=pka bash "$H/sync.sh" kself > /root/vu1h/nat19_karm.log 2>&1 || { tail -5 /root/vu1h/nat19_karm.log; exit 1; }
echo "arm: $(qemu-aarch64 /root/vu1h/kself_pka $N 1 2>&1 | tail -2 | tr '\n' ' ' | grep -oE 'rpro [0-9]+|rclip [0-9]+|kself: .*')"
echo KSELF_DONE
