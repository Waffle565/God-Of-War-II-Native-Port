# gow2-gpu17: rewrite PS2Recomp-gpu7 -> PS2Recomp-gpu17 in a copied build folder (text + UTF-16 tlogs)
import os, re, sys
root = sys.argv[1]
pat = re.compile(r'ps2recomp-gpu7(?![0-9])', re.I)
n = 0
for d, _, fs in os.walk(root):
    for f in fs:
        p = os.path.join(d, f)
        ext = os.path.splitext(f)[1].lower()
        if ext in ('.obj', '.pdb', '.lib', '.exe', '.ilk', '.idb', '.pch', '.ipch', '.iobj', '.ipdb', '.dll'): continue
        try: b = open(p, 'rb').read()
        except Exception: continue
        if len(b) > 64 << 20: continue
        enc = 'utf-16' if b[:2] in (b'\xff\xfe', b'\xfe\xff') else 'utf-8'
        try: s = b.decode(enc)
        except Exception: continue
        def rep(m):
            t = m.group(0); return t[:-1] + ('17' if t[-1] == '7' else '17')
        s2 = pat.sub(lambda m: m.group(0)[:-4] + m.group(0)[-4:-1] + '17', s)
        if s2 != s:
            open(p, 'wb').write(s2.encode(enc) if enc == 'utf-8' else s2.encode('utf-16')); n += 1
print('rewritten', n)
