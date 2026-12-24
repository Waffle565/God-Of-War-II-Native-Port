# trace.sh <variant> <maxrec>: qemu in_asm + exec log (only the functions' address range) of one replay pass; dyn.py counts
B=$(cd $(dirname $0); pwd); V=$1; C="/mnt/c/Users/lovas/Claude/God Of War II/port/eenat/cap"; L=/tmp/eperf_$V.log
aarch64-linux-gnu-nm -C -S ${EPERF_OUT:-/root/eperf_out}/out_$V/bench | grep -E ' [tTW] ' > ${EPERF_OUT:-/root/eperf_out}/out_$V/syms.txt
R=$(grep -E 'real_|nat_|sub_00|realSlow|RealEnv|ps2Rl|PS2Runtime::' ${EPERF_OUT:-/root/eperf_out}/out_$V/syms.txt | awk '{a=strtonum("0x"$1); e=a+strtonum("0x"$2); if(!m||a<m)m=a; if(e>M)M=e} END{printf "0x%x..0x%x", m, M}')
qemu-aarch64 -d in_asm,exec,nochain -dfilter $R -D $L ${EPERF_OUT:-/root/eperf_out}/out_$V/bench 1 $2 "$C/c17.bin" "$C/c18.bin" > /dev/null
aarch64-linux-gnu-objdump -d --no-show-raw-insn ${EPERF_OUT:-/root/eperf_out}/out_$V/bench > /tmp/eperf_$V.dis
python3 -I $B/dyn.py $L ${EPERF_OUT:-/root/eperf_out}/out_$V/syms.txt /tmp/eperf_$V.dis
rm -f $L /tmp/eperf_$V.dis
