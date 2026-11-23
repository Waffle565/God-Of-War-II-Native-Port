"""gpu-sh6: the worker's idle gaps from a PS2X_GS_WORKER_TRACE log, with what the GS stage and the EE did in them.
Events: job-start / job-done / kick (worker, EE), stage-drained (GS stage ran empty), gs-irq (stage saw CSR
SIGNAL/FINISH after a packet), pace-sleep / pace-woken <asked us> (EE pacing sleep: slept to its deadline / woken by
an event), enter / leave 0x<pc> (EE: 0x186E08 WaitForDMAComplete, 0x18ADD0 FINISH wait, 0x25EDE0, 0x186D38 VSync
wait, 0x186C48).  usage: python -I trace_frame.py <log> [timeline_ms]"""
import re, sys
ev = []
for l in open(sys.argv[1], errors='replace'):
    m = re.search(r'\[gsw-trace\] (\d+) (\S+) (\S+)', l)
    if m: ev.append((int(m.group(1)), m.group(2), m.group(3)))
ev.sort(key=lambda e: e[0])
t0 = ev[0][0]
tl = float(sys.argv[2]) if len(sys.argv) > 2 else 0
if tl:
    mid = ev[len(ev)//2][0]; last = None
    for t, w, v in ev:
        if mid <= t < mid + tl*1000:
            if w == 'gs-irq' and last == 'gs-irq': continue
            last = w; print(f"{(t-mid)/1000:8.3f} {w:12s} {v}")
gaps = []; cur = None; done = None
for t, w, v in ev:
    if w == 'job-done': done = t; cur = []
    elif w == 'job-start':
        if done is not None: gaps.append((done, t, cur))
        done = None; cur = None
    elif cur is not None: cur.append((t, w, v))
span = (ev[-1][0] - t0) / 1e3
big = [g for g in gaps if g[1] - g[0] >= 300]
print(f"span {span:.0f} ms, gaps {len(gaps)}, idle {sum(e-s for s,e,_ in gaps)/1e3:.1f} ms; gaps >= 300 us: {len(big)}, {sum(e-s for s,e,_ in big)/1e3:.1f} ms")
keys = ['stage-drained', 'gs-irq', 'leave 0x18ADD0', 'enter 0x25EDE0', 'leave 0x25EDE0', 'leave 0x186E08', 'enter 0x186D38', 'leave 0x186D38', 'kick']
acc = {k: [] for k in keys}; sl = []; sln = []
for s, e, c in big:
    seen = set(); slept = 0; n = 0
    for t, w, v in c:
        k = w if w in ('stage-drained', 'gs-irq', 'kick') else f"{w} {v}"
        if k in acc and k not in seen: seen.add(k); acc[k].append(t - s)
        if w.startswith('pace-'): slept += int(v); n += 1
    sl.append(slept); sln.append(n)
    print(f"gap {(s-t0)/1e3:9.2f} ms len {(e-s):5d} us: " + ' '.join(f"{(w if w in ('stage-drained','gs-irq','kick','pace-sleep','pace-woken') else w+v[-5:])}@{t-s}" + (f"({v})" if w.startswith('pace') else '') for t, w, v in c if not (w=='gs-irq')) [:400])
n = max(1, len(big))
print("mean offsets from the gap start (us; n = gaps with the event):")
for k in keys:
    a = acc[k]
    if a: print(f"  {k:16s} n={len(a):3d} mean {sum(a)/len(a):7.0f} min {min(a):6d} max {max(a):6d}")
print(f"  pacing sleeps per gap {sum(sln)/n:.1f}, asked {sum(sl)/n:.0f} us per gap; mean gap {sum(e-s for s,e,_ in big)/n:.0f} us")
