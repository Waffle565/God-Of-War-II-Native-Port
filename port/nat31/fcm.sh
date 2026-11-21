#!/bin/bash
# gow2-nat31: FP compares (fcm*) vs integer compares in the first function matching $2 of ELF $1 (harness aarch64 binaries: system objdump)
E=$1; l=$(aarch64-linux-gnu-nm -C -n --defined-only $E | grep -E " [tTwW] " | grep -n -m1 -- "$2" | cut -d: -f1)
a=$(aarch64-linux-gnu-nm -C -n --defined-only $E | grep -E " [tTwW] " | sed -n "${l}p;$((l+1))p" | awk '{print "0x"$1}' | tr '\n' ' '); set -- $a
aarch64-linux-gnu-objdump -d --no-show-raw-insn --start-address=$1 --stop-address=$2 $E > /tmp/fcm.txt
echo "insns $(grep -c '^ *[0-9a-f]*:' /tmp/fcm.txt) fcm $(grep -cE '\sfcm' /tmp/fcm.txt) fcm#0 $(grep -cE '\sfcm.*#0.0' /tmp/fcm.txt) cmeq $(grep -cE '\scmeq' /tmp/fcm.txt) cmtst $(grep -cE '\scmtst' /tmp/fcm.txt)"
grep -E '\sfcm.*#0.0' /tmp/fcm.txt | head -5
