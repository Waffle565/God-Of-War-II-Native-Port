"""perf-gpuvs: GPU split of a GS chain bench run from its [gs-dk-gpu*] lines (port/gpuvs/<run>.dk, sess_gpuvs.sh).
Windows (5 s each) of the replay (draws / present >= MINDPP: the title screen around it has ~200; the cold pass is in the
first one); per present (ms/f): busy, draw, shuffle,
vsdiag (the GOW_DK_VSDIAG repeats, also inside busy); tables: normal draw time by vertex stage ([gs-dk-gpu-vs]),
vertex-only time by vertex stage ([gs-dk-gpu-vsonly], with vertex invocations), draw time by fragment stage
([gs-dk-gpu-fs], m = part behind a mesh vertex stage). Stage names from the deko3d table log (port/slotubo/dkgen.log).
usage: python -I port/gpuvs/dksum.py g01_B g02_V ..."""
import os
import re
import sys

H = os.path.dirname(os.path.abspath(__file__))
MINDPP = 350
NAMES = {}
for ln in open(os.path.join(H, '..', 'slotubo', 'dkgen.log'), encoding='utf-8', errors='replace'):
    m = re.match(r'(rz|vert) ([0-9a-f]{16}) (.*)', ln)
    if m:
        name = m.group(3)
        fam = re.search(r'mesh (.*)$', name) if m.group(1) == 'vert' else re.match(r'(family [^:]*):', name)
        if fam or m.group(2)[8:] not in NAMES:
            NAMES[m.group(2)[8:]] = fam.group(1) if fam else name.split(' KB')[0] + ' KB'


def kv(ln):
    return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', ln)}


def pairs(ln, tag):
    return {k: (float(a), float(b)) for k, a, b in re.findall(r'([0-9a-f]{8})=([\d.]+)/([\d.]+)M' + tag, ln)}


def load(name):
    wins, cur = [], None
    for ln in open(os.path.join(H, name + '.dk'), encoding='utf-8', errors='replace'):
        if ln.startswith('[gs-dk] draws='):
            cur = {'pres': kv(ln).get('presents', 0), 'draws': kv(ln).get('draws', 0)}
            wins.append(cur)
        elif cur is None:
            continue
        elif ln.startswith('[gs-dk-gpu] busy'):
            cur['gpu'] = kv(ln)
        elif ln.startswith('[gs-dk-gpu-vs]'):
            cur['vs'] = pairs(ln, '')
        elif ln.startswith('[gs-dk-gpu-vsonly]'):
            cur['vso'] = pairs(ln, 'v')
            m = re.search(r'total=([\d.]+)/([\d.]+)Mv', ln)
            cur['vsotot'] = (float(m.group(1)), float(m.group(2))) if m else (0.0, 0.0)
        elif ln.startswith('[gs-dk-gpu-fs]'):
            cur['fs'] = {k: (float(a), float(b), float(c)) for k, a, b, c in
                         re.findall(r'([0-9a-f]{8})=([\d.]+)/([\d.]+)M/m([\d.]+)', ln)}
    sel = [w for w in wins if w['pres'] > 0 and w['draws'] / w['pres'] >= MINDPP and 'gpu' in w]
    return sel


def table(sel, key, pres, width=3, top=10):
    tot = {}
    for w in sel:
        for k, v in w.get(key, {}).items():
            a = tot.setdefault(k, [0.0] * len(v))
            for i, x in enumerate(v):
                a[i] += x
    rows = sorted(tot.items(), key=lambda x: -x[1][0])[:top]
    return [(k, NAMES.get(k, '?'), [x / pres for x in v]) for k, v in rows]


def main():
    for name in sys.argv[1:]:
        sel = load(name)
        if not sel:
            print(name, 'no windows')
            continue
        pres = sum(w['pres'] for w in sel)
        g = {k: sum(w['gpu'].get(k, 0) for w in sel) / pres for k in ('busy_ms', 'draw', 'shuffle', 'clear', 'present', 'scale', 'vsdiag')}
        print('%s: %d windows, %d presents, draws/pres %.1f | ms/pres busy %.3f draw %.3f shuffle %.3f clear %.3f present %.3f scale %.3f vsdiag %.3f' % (
            name, len(sel), pres, sum(w['draws'] for w in sel) / pres, g['busy_ms'], g['draw'], g['shuffle'], g['clear'], g['present'], g['scale'], g['vsdiag']))
        if any('vso' in w for w in sel):
            t = sum(w['vsotot'][0] for w in sel) / pres
            v = sum(w['vsotot'][1] for w in sel) / pres
            print('  vertex-only total %.3f ms/pres, %.1f K vertices/pres, %.1f ns/vertex' % (t, v * 1e3, t * 1e6 / max(v * 1e6, 1)))
            for k, n, (ms, mv) in table(sel, 'vso', pres):
                print('   vso %s %-22s %.3f ms  %.1f Kv  %.1f ns/v' % (k, n[:22], ms, mv * 1e3, ms * 1e6 / max(mv * 1e6, 1)))
        for k, n, (ms, mf) in table(sel, 'vs', pres):
            print('   vs  %s %-22s %.3f ms  %.3f Mfrag' % (k, n[:22], ms, mf))
        for k, n, (ms, mf, mm) in table(sel, 'fs', pres, top=12):
            print('   fs  %s %-22s %.3f ms  %.3f Mfrag  mesh %.3f  %.2f ns/frag' % (k, n[:22], ms, mf, mm, ms * 1e6 / max(mf * 1e6, 1)))


if __name__ == '__main__':
    main()
