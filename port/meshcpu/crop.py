# gow2-meshcpu: crop of a tee side image around its diff mask (GPU | CPU | diff), x2. usage: crop.py <shots dir> <p> <out.png>
import sys
import numpy as np
from PIL import Image
d, p, out = sys.argv[1:4]
m = np.array(Image.open('%s/%s_diffmask.png' % (d, p)))
m = m if m.ndim == 2 else m[..., 0]
ys, xs = np.nonzero(m)
s = Image.open('%s/%s_side.png' % (d, p))
w = s.size[0] // 3
x0, x1 = max(0, xs.min() - 50), min(w, xs.max() + 50)
y0, y1 = max(0, ys.min() - 50), min(s.size[1], ys.max() + 50)
im = Image.new('RGB', ((x1 - x0) * 3, y1 - y0))
for k in range(3):
    im.paste(s.crop((k * w + x0, y0, k * w + x1, y1)), (k * (x1 - x0), 0))
im.resize((im.size[0] * 2, im.size[1] * 2)).save(out)
print(len(xs), 'px', x0, x1, y0, y1)
