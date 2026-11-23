"""pcsx2-fix: changed pixels per batch of a port RT dump window (gs_hw_rt8_p<n>_b<k>.ppm): python -I firediff.py <run dir>"""
import glob, os, re, sys
import numpy as np
def rd(p):
    b = open(p, 'rb').read(); parts = b.split(b' ', 4)
    w, h = int(parts[1]), int(parts[2]); return np.frombuffer(parts[4], np.uint8)[:w * h * 3].reshape(h, w, 3).astype(int)
fs = sorted(glob.glob(os.path.join(sys.argv[1], 'gs_hw_rt8_p*_b*.ppm')))
pres = sorted({re.search(r'_p(\d+)_', f).group(1) for f in fs})[:1]
prev = None
for f in [f for f in fs if '_p%s_' % pres[0] in f]:
    a = rd(f)
    if prev is not None:
        d = np.abs(a - prev).sum(2) > 0
        print(os.path.basename(f), int(d.sum()), (a - prev)[d].mean(0).round(1) if d.sum() else '')
    prev = a
