"""gow2-gpu14: GSWorker idle gaps from a PS2X_GS_WORKER_TRACE log ([gsw-trace] <host us> <what> <bytes>).
Per gap (job-done -> next job-start): length, what the EE did in it (kicks: the first kick's delay after the gap
start, i.e. how long the worker had nothing queued; queue wake latency = job-start - kick), gs-irq (FINISH) inside.
usage: python -I trace_gaps.py <log.txt>"""
import re, sys
ev = []
for l in open(sys.argv[1], errors='replace'):
    m = re.match(r'\[gsw-trace\] (\d+) (\S+) (\d+)', l)
    if m: ev.append((int(m.group(1)), m.group(2), int(m.group(3))))
ev.sort()
t0, t1 = ev[0][0], ev[-1][0]
busy = 0; gaps = []; start = None; last_done = None; pend = []; irq = []
kicks = 0
for t, w, b in ev:
    if w == 'job-start':
        if last_done is not None:
            gaps.append((last_done, t, list(pend), list(irq)))
        start = t; pend.clear(); irq.clear()
    elif w == 'job-done':
        if start is not None: busy += t - start
        last_done = t; pend.clear(); irq.clear()
    elif w == 'kick':
        kicks += 1; pend.append(t)
    elif w == 'gs-irq':
        irq.append(t)
span = t1 - t0
idle = sum(e - s for s, e, _, _ in gaps)
print(f"span {span/1e3:.1f} ms busy {busy/1e3:.1f} idle(gaps) {idle/1e3:.1f} jobs {len(gaps)+1} kicks {kicks}")
nokick = sum(e - s for s, e, k, _ in gaps if not k)
wake = [e - k[0] for s, e, k, _ in gaps if k]
print(f"gaps: {len(gaps)}; gap time with no kick before the gap end (EE had queued nothing): ")
big = sorted(gaps, key=lambda g: g[0] - g[1])[:15]
hist = {}
for s, e, k, q in gaps:
    d = e - s
    key = '<20us' if d < 20 else '<100us' if d < 100 else '<500us' if d < 500 else '<2ms' if d < 2000 else '>=2ms'
    hist.setdefault(key, [0, 0]); hist[key][0] += 1; hist[key][1] += d
for k in ['<20us', '<100us', '<500us', '<2ms', '>=2ms']:
    if k in hist: print(f"  {k:7s} n={hist[k][0]:5d} total {hist[k][1]/1e3:8.1f} ms")
print("largest gaps: start(ms from t0) len(us) first-kick-after-gap-start(us) kick->start(us) irq-in-gap(us after start)")
for s, e, k, q in big:
    print(f"  {(s-t0)/1e3:9.2f} {e-s:6d} {k[0]-s if k else -1:6d} {e-k[0] if k else -1:6d} {[x-s for x in q][:3]}")
