"""gow2-cmp3: crop a differing tee shot around its differing pixels: mesh | cpu | diff x8, scaled 3x.
usage: python port/cmp3/crop.py <run dir> <present> <out.png>"""
import sys, numpy as np
from PIL import Image
r, p, out = sys.argv[1], sys.argv[2], sys.argv[3]
a = np.asarray(Image.open('%s/gs_shot_%s_mesh1.ppm' % (r, p)).convert('RGB')).astype(np.int16)[::-1]
b = np.asarray(Image.open('%s/gs_shot_%s_tee.ppm' % (r, p)).convert('RGB')).astype(np.int16)[::-1]
d = np.abs(a - b).max(axis=2)
ys, xs = np.nonzero(d)
print('px', len(xs), 'max', d.max(), 'box x', xs.min(), xs.max(), 'y', ys.min(), ys.max(), '(top-down rows)')
x0, x1, y0, y1 = max(xs.min() - 30, 0), xs.max() + 30, max(ys.min() - 30, 0), ys.max() + 30
dd = np.repeat(np.minimum(d * 8, 255)[:, :, None], 3, axis=2)
parts = [np.clip(z[y0:y1, x0:x1], 0, 255).astype(np.uint8) for z in (a, b, dd)]
im = Image.fromarray(np.concatenate(parts, axis=1))
im.resize((im.size[0] * 3, im.size[1] * 3), Image.NEAREST).save(out)
