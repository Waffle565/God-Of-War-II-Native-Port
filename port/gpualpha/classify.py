"""perf-gpualpha step 1: classify the alpha-tested batches drawn as two draws (pass draw + AFAIL fail draw) in a GPU
census run (port/gpucensus/census.py, gpu_census.csv), last pass, per frame of the capture.
usage: python -I port/gpualpha/classify.py <census run dir> [pass]"""
import collections, csv, os, re, sys

B_FAIL, B_RUN, B_MESH = 1 << 9, 1 << 8, 1 << 13
AF = {0: 'KEEP', 1: 'FB_ONLY', 2: 'ZB_ONLY', 3: 'RGB_ONLY'}
AT = ['NEVER', 'ALWAYS', 'LESS', 'LEQUAL', 'EQUAL', 'GEQUAL', 'GREATER', 'NOTEQUAL']


def main(d, want=None):
    log = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read()
    m = re.search(r'\[gsw-rep\] loaded .* presents=(\d+) full=(\d+)', log)
    presents, full = int(m.group(1)), int(m.group(2))
    rows = list(csv.DictReader(open(os.path.join(d, 'gpu_census.csv'))))
    nframes = 1 + max(int(r['frame']) for r in rows)
    passes = nframes // presents
    p = passes - 1 if want is None else want
    lo, hi = p * presents, (p + 1) * presents
    R = [r for r in rows if lo <= int(r['frame']) < hi and r['kind'] != 'ffffffff' and ((int(r['kind'], 16) >> 16) & 7) == 0]
    F = float(full)
    # batches: draws sharing the GS state's batch span (gsmisc noted per batch); group consecutive draws by span
    bySpan = collections.OrderedDict()
    for r in R:
        bySpan.setdefault((r['frame'], r['span']), []).append(r)
    cls = collections.defaultdict(lambda: collections.Counter())
    for (fr, sp), ds in bySpan.items():
        fails = [r for r in ds if int(r['kind'], 16) & B_FAIL]
        if not fails:
            continue
        t = int(fails[0]['gstest'], 16)
        misc = int(fails[0]['gsmisc'], 16)
        ate, atst, aref, afail = t & 1, (t >> 1) & 7, (t >> 4) & 0xFF, (t >> 12) & 3
        date = (t >> 14) & 1
        ztst = (t >> 17) & 3
        zmsk = misc & 1
        abe = (misc >> 10) & 1
        tcc, tme = (misc >> 9) & 1, (misc >> 14) & 1
        fbm = int(fails[0]['gsfbmsk'], 16)
        alpha = int(fails[0]['gsalpha'], 16)
        mesh = any(int(r['kind'], 16) & B_MESH for r in ds)
        run = any(int(r['kind'], 16) & B_RUN for r in ds)
        passd = [r for r in ds if not (int(r['kind'], 16) & B_FAIL)]
        fcm = fails[0]['cmask']
        k = ('mesh' if mesh else 'plain') + ('+run' if run else ''), AF[afail], AT[atst], aref, 'ZMSK%d' % zmsk, \
            'ztst%d' % ztst, 'fbmsk%08x' % fbm, 'abe%d' % abe, 'alpha%010x' % alpha if abe else '-', 'date%d' % date, \
            'tme%d tcc%d' % (tme, tcc), 'failcm%s dm%s' % (fcm, fails[0]['dmask'])
        c = cls[k]
        c['batches'] += 1
        c['pdraws'] += len(passd)
        c['fdraws'] += len(fails)
        c['pfrags'] += sum(int(r['frags']) for r in passd)
        c['ffrags'] += sum(int(r['frags']) for r in fails)
        c['fdcol'] += sum(max(0, int(r['dcol'])) for r in fails)
        c['fdz'] += sum(max(0, int(r['dz'])) for r in fails)
        c['fdal'] += sum(max(0, int(r['dalpha'])) for r in fails)
        c['pdcol'] += sum(max(0, int(r['dcol'])) for r in passd)
        c['pdz'] += sum(max(0, int(r['dz'])) for r in passd)
        c['fsamp'] += sum(int(r['samples']) for r in fails)
        c['psamp'] += sum(int(r['samples']) for r in passd)
    tot = collections.Counter()
    for c in cls.values():
        tot.update(c)
    print('pass %d frames %d..%d, full frames %d; two-draw batches/f %.1f pass frags %.3f M fail frags %.3f M' % (
        p + 1, lo, hi - 1, full, tot['batches'] / F, tot['pfrags'] / F / 1e6, tot['ffrags'] / F / 1e6))
    print('per frame: batches | pass draws frags(M) samples dcol dz | fail draws frags(M) samples dcol dz dalpha | class')
    for k, c in sorted(cls.items(), key=lambda kv: -(kv[1]['pfrags'] + kv[1]['ffrags'])):
        print('%6.1f | %5.1f %6.3f %6.3f %6.0f %6.0f | %5.1f %6.3f %6.3f %6.0f %6.0f %6.0f | %s' % (
            c['batches'] / F, c['pdraws'] / F, c['pfrags'] / F / 1e6, c['psamp'] / F / 1e6, c['pdcol'] / F, c['pdz'] / F,
            c['fdraws'] / F, c['ffrags'] / F / 1e6, c['fsamp'] / F / 1e6, c['fdcol'] / F, c['fdz'] / F, c['fdal'] / F, ' '.join(map(str, k))))


if __name__ == '__main__':
    main(sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else None)
