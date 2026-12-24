#!/bin/bash
# build.sh <variant: old | D | c10> : devkitA64 (Switch flags) for the function TU + stubs, aarch64-linux g++ for the driver and link
set -e
B=$(cd $(dirname $0); pwd); V=$1; O=${EPERF_OUT:-/root/eperf_out}/out_$V; mkdir -p $O
ln -sfn "/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-comb10" /tmp/eperf_e; E=/tmp/eperf_e; BB=/root/comb9-switch-build; G=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-
F="-DPS2X_DK -DPS2X_ENABLE_IOP_RPC_TRACE=0 -DSSE2NEON_PRECISE_DIV=1 -DSSE2NEON_PRECISE_DP=1 -DSSE2NEON_PRECISE_MINMAX=1 -DSSE2NEON_PRECISE_SQRT=1 -DUSE_SSE2NEON -I$BB/_deps/sse2neon-src -I$E/ps2xRuntime/src/lib/vu -I$E/ps2xRuntime/src/runner -I$E/ps2xRuntime/include -I$E/ps2xRuntime/src/lib/Kernel -I$E/ps2xIOP/include -I/root/g2sw/inputs-ee2/include -march=armv8-a+crc+crypto -mtune=cortex-a57 -ffunction-sections -fdata-sections -D__SWITCH__ -O2 -DNDEBUG -std=gnu++20 -fPIE -march=armv8-a+fp+simd -fsigned-char -ffp-contract=off -fno-exceptions"
if [ $V = c10 ]; then SRC=$B/c10.cpp; INC="-I${EPERF_C10:-/root/eperf_c10}"; else SRC=$B/nat.cpp; INC="-I${EPERF_VARS:-/root/eperf_vars}/$V"; fi
nice -n 19 ${G}g++ $INC $F -c $SRC -o $O/fn.o
nice -n 19 ${G}g++ $F -c $B/stubs.cpp -o $O/stubs.o
# the targets of comb10's direct calls: empty stubs (never called: the fake dispatcher does not call)
${G}nm -u $O/fn.o | awk '/_Z[0-9]*sub_00/ {print $2}' | sort -u | sed 's/.*/extern "C" void S_&() {}/' > /dev/null
${G}nm -u $O/fn.o $O/stubs.o | awk '$1=="U"{print $2}' | sort -u > $O/undef.txt
aarch64-linux-gnu-g++ -O2 -c $B/driver.cpp -o $O/driver.o
# undefined sub_* symbols -> one assembly file of empty functions
grep '^_Z.*sub_00' $O/undef.txt | awk '{printf ".globl %s\n.type %s,%%function\n%s:\n ret\n", $1, $1, $1}' > $O/subs.s || true
aarch64-linux-gnu-as $O/subs.s -o $O/subs.o
aarch64-linux-gnu-g++ -static -o $O/bench $O/driver.o $O/fn.o $O/stubs.o $O/subs.o 2>&1 | head -20
ls -la $O/bench
