"""Crops of the same region from several frames (2x frames), magnified: python -I crop.py <out.png> <x> <y> <w> <h> <zoom> <png>...
x / y / w / h in 512x448 frame coordinates."""
import os
import sys

import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import imgcmp as ic  # noqa: E402

out, x, y, w, h, z = sys.argv[1], *map(int, sys.argv[2:7])
paths = sys.argv[7:]
ic.convert(paths)
tiles = []
for p in paths:
    img = ic.read_png(p)
    sx, sy = img.shape[1] / 512, img.shape[0] / 448
    c = ic.resize(img, round(512 * 2), 896)[int(y * 2):int((y + h) * 2), int(x * 2):int((x + w) * 2)]
    c = np.repeat(np.repeat(np.clip(c, 0, 255).astype(np.uint8), z, 0), z, 1)
    tiles.append(c)
sep = np.full((tiles[0].shape[0], 4, 3), 255, np.uint8)
row = [tiles[0]]
for t in tiles[1:]:
    row += [sep, t]
ic.write_png(out, np.concatenate(row, axis=1))
