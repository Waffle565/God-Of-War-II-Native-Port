"""Glow chain (fbp 152 = 0x1300) port RT dumps vs PCSX2 replay draws: python -I glowcmp.py <port prefix> <pcsx2 dir> b:ref:size ..."""
import re, sys, os, numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'pcsx2cmp'))
import imgcmp as ic
def rd(p):
    b = open(p, 'rb').read(); m = re.match(rb'P6\s+(\d+)\s+(\d+)\s+(\d+)\s', b); w, h = int(m.group(1)), int(m.group(2))
    a = np.frombuffer(b, np.uint8, w * h * 3, m.end()).reshape(h, w, 3).astype(np.float32)
    return a.reshape(h // 2, 2, w // 2, 2, 3).mean((1, 3))
P, R = sys.argv[1], sys.argv[2]
for spec in sys.argv[3:]:
    b, ref, s = spec.split(':'); b, s = int(b), int(s); w = 256 if s == 224 else s
    try: a = rd(f'{P}_b{b:03d}.ppm')
    except Exception: print(b, 'missing'); continue
    f = os.path.join(R, f'{int(ref):05d}_f00000_rt1_01300_C_24.png'); ic.convert([f]); r = ic.read_png(f).astype(np.float32)
    print(b, ref, 'port %.2f pcsx2 %.2f mad %.2f' % (a[:s, :w].mean(), r[:s, :w].mean(), np.abs(a[:s, :w] - r[:s, :w]).mean()))
