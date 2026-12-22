# gow2-comb8 (copy of port/c3/seed.py, names as arguments): rewrite <old worktree name> -> <new> in a copied build folder
# usage: python seed.py <build dir> <old name, e.g. PS2Recomp-gen> <new name, e.g. PS2Recomp-comb8>
import os, re, sys
root, old, new = sys.argv[1:4]
pat = re.compile(re.escape(old) + r'(?![a-z0-9])', re.I)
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
        s2 = pat.sub(new, s)
        if s2 != s:
            open(p, 'wb').write(s2.encode(enc)); n += 1
print('rewritten', n)
