"""Contact sheet of the port's render-target dumps (GOW_GS_HW_RTDUMP*: 'P6 w h 255 ' + RGB, bottom-up GL rows).
usage: python -I rtsheet.py <out.png> <cols> <tile_w> <ppm> ...   (labels = batch numbers)"""
import os, re, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import imgcmp as ic

def read_ppm(p):
    b = open(p, 'rb').read()
    m = re.match(rb'P6\s+(\d+)\s+(\d+)\s+(\d+)\s', b)
    w, h = int(m.group(1)), int(m.group(2))
    a = np.frombuffer(b, np.uint8, w * h * 3, m.end()).reshape(h, w, 3)
    return a.astype(np.float32)

out, cols, tw = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
tiles = []
for p in [x for x in sys.argv[4:] if not x.startswith('--')]:
    try:
        a = read_ppm(p)[:896] if '--crop' not in sys.argv else read_ppm(p)
    except Exception:
        continue
    th = tw * a.shape[0] // a.shape[1]
    lab = re.search(r'_b(\d+)', p).group(1) if re.search(r'_b(\d+)', p) else os.path.basename(p)
    tiles.append(ic.label(np.clip(ic.resize(a, tw, th), 0, 255).astype(np.uint8), lab))
while len(tiles) % cols:
    tiles.append(np.zeros_like(tiles[0]))
rows = [np.concatenate(tiles[i:i + cols], axis=1) for i in range(0, len(tiles), cols)]
ic.write_png(out, np.concatenate(rows, axis=0))
print(out)
