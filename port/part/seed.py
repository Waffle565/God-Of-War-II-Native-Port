# gpu-gs3 (gow2-part): rewrite PS2Recomp-gpu17 -> PS2Recomp-part in a copied build folder (text + UTF-16 tlogs)
import os, re, sys
root = sys.argv[1]
pat = re.compile(r'ps2recomp-gpu17(?![0-9])', re.I)
n = 0
for d, _, fs in os.walk(root):
    for f in fs:
        p = os.path.join(d, f)
        if os.path.splitext(f)[1].lower() in ('.obj', '.pdb', '.lib', '.exe', '.ilk', '.idb', '.pch', '.ipch', '.iobj', '.ipdb', '.dll'): continue
        try: b = open(p, 'rb').read()
        except Exception: continue
        if len(b) > 64 << 20: continue
        enc = 'utf-16' if b[:2] in (b'\xff\xfe', b'\xfe\xff') else 'utf-8'
        try: s = b.decode(enc)
        except Exception: continue
        s2 = pat.sub(lambda m: m.group(0)[:-5] + 'part', s)
        if s2 != s:
            open(p, 'wb').write(s2.encode(enc)); n += 1
print('rewritten', n)
