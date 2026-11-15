"""gow2-gpu7: A/B screenshot check of a GOW_GPU_MESH_AB run (GOW_GS_HW_SHOTS triples b+56 / b+64 / b+72, AB period 60:
b+56 on the mesh path, b+64 and b+72 on the exact CPU path).

usage: python port/gpu7/abdiff.py <run dir> <out dir> [tolerance=16]
Per triple: AB = |mesh(b+56) - cpu(b+64)|, BB = |cpu(b+64) - cpu(b+72)| (the same frame distance on one path: what
animation and camera motion alone change). Prints the share of pixels over the tolerance for both; the mesh path is
"visually equal" where AB stays at the BB level. Writes <out>/<b>_side.png: mesh | cpu | AB diff x4 | BB diff x4.
"""
import glob
import os
import re
import sys

import numpy as np
from PIL import Image


def load(p):
    return np.asarray(Image.open(p).convert('RGB')).astype(np.int16)


def main(argv):
    run, out = argv[1], argv[2]
    tol = int(argv[3]) if len(argv) > 3 else 16
    os.makedirs(out, exist_ok=True)
    shots = {}
    for p in glob.glob(os.path.join(run, 'gs_shot_*_mesh*.ppm')):
        m = re.search(r'gs_shot_(\d+)_mesh(\d)', p)
        shots[int(m.group(1))] = (p, int(m.group(2)))
    rows = []
    for n in sorted(shots):
        if n % 300 != 56 % 300 or n + 8 not in shots or n + 16 not in shots:
            continue
        (pa, ma), (pb, mb), (pc, mc) = shots[n], shots[n + 8], shots[n + 16]
        if (ma, mb, mc) != (1, 0, 0):
            continue
        a, b, c = load(pa), load(pb), load(pc)
        if a.shape != b.shape or b.shape != c.shape:
            continue
        ab, bb = np.abs(a - b).max(axis=2), np.abs(b - c).max(axis=2)
        oab, obb = (ab > tol).mean() * 100, (bb > tol).mean() * 100
        rows.append((n - 56, oab, obb))
        side = np.concatenate([a, b, np.clip(np.repeat(ab[..., None], 3, 2) * 4, 0, 255),
                               np.clip(np.repeat(bb[..., None], 3, 2) * 4, 0, 255)], axis=1).astype(np.uint8)
        im = Image.fromarray(side)
        im.thumbnail((2400, 600))
        im.save(os.path.join(out, f'{n - 56}_side.png'))
    print(f'{"base":>6} {"AB % > " + str(tol):>12} {"BB % > " + str(tol):>12}')
    for b, oab, obb in rows:
        print(f'{b:6d} {oab:12.3f} {obb:12.3f}{"  <-- AB above BB" if oab > 2 * obb + 0.05 else ""}')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
