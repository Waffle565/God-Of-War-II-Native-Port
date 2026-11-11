"""Pixel diff of two folders of frame captures (same file names): mean absolute difference per channel (0-255), the
share of pixels differing by more than 8 / 32 in any channel and the identical share. usage: shotdiff.py <dir a> <dir b>"""
import os
import sys

import numpy as np
from PIL import Image

a, b = sys.argv[1], sys.argv[2]
for name in sorted(os.listdir(a)):
    pb = os.path.join(b, name)
    if not name.endswith('.png') or not os.path.exists(pb):
        continue
    x = np.asarray(Image.open(os.path.join(a, name)).convert('RGB'), dtype=np.int16)
    y = np.asarray(Image.open(pb).convert('RGB'), dtype=np.int16)
    if x.shape != y.shape:
        print(f'{name}: size {x.shape} vs {y.shape}')
        continue
    d = np.abs(x - y).max(axis=2)
    print(f'{name}: mean {np.abs(x - y).mean():6.2f}  >8 {100 * (d > 8).mean():5.1f}%  >32 {100 * (d > 32).mean():5.1f}%  identical {100 * (d == 0).mean():5.1f}%')
