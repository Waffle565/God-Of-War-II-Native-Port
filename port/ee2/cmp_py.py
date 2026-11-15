#!/usr/bin/env python3
"""gow2-ee2: the recompiler's register locals (register_locals.cpp) against port/ee1/gprcache.py on every function.
usage: python3 -I cmp_py.py <plain dir> <register-locals dir>
For each sub_*.cpp: gprcache.py on the plain file (names normalized to the recompiler's) and the recompiler's file
must agree on whether the function is transformed and, if so, on the text from '#define PS2_RL_FLUSH' to the end of
the function."""
import os, re, subprocess, sys, tempfile
plain, rl = sys.argv[1], sys.argv[2]
gp = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'ee1', 'gprcache.py')
def block(t):
    a = t.index('#define PS2_RL_FLUSH'); b = t.index('\n}\n', a)
    return t[a:b + 3]
n = same = both_skip = 0; bad = []
tmp = tempfile.mktemp(suffix='.inc')
for f in sorted(os.listdir(plain)):
    if not (f.startswith('sub_') and f.endswith('.cpp')): continue
    n += 1
    r = subprocess.run([sys.executable, '-I', gp, os.path.join(plain, f), tmp], capture_output=True, text=True)
    c = open(os.path.join(rl, f)).read()
    ct = 'register locals (ps2xRecomp' in c
    if r.returncode != 0:
        if ct: bad.append((f, 'py skip, c++ transformed: ' + r.stdout.strip()))
        else: both_skip += 1
        continue
    p = open(tmp).read()
    name = f[:-4]
    for a, b in [('ee1Xf_' + name, name), ('EE1_DRY_MACROS', 'PS2_RL_DRY'), ('EE1_', 'PS2_RL_'), ('ee1Quiet', 'ps2RlQuiet'), ('ee1Rd', 'ps2RlRd')]:
        p = p.replace(a, b)
    if not ct: bad.append((f, 'c++ skip, py transformed')); continue
    if block(p) == block(c): same += 1
    else: bad.append((f, 'text differs'))
print(f'functions {n}: same {same}, both untransformed {both_skip}, disagree {len(bad)}')
for x in bad[:20]: print(*x)
