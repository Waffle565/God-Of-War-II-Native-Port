"""gow2-gpu7: screenshot difference of two PNGs (GPU mesh path vs the exact CPU path).

usage: python -I port/gpu7/shotdiff.py <a.png> <b.png> <out_prefix> [tolerance=8]
Writes <out_prefix>_diff.png (|a - b| per channel x 8, clipped) and <out_prefix>_side.png (a | b | diff), prints the
share of pixels whose largest channel difference exceeds the tolerance, the mean difference and the largest one.
"""
import sys

import numpy as np
from PIL import Image


def main(argv):
    a = np.asarray(Image.open(argv[1]).convert('RGB')).astype(np.int16)
    b = np.asarray(Image.open(argv[2]).convert('RGB')).astype(np.int16)
    out = argv[3]
    tol = int(argv[4]) if len(argv) > 4 else 8
    if a.shape != b.shape:
        print('size differs', a.shape, b.shape)
        return 1
    d = np.abs(a - b)
    m = d.max(axis=2)
    over = (m > tol).mean() * 100.0
    Image.fromarray(np.clip(d * 8, 0, 255).astype(np.uint8)).save(out + '_diff.png')
    side = np.concatenate([a, b, np.clip(d * 8, 0, 255)], axis=1).astype(np.uint8)
    Image.fromarray(side).save(out + '_side.png')
    print(f'{argv[1]} vs {argv[2]}: over {tol}: {over:.3f} % of pixels, mean {d.mean():.3f}, max {int(m.max())}')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
