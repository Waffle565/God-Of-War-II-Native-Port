#!/usr/bin/env python3
"""gow2-gpu12: GSWorker sampler samples (GOW_PC_SAMPLE) by pipeline stage.
usage: stages.py <pcs.gz> <syms.gz (nm -C --defined-only -n)> <lo_ms> <hi_ms> <frames> [--sym N] [--lr]
frames: frames in the window (fps * seconds); prints ms/f and % of all samples per stage, then the top symbols of each.
--lr: memmove / memset samples (GOW_PC_SAMPLE_LR) split by their caller (the 'c 7f <lr> <ra>' records)."""
import sys, gzip, bisect, collections, re

STAGES = [  # (stage, regex on the demangled name); first match wins
    ('wait', r'^(svcWaitProcessWideKeyAtomic|svcArbitrateLock|svcArbitrateUnlock|svcSignalProcessWideKey|svcWaitSynchronization|svcSleepThread)|vu1AsyncWait|__aarch64_read_tp|condition_variable|mutex'),
    ('vif walk / parse', r'vu1pktGameWalk|processVIF1Data|vif1RecFlush|vu1pkt::walk|VIF1Interpreter|vif1Chain|chainSeg|processVIF1|Vif1'),
    ('unpack', r'unpackFastT|unpackInto|pktVec|unpackLinear'),
    ('output (kick copy, GIF / GS stage push)', r'^(memmove|memcpy)$|kickHeader|ps2_gs_stage::|nrun::kick|gifDirect|submitGifPacket|_M_range_insert|_M_default_append|^memset$|PS2Memory::gif'),
    ('classify / per-run glue', r'vu1pktGameRun|runKind|canonicalGen|codeInfoFor|isProgram|loopKind|classify|kindOf|carryBeginRun|carryEndRun|VtxView::bind|callbackLoop|runFamily|runPartTyped|nrun::Undo|trackGen|RangeMemo|nrun::tls|n30Switches|hdrIndex'),
    ('set-up (per run / per tag)', r'tset::tagT$|tset::pathA$|tset::pro$|proChecked|p1120CheckedA|OnA<.*>::setup|tagCheckedA|pathAChecked|namedCheckedA|::setup$|proA'),
    ('per-vertex kernels', r'tv::tagT<|clipTagsT|tpart::run|d3::vertices|tclip::|windTag|unlit11Tag|outTag|tagX<|maddExact|divv|nlit::|Skin28::|loopA<|rcpv|vu1n::'),
    ('runUnlit<K> bodies (inlined set-up / loops / kick)', r'runUnlit<'),
]
RX = [(n, re.compile(r)) for n, r in STAGES]


def stage(name):
    head = name.split('(')[0] if not name.startswith('bool ') and not name.startswith('void ') else name.split('(', 1)[0]
    for n, r in RX:
        if r.search(head):
            return n
    return 'other'


def main(a):
    pcs, sp, lo, hi, fr = a[1], a[2], int(a[3]), int(a[4]), float(a[5])
    nsym = int(a[a.index('--sym') + 1]) if '--sym' in a else 8
    s = []
    for l in gzip.open(sp, 'rt', errors='replace'):
        q = l.rstrip('\n').split(' ', 2)
        if len(q) == 3 and q[1] in 'tTwW':
            s.append((int(q[0], 16), q[2]))
    s.sort()
    ad = [x[0] for x in s]

    def sym(addr):
        i = bisect.bisect_right(ad, addr) - 1
        return s[i][1] if i >= 0 else '?'
    h = collections.Counter(); lr = collections.Counter(); svc = collections.Counter()
    use = False; win = 0; tot = 0
    for l in gzip.open(pcs, 'rt'):
        p = l.split()
        if not p:
            continue
        if p[0] == 'w':
            use = lo <= int(p[1]) <= hi; win += use; continue
        if not use:
            continue
        if p[0] == 'c':
            n = int(p[4]) if len(p) > 4 else 1
            if p[1] == '7f':
                lr[(sym(int(p[2], 16)), sym(int(p[3], 16)))] += n
            else:
                svc[(p[1], sym(int(p[2], 16)), sym(int(p[3], 16)))] += n
            continue
        n = int(p[1]); h[sym(int(p[0], 16))] += n; tot += n
    ms = win * 5000.0 / tot / fr
    st = collections.Counter(); per = collections.defaultdict(collections.Counter)
    for k, v in h.items():
        g = stage(k); st[g] += v; per[g][k] += v
    print('samples %d windows %d (%.0f s) frames %.0f: %.2f ms/f sampled' % (tot, win, win * 5, fr, tot * ms))
    print('| stage | ms/f | % of thread | % of busy |')
    print('|---|---|---|---|')
    busy = tot - st['wait']
    for g, v in st.most_common():
        print('| %s | %.2f | %.1f | %s |' % (g, v * ms, 100.0 * v / tot, '-' if g == 'wait' else '%.1f' % (100.0 * v / busy)))
    for g, _ in st.most_common():
        print('\n## %s' % g)
        for k, v in per[g].most_common(nsym):
            print('  %6.3f ms/f %5.2f%% %s' % (v * ms, 100.0 * v / tot, k[:110]))
    if '--lr' in a and lr:
        t = sum(lr.values())
        print('\n## memmove / LR-range samples by caller (lr, next return address): %d records' % t)
        for (x, y), v in lr.most_common(14):
            print('  %5.1f%% %s  <-  %s' % (100.0 * v / t, x[:70], y[:70]))
    if svc:
        t = sum(svc.values())
        print('\n## system calls by caller (svc, ra0, ra1): %d records' % t)
        for (c, x, y), v in svc.most_common(10):
            print('  %5.1f%% svc %s %s  <-  %s' % (100.0 * v / t, c, x[:60], y[:60]))


if __name__ == '__main__':
    main(sys.argv)
