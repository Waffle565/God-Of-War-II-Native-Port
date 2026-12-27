"""gow2-census: image check of a candidate cut: the composed present image of every replay frame (FNV-64 of the RGBA
bytes, [gpu-census-img] lines) of run B (flag on) against run A (flag off), pass by pass; plus what B skipped (draws,
fragments the same draws had in A, texture barriers in front of them) per full frame of the last pass.
usage: python -I port/gpucensus/imgcmp.py <run dir A> <run dir B>"""
import csv, os, re, sys


def load(d):
    log = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read()
    m = re.search(r'\[gsw-rep\] loaded .* presents=(\d+) full=(\d+)', log)
    imgs = {int(f): h for f, h in re.findall(r'\[gpu-census-img\] frame (\d+) \S+ hash (\w+)', log)}
    bad = int(re.findall(r'hash_bad=(\d+)', log)[-1]) if 'hash_bad=' in log else -1
    return int(m.group(1)), int(m.group(2)), imgs, bad


def main(a, b):
    pa, full, ia, ba = load(a)
    pb, _, ib, bb = load(b)
    assert pa == pb
    n = min(max(ia) + 1, max(ib) + 1)
    passes = n // pa
    print('A %s  B %s  (bench hash_bad A %d B %d)' % (os.path.basename(a), os.path.basename(b), ba, bb))
    total_eq = 0
    for p in range(passes):
        eq = [i for i in range(p * pa, (p + 1) * pa) if ia.get(i) == ib.get(i)]
        total_eq += len(eq)
        diff = [i - p * pa for i in range(p * pa, (p + 1) * pa) if ia.get(i) != ib.get(i)]
        print('  pass %d: images identical %d / %d%s' % (p + 1, len(eq), pa, ('  differ at frames ' + str(diff[:12])) if diff else ''))
    rb = [r for r in csv.DictReader(open(os.path.join(b, 'gpu_census.csv'))) if (passes - 1) * pa <= int(r['frame']) < passes * pa]
    sk = [r for r in rb if r.get('skipped', '0') not in ('0', '')]
    by = {}
    for r in sk:
        by.setdefault(r['skipped'], []).append(r)
    ra = {(r['frame'], r['seq']): r for r in csv.DictReader(open(os.path.join(a, 'gpu_census.csv'))) if (passes - 1) * pa <= int(r['frame']) < passes * pa}
    for k, v in sorted(by.items()):
        frags = 0
        for r in v:  # the fragments the draw had when drawn (run A, same frame / draw sequence number when the streams line up)
            q = ra.get((r['frame'], r['seq']))
            frags += int(q['frags']) if q and q['key'] == r['key'] and q['color'] == r['color'] else 0
        print('  skipped by rule %s per full frame: draws %.1f, their fragments in A %.0f, texture barriers in front %.1f' % (
            k, len(v) / full, frags / full, sum(int(r['tbar']) for r in v) / full))
    return total_eq == passes * pa


if __name__ == '__main__':
    sys.exit(0 if main(sys.argv[1], sys.argv[2]) else 1)
