"""perf-gpucut (2026-12-27): image check of the GPU cuts on the console (GL on the PC has no tile barrier).
Compares the [gpu-img] lines (GOW_GPU_IMGHASH=1: FNV-64 of the displayed target at every present while the GS chain
bench replays) of run B against run A, present by present, split into passes of <presents> (the capture's 42).
Works on the run's .img file (port/gpucut/<run>.img, written by sess_gpucut.sh) or on a log.txt / run.log.
usage: python -I port/gpucut/imgcmp_con.py <A> <B> [presents per pass, default 42]"""
import re
import sys

LINE = re.compile(r'\[gpu-img\] n=(\d+) fbp=(\d+) (?:(\d+)x(\d+) hash (\w+)|no target)')


def load(path):
    out = {}
    with open(path, encoding='utf-8', errors='replace') as f:
        for line in f:
            m = LINE.search(line)
            if m:
                out[int(m.group(1))] = (m.group(2), m.group(5))
    return out


def main(a, b, per):
    ia, ib = load(a), load(b)
    if not ia or not ib:
        print('no [gpu-img] lines: A %d B %d' % (len(ia), len(ib)))
        return 2
    n = min(max(ia) + 1, max(ib) + 1)
    passes = n // per
    print('A %s (%d images)  B %s (%d images), %d passes of %d' % (a, len(ia), b, len(ib), passes, per))
    total_eq = total = 0
    for p in range(passes):
        frames = range(p * per, (p + 1) * per)
        diff = [i - p * per for i in frames if ia.get(i) != ib.get(i)]
        total += per
        total_eq += per - len(diff)
        print('  pass %d: identical %d / %d%s' % (p + 1, per - len(diff), per, ('  differ at ' + str(diff[:12])) if diff else ''))
    print('TOTAL identical %d / %d%s' % (total_eq, total, '' if total_eq == total else '  DIFFER'))
    return 0 if total_eq == total else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 42))
