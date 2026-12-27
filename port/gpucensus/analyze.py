"""gow2-census: summary of one census run (port/gpucensus/census.py): per pass, per full frame (the capture's frames):
fragments by kind, draws that changed no pixel (by the state rule that would let a draw-time test skip them), texture
barriers by class (own-pixel reads vs texture reads of the target vs shuffles), target changes, fragments under
variant keys the Switch has no specialised shader for (switch/dk_variant_keys.txt), shuffle areas.
usage: python -I port/gpucensus/analyze.py <run dir> [pass, default: last]"""
import collections, csv, os, re, sys

KIND = {0: 'draw', 1: 'shuffle', 2: 'clut', 3: 'clear', 4: 'present'}
B_TEX, B_IDX, B_RTSRC, B_REINT, B_ZSRC, B_DATE, B_SWB, B_ZAL, B_RUN, B_FAIL = [1 << i for i in range(10)]
B_MESH = 1 << 13
MESH_BIT, STORE_BIT = 1 << 30, 1 << 29
NS307 = {'mesh': 5.18, 'plain': 3.74, 'shuffle': 2.55, 'uber': 3.09, 'run': 10.9}  # ns / fragment at 307.2 (perf doc r07)


def keys_switch(root):
    p = os.path.join(root, 'ext', 'PS2Recomp-census', 'switch', 'dk_variant_keys.txt')
    return {int(m.group(1), 16) for m in (re.fullmatch(r"(?:key=)?([0-9a-f]{6})", l.strip()) for l in open(p)) if m}


def main(d, want=None):
    root = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
    log = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read()
    m = re.search(r'\[gsw-rep\] loaded .* presents=(\d+) full=(\d+)', log)
    presents, full = int(m.group(1)), int(m.group(2))
    imgs = {int(f): h for f, h in re.findall(r'\[gpu-census-img\] frame (\d+) \S+ hash (\w+)', log)}
    rows = list(csv.DictReader(open(os.path.join(d, 'gpu_census.csv'))))
    nframes = 1 + max(int(r['frame']) for r in rows)
    passes = nframes // presents
    p = passes - 1 if want is None else want
    lo, hi = p * presents, (p + 1) * presents
    print('run %s: presents/pass %d full %d census frames %d -> passes %d; pass %d = frames %d..%d' % (
        os.path.basename(d), presents, full, nframes, passes, p + 1, lo, hi - 1))
    # image identity across passes (the replay's own determinism)
    for q in range(passes):
        same = sum(1 for i in range(presents) if imgs.get(q * presents + i) == imgs.get(p * presents + i))
        print('  pass %d images equal to pass %d: %d / %d' % (q + 1, p + 1, same, presents))
    R = [r for r in rows if lo <= int(r['frame']) < hi]
    F = float(full)
    sw = keys_switch(root)
    agg = collections.Counter()
    nop = collections.Counter()
    nopf = collections.Counter()
    bar = collections.Counter()
    barf = collections.Counter()
    unk = collections.Counter()
    for r in R:
        kind = int(r['kind'], 16)
        cls = KIND.get((kind >> 16) & 7, '?') if kind != 0xFFFFFFFF else 'nospan'
        key = int(r['key'], 16)
        frags = int(r['frags'])
        mesh = key != 0xFFFFFFFF and (key & MESH_BIT) != 0
        sub = cls
        if cls == 'draw':
            sub = 'mesh' if mesh else 'plain'
            if kind & B_RUN:
                sub += '+run'
        agg[('frags', sub)] += frags
        agg[('draws', sub)] += 1
        agg[('samples', sub)] += int(r['samples'])
        # texture barriers before this draw, by what the draw reads of its target
        tb = int(r['tbar'])
        if tb:
            if cls == 'shuffle':
                b = 'shuffle-own-target'
            elif kind & (B_RTSRC | B_REINT | B_ZSRC):
                b = 'texself'
            elif kind & (B_DATE | B_SWB | B_ZAL):
                b = 'own-pixel'
            else:
                b = 'other(%s)' % cls
            bar[b] += tb
            barf[b] += frags
        agg[('fbochg', '')] += int(r['fbochg'])
        agg[('mbar', '')] += int(r['mbar'])
        if cls == 'draw' and key != 0xFFFFFFFF and (key & 0x3FFFFF) not in sw:
            unk[key & 0x3FFFFF] += frags
        # changed nothing
        dcol, dz = int(r['dcol']), int(r['dz'])
        if dcol < 0:
            agg[('nocompare', cls)] += 1
            continue
        if dcol == 0 and dz == 0:
            cm, dm = int(r['cmask']), int(r['dmask'])
            st = r['stest'] == '1' and int(r['swmask'], 16) != 0
            store = mesh and (key & STORE_BIT) != 0
            if store:
                why = 'store-stage(vertex writes storage)'
            elif st:
                why = 'stencil-write'
            elif r['call'] == '5':
                why = 'clear-same-values'
            elif cm == 0 and (dm == 0 or r['dtest'] == '0'):
                why = 'static:masks-off'
            elif r['dtest'] == '1' and int(r['dfunc'], 16) == 0x200:
                why = 'static:depth-never'
            elif r['blend'] == '1' and int(r['bsrc'], 16) == 0 and int(r['bdst'], 16) == 1 and (dm == 0 or r['dtest'] == '0'):
                why = 'static:blend-keeps-dest'
            elif int(r['samples']) == 0:
                why = 'dynamic:no-sample-passed'
            else:
                why = 'dynamic:same-values'
            nop[(cls if cls != 'draw' else ('mesh' if mesh else 'plain'), why)] += 1
            nopf[(cls if cls != 'draw' else ('mesh' if mesh else 'plain'), why)] += frags
    tot = sum(v for (a, _), v in agg.items() if a == 'frags')
    print('  per full frame: fragments %.0f (%.1f per 640x448 pixel), draws %.0f, fbo changes %.0f, mem barriers %.0f' % (
        tot / F, tot / F / (640 * 448), sum(v for (a, _), v in agg.items() if a == 'draws') / F, agg[('fbochg', '')] / F,
        agg[('mbar', '')] / F))
    for (a, s), v in sorted(agg.items()):
        if a == 'frags':
            print('    %-12s draws %7.1f frags %9.0f samples %9.0f' % (s, agg[('draws', s)] / F, v / F, agg[('samples', s)] / F))
    print('  no-compare draws per frame: %s' % {k[1]: round(v / F, 1) for k, v in agg.items() if k[0] == 'nocompare'})
    print('  draws that changed no pixel (per frame: draws, fragments):')
    for k in sorted(nop):
        print('    %-8s %-40s %7.1f %9.0f' % (k[0], k[1], nop[k] / F, nopf[k] / F))
    print('  texture barriers per frame (class: barriers, fragments of the draws right after them):')
    for k in sorted(bar):
        print('    %-24s %7.1f %9.0f' % (k, bar[k] / F, barf[k] / F))
    print('  fragments per frame under keys without a Switch variant: %.0f (%d keys)' % (sum(unk.values()) / F, len(unk)))
    for k, v in unk.most_common(12):
        print('    %06x %9.0f' % (k, v / F))


if __name__ == '__main__':
    main(sys.argv[1], int(sys.argv[2]) - 1 if len(sys.argv) > 2 else None)
