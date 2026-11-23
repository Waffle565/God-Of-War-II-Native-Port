"""Side-by-side montages + difference scores for a list of PCSX2 / port frame pairs (docs/pcsx2-compare.md).

usage: python -I compare.py pairs.txt <out dir>
pairs.txt: one pair per line, `name | pcsx2 png | port png [port png ...]` (paths relative to runs/); with several port
frames the one closest to the PCSX2 frame (lowest mean abs diff after the +-3 px shift search) is used.
Writes <out dir>/<name>.png (PCSX2 | port | diff x4, 512x448 tiles) and prints a Markdown table of the scores.
"""
import glob
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import imgcmp as ic  # noqa: E402

RUNS = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'runs')


def main():
    lines = [l.split('|') for l in open(sys.argv[1], encoding='utf-8') if l.strip() and not l.startswith('#')]
    out = sys.argv[2]
    os.makedirs(out, exist_ok=True)
    allp = []
    for l in lines:
        for f in l[1:]:
            allp += sorted(glob.glob(os.path.join(RUNS, f.strip())))
    ic.convert(allp)
    print('| shot | PCSX2 frame | port frame | mad | p95 | PSNR dB | luma>24 | shift | mean RGB PCSX2 | mean RGB port |')
    print('|---|---|---|---|---|---|---|---|---|---|')
    for l in lines:
        name, ref = l[0].strip(), l[1].strip()
        cands = []
        for f in l[2:]:
            cands += sorted(glob.glob(os.path.join(RUNS, f.strip())))
        a = ic.norm(ic.read_png(os.path.join(RUNS, ref)))
        best = None
        for c in cands:
            b = ic.norm(ic.read_png(c))
            s, _ = ic.scores(a, b)
            if best is None or s['mad'] < best[0]['mad']:
                best = (s, c, b)
        s, c, b = best
        ic.montage(a, b, ic.d_full(a, b, s['shift']), os.path.join(out, name + '.png'))
        rel = os.path.relpath(c, RUNS).replace('\\', '/')
        print(f"| {name} | {ref} | {rel} | {s['mad']} | {s['p95']} | {s['psnr']} | {s['lum_hi']} | {s['shift']} | "
              f"{s['meanA']} | {s['meanB']} |")


if __name__ == '__main__':
    main()
