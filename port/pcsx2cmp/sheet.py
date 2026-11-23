"""Contact sheet: python -I sheet.py <out.png> <cols> <tile_w> <png> ...  (labels = file names)"""
import os
import sys

import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import imgcmp as ic

out, cols, tw = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
paths = sys.argv[4:]
ic.convert(paths)
th = tw * 448 // 512
tiles = [ic.label(np.clip(ic.resize(ic.read_png(p), tw, th), 0, 255).astype(np.uint8), os.path.basename(p).replace('gow_pad_test_', 'p').replace('.png', ''))
         for p in paths]
while len(tiles) % cols:
    tiles.append(np.zeros_like(tiles[0]))
rows = [np.concatenate(tiles[i:i + cols], axis=1) for i in range(0, len(tiles), cols)]
ic.write_png(out, np.concatenate(rows, axis=0))
print(out)
