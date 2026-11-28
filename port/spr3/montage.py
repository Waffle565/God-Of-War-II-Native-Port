"""gpu-spr3: side-by-side montage of a console session's shots (test run | default run), rows = shot names.
usage: python -I port/spr3/montage.py <out.jpg> <test run dir> <default run dir> [shot names, default s_1 s_3 s_5 s_9 s_11 fight_end]"""
import os
import sys
from PIL import Image

out, a, b = sys.argv[1:4]
names = sys.argv[4:] or ['s_1', 's_3', 's_5', 's_9', 's_11', 'fight_end']
W = 640
rows = []
for n in names:
    pa, pb = os.path.join(a, n + '.jpg'), os.path.join(b, n + '.jpg')
    if not (os.path.exists(pa) and os.path.exists(pb)):
        continue
    ia, ib = Image.open(pa).convert('RGB'), Image.open(pb).convert('RGB')
    h = ia.height * W // ia.width
    row = Image.new('RGB', (2 * W + 8, h), (255, 0, 255))
    row.paste(ia.resize((W, h)), (0, 0))
    row.paste(ib.resize((W, ib.height * W // ib.width)), (W + 8, 0))
    rows.append(row)
img = Image.new('RGB', (2 * W + 8, sum(r.height + 8 for r in rows)), (255, 0, 255))
y = 0
for r in rows:
    img.paste(r, (0, y))
    y += r.height + 8
img.save(out, quality=80)
print(out, len(rows), 'rows')
