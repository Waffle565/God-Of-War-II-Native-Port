# gow2-nat8: perf profile of pkbench on one recording (typed kernels mask $1)
P=/usr/lib/linux-tools/6.18.54.1-microsoft-standard-WSL2/bin/perf
cd '/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
GOW_VU1PKT_TV=$1 $P record -q -o /tmp/perf_$1.data /root/vu1h/pkbench_pkx ${2:-vif_g1}.vifr 6000 20 >/dev/null 2>&1
$P report -q -i /tmp/perf_$1.data --no-children --sort symbol 2>/dev/null | head -${3:-14} | cut -c1-150
