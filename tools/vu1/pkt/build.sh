#!/bin/bash
# gow2-pkt: builds a tools/vu1/pkt program (deps.cpp, pktcheck.cpp) against the objects of a replay harness built by
# tools/vu1/harness/build.sh or sync_build.sh (same flags; /root/vu1h/obj_<harness>, main.o left out).
# usage (WSL root): build.sh <x86|arm> <harness name> <program>  -> /root/vu1h/<program>_<harness>
set -e
arch=$1; hn=$2; prog=$3
H=/root/vu1h; O=$H/obj_$hn; R=$H/rt_$hn
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMMON="-pthread -std=c++20 ${OPT:--O2} -DNDEBUG -fsigned-char -ffp-contract=off -ffunction-sections -fdata-sections -I$R/include -I$R/include/runtime -I$R/src/lib"
if [ "$arch" = arm ]; then
    SSE2NEON=${SSE2NEON:-$(ls -d /root/gow2-switch-build/_deps/sse2neon-src /root/gow-switch-build*/_deps/sse2neon-src 2>/dev/null | head -1)}
    CXX="aarch64-linux-gnu-g++ $COMMON -march=armv8-a+fp+simd -mtune=cortex-a57 -DUSE_SSE2NEON -I$SSE2NEON"; LD=aarch64-linux-gnu-g++
else
    CXX="g++ $COMMON -msse4.2"; LD=g++
fi
mkdir -p $O/pkt
$CXX -c "$HERE/$prog.cpp" -o $O/pkt/$prog.o
objs=$(ls $O/*.o | grep -v '/main\.o$')
$LD -static -pthread -Wl,--gc-sections -o $H/${prog}_$hn $objs $O/pkt/$prog.o
ls -la $H/${prog}_$hn
