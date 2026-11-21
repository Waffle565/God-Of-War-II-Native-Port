# gpu-k33: per-kind worker time from [vu1-kind] lines (GOW_VU1PKT_KINDTIME=1). usage: kindtime.py run.log [kind ...]
# prints per kind the mean over the 10 s lines where that kind ran >= MINRUNS runs: runs, run ms, kind ms, kick MB, and all kinds' run ms
import re, sys
log = sys.argv[1]; kinds = sys.argv[2:] or ['33', '7', '6']
MIN = 5000
acc = {k: [] for k in kinds}; tot = []
for line in open(log, errors='replace'):
    if not line.startswith('[vu1-kind]'):
        continue
    m = re.search(r'run ms ([0-9.]+)', line)
    for k in kinds:
        mm = re.search(r' k%s runs (\d+) run ([0-9.]+) vif [0-9.]+ kick ([0-9.]+)MB cls [0-9.]+ kind ([0-9.]+)' % k, line)
        if mm and int(mm.group(1)) >= MIN:
            acc[k].append((int(mm.group(1)), float(mm.group(2)), float(mm.group(4)), float(mm.group(3)), float(m.group(1))))
for k in kinds:
    a = acc[k]
    if not a:
        print('k%s: none' % k); continue
    n = len(a)
    print('k%s: %d lines, runs %.0f, run %.1f ms, kind %.1f ms, kick %.1f MB, all kinds run %.0f ms / 10 s' % (k, n, *[sum(x[i] for x in a) / n for i in (0, 1, 2, 3, 4)]))
