"""gpu-sh6: per worker gap (job-done -> next job-start): stage lag (job-done -> first gs-irq), EE lead sleeps after the
FINISH (pace-sleep that ended after the gs-irq: slept from end - asked), rest (EE code). usage: python -I gapsplit.py <log>"""
import re, sys
ev = []
for l in open(sys.argv[1], errors='replace'):
    m = re.search(r'\[gsw-trace\] (\d+) (\S+) (\S+)', l)
    if m: ev.append((int(m.group(1)), m.group(2), m.group(3)))
ev.sort(key=lambda e: e[0])
gaps = []; done = None; cur = None; jb = 0
for t, w, v in ev:
    if w == 'job-done': done = t; cur = []; jb = int(v)
    elif w == 'job-start':
        if done is not None: gaps.append((done, t, cur, jb))
        done = None
    elif done is not None: cur.append((t, w, v))
for name, sel in (('after main chain', lambda b: b > 1000), ('after small chain', lambda b: b <= 1000)):
    G = [g for g in gaps if sel(g[3])]
    if not G: continue
    lag = []; lead = []; tot = []
    for s, e, c, b in G:
        irq = next((t for t, w, v in c if w == 'gs-irq'), None)
        if irq is None: continue
        lag.append(irq - s); tot.append(e - s)
        sl = 0
        for t, w, v in c:
            if w in ('pace-sleep', 'pace-woken') and t > irq + 5:
                sl += min(int(v), t - irq)
        lead.append(sl)
    n = len(tot)
    if n:
        print(f"{name}: n={n} gap {sum(tot)/n:6.0f} us = stage lag (job-done -> FINISH) {sum(lag)/n:6.0f} + EE pacing sleeps after FINISH {sum(lead)/n:6.0f} + rest {(sum(tot)-sum(lag)-sum(lead))/n:6.0f}")
span = (ev[-1][0] - ev[0][0]) / 1e6
print(f"span {span:.2f} s; idle {sum(e - s for s, e, c, b in gaps)/1e3/span:.1f} ms/s")
