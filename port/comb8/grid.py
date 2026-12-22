"""gow2-comb8: grid montage of one console run's shots (every *.jpg of the run dir in shot order, captioned), for a look
at a whole run on one image. usage: python port/comb8/grid.py <out.jpg> <run dir> [columns, default 4] [width, 400]"""
import os
import re
import sys
from PIL import Image, ImageDraw

out, d = sys.argv[1:3]
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 4
W = int(sys.argv[4]) if len(sys.argv) > 4 else 400


def key(n):
    m = re.match(r'([a-z_]+?)_?(\d*)\.jpg$', n)
    return (m.group(1), int(m.group(2) or 0)) if m else (n, 0)


order = ['menu', 'load', 'stay', 'save', 'fight_start', 's', 'b', 'fight_end', 'title', 'movie']
names = sorted((n for n in os.listdir(d) if n.endswith('.jpg') and n[0].isalpha() and not n.startswith('h_')),  # no home-menu shots
               key=lambda n: (order.index(key(n)[0]) if key(n)[0] in order else 99, key(n)))
ims = []
for n in names:
    im = Image.open(os.path.join(d, n)).convert('RGB')
    im = im.resize((W, im.height * W // im.width))
    ImageDraw.Draw(im).text((4, 4), n[:-4], fill=(255, 255, 0))
    ims.append(im)
if not ims:
    sys.exit('no shots in ' + d)
h = ims[0].height
rows = (len(ims) + cols - 1) // cols
g = Image.new('RGB', (cols * W, rows * h))
for i, im in enumerate(ims):
    g.paste(im, ((i % cols) * W, (i // cols) * h))
g.save(out, quality=80)
print(out, len(ims), 'shots')
