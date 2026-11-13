P=/usr/lib/linux-tools/6.18.54.1-microsoft-standard-WSL2/bin/perf
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'; B=/root/vu1h/${1:-pkbench_pkx24base}
f=${2:-vif_f1}
$B "$R/$f.vifr" 6000 5 2>&1 | tail -4
$P record -q -e cycles:u -o /root/vu1h/n24_perf.data $B "$R/$f.vifr" 6000 5 >/dev/null 2>&1
$P report -q -i /root/vu1h/n24_perf.data --no-children --sort sym 2>/dev/null | head -${3:-40} | cut -c1-160
rm -f /root/vu1h/n24_perf.data
