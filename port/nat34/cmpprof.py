#!/usr/bin/env python3
"""gow2-nat30: two GSWorker sampler runs side by side, per symbol in ns per VU1 run (samples x 1 ms / runs in the
window; runs from the log's [gsw-split] lines via profsum's runs/f x frames). usage:
python -I cmpprof.py <runA dir> <symsA.gz> <runB dir> <symsB.gz> <seg: gameplay|fight> [N=30]"""
import bisect, collections, gzip, re, subprocess, sys

def syms(p):
    a = []
    for l in gzip.open(p, 'rt', errors='replace'):
        q = l.rstrip('\n').split(' ', 2)
        if len(q) == 3 and q[1] in 'tTwW':
            a.append((int(q[0], 16), q[2]))
    a.sort()
    return a

def prof(d, sp, lo, hi):
    s = syms(sp); ad = [x[0] for x in s]
    h = collections.Counter(); use = False; per = 1.0
    for l in gzip.open(d + '/pcs_GSWorker.txt.gz', 'rt'):
        p = l.split()
        if not p: continue
        if p[0] == 'w': use = lo <= int(p[1]) <= hi; continue
        if use and p[0] != 'c':
            i = bisect.bisect_right(ad, int(p[0], 16)) - 1
            name = s[i][1] if i >= 0 else '?'
            name = re.sub(r'\(.*', '', name)[:90]
            h[name] += int(p[1])
    return h

def runs(d, seg):
    out = subprocess.run([sys.executable, '-I', sys.argv[0].replace('cmpprof.py', '../../tools/switch/profsum.py'), d + '/log.txt'],
                         capture_output=True, text=True).stdout
    m = re.search(r'## ' + seg + r' t=(\d+)-(\d+)s.*?fps avg ([0-9.]+).*?runs/f (\d+)', out, re.S)
    t0, t1, fps, rf = int(m.group(1)), int(m.group(2)), float(m.group(3)), int(m.group(4))
    return t0 * 1000, t1 * 1000, fps * (t1 - t0) * rf, fps, rf

a, sa, b, sb, seg = sys.argv[1:6]
N = int(sys.argv[6]) if len(sys.argv) > 6 else 30
lo, hi, ra, fa, rfa = runs(a, seg)
_, _, rb, fb, rfb = runs(b, seg)
ha, hb = prof(a, sa, lo, hi), prof(b, sb, lo, hi)
# sampler 1000 Hz: one sample = 1 ms of the thread's time
print(f'# {seg}: A {a} fps {fa} runs/f {rfa}; B {b} fps {fb} runs/f {rfb}; ns per run')
ta = sum(v for k, v in ha.items() if not k.startswith('svc')); tb = sum(v for k, v in hb.items() if not k.startswith('svc'))
print(f'busy (non-svc) A {ta * 1e6 / ra:8.1f}  B {tb * 1e6 / rb:8.1f}')
keys = sorted(set(ha) | set(hb), key=lambda k: -(ha[k] + hb[k]))[:N]
for k in keys:
    x, y = ha[k] * 1e6 / ra, hb[k] * 1e6 / rb
    print(f'{x:8.1f} {y:8.1f} {y - x:+8.1f}  {k}')
