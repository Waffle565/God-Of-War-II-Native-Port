#!/usr/bin/env python3
"""gow2-nat32: two-executor schedule of a recorded run sequence (partest PAR_TRACE output).
The worker W parses every gap in order (cost P per run) and runs a run itself or hands it to the helper H (cost x M).
A run may start only after every earlier run it conflicts with has finished; the gap k (parsed on W) waits for the earlier
runs whose footprint it writes. Conflict models: precise (gap write / live RAW / WAR bits, an oracle bound), conservative
(gap write or any footprint overlap). Policy: an eligible run goes to H when H is idle by the time the run could start, else W runs it.
usage: python -I parsim.py <trace> [P_frac=0.18] [M=1.3] [Hcap=1.0]"""
import os, sys
SELF = os.environ.get('SELFUNPACK') == '1'
SCAN = float(os.environ.get('SCAN', '0.3'))

def load(p):
    rs = []
    for ln in open(p):
        f = ln.split()
        rs.append((int(f[1]), float(f[4]), [int(x) for x in f[6:9]]))
    return rs

def sim(rs, model, pfrac, m, hcap, dmax=3):
    el = [r for r in rs if r[0] >= 0 and r[1] > 0]
    avg = sum(r[1] for r in el) / len(el)
    P = pfrac * avg
    serial = sum((r[1] if r[1] > 0 else avg) + P for r in rs)
    tw = th = 0.0  # executor free times
    hbusy = 0.0
    end = []       # finish time per run
    where = []
    for k, (kind, ns, bits) in enumerate(rs):
        c = ns if ns > 0 else avg
        deps = []
        gapdeps = []
        for d in range(1, dmax + 1):
            if k - d < 0:
                break
            b = bits[d - 1]
            conf = (b & 7) if model == 'precise' else (b & 9)
            if kind < 0:  # not eligible: conflicts with everything pending
                conf = 1
            if conf:
                deps.append(k - d)
            if b & 1 or kind < 0:
                gapdeps.append(k - d)
        # parse gap k on W (after the conflicting runs it writes into)
        tw = max([tw] + [end[j] for j in gapdeps if where[j] == 'H'])
        dep_end = max([0.0] + [end[j] for j in deps])
        fw = max(tw + P, dep_end) + c
        # SELFUNPACK: a run handed to H has its gap unpacked there (W only scans the commands: SCAN x P)
        hp = P if SELF else 0.0
        fh = max(tw + (SCAN * P if SELF else P), th, dep_end) + hp + c * m
        useh = kind >= 0 and th <= max(tw, dep_end) and (hbusy + c * m + hp) <= hcap * max(fw, 1.0)
        if useh:
            tw += SCAN * P if SELF else P
            th = fh
            hbusy += c * m + hp
            end.append(fh)
            where.append('H')
        else:
            tw = fw
            end.append(fw)
            where.append('W')
    span = max(tw, th)
    return serial, span, where.count('H'), hbusy

if __name__ == '__main__':
    rs = load(sys.argv[1])
    pf = float(sys.argv[2]) if len(sys.argv) > 2 else 0.18
    m = float(sys.argv[3]) if len(sys.argv) > 3 else 1.3
    hc = float(sys.argv[4]) if len(sys.argv) > 4 else 1.0
    for model in ('precise', 'conservative'):
        s, sp, nh, hb = sim(rs, model, pf, m, hc)
        print(f"{model:12s} serial {s/1e6:8.2f} ms  2 executors {sp/1e6:8.2f} ms  ({100*(1-sp/s):5.1f} % less)  H runs {nh}/{len(rs)}  H busy {100*hb/sp:5.1f} %")
