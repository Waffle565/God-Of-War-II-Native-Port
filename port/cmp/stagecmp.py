"""Port RT dumps (ppm, 2x) vs PCSX2 replay per-draw RTs (png, 1x): luma percentiles + mean abs diff per stage.
usage: python -I stagecmp.py <port dir> <pcsx2 dir> <port batch>:<pcsx2 png name> ..."""
import re, sys, os, numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'pcsx2cmp'))
import imgcmp as ic
def rd(p):
    b = open(p, 'rb').read(); m = re.match(rb'P6\s+(\d+)\s+(\d+)\s+(\d+)\s', b); w, h = int(m.group(1)), int(m.group(2))
    a = np.frombuffer(b, np.uint8, w * h * 3, m.end()).reshape(h, w, 3).astype(np.float32)[:896, :1024]
    return a.reshape(448, 2, 512, 2, 3).mean((1, 3))
pd, rdir = sys.argv[1], sys.argv[2]
for spec in sys.argv[3:]:
    b, ref = spec.split(':', 1)
    a = rd(os.path.join(pd, f'gs_hw_rt8_p0_b{int(b):03d}.ppm'))
    rp = os.path.join(rdir, ref); ic.convert([rp]); r = ic.read_png(rp).astype(np.float32)
    h, w = min(a.shape[0], r.shape[0]), min(a.shape[1], r.shape[1])
    a, r = a[:h, :w], r[:h, :w]
    la, lr = a @ [0.299, 0.587, 0.114], r @ [0.299, 0.587, 0.114]
    pa, pr = np.percentile(la, [5, 25, 50, 99]), np.percentile(lr, [5, 25, 50, 99])
    print(f'b{b} vs {ref}: mad {np.abs(a - r).mean():.2f}  port p5/25/50/99 {pa.round(1).tolist()}  pcsx2 {pr.round(1).tolist()}')
