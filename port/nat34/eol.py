#!/usr/bin/env python3
"""gow2-nat34: restore a file's original (mixed CRLF / LF) line endings after an edit that normalised them.
usage: python eol.py <worktree> <path in the worktree>   (HEAD's copy is the reference; new / changed lines get CRLF)"""
import difflib, subprocess, sys
wt, rel = sys.argv[1], sys.argv[2]
head = subprocess.run(['git', '-C', wt, 'show', (sys.argv[3] if len(sys.argv) > 3 else 'HEAD') + ':' + rel], capture_output=True, check=True).stdout
work = open(wt + '/' + rel, 'rb').read()
hl = head.split(b'\n'); wl = work.split(b'\n')
hk = [l.rstrip(b'\r') for l in hl]; wk = [l.rstrip(b'\r') for l in wl]
out = []
for op, a0, a1, b0, b1 in difflib.SequenceMatcher(None, hk, wk, autojunk=False).get_opcodes():
    if op == 'equal':
        out += hl[a0:a1]
    else:
        out += [l + b'\r' if l else l for l in wk[b0:b1]]
# the last element is what follows the final newline (empty): keep it without CR
if out and out[-1] == b'\r':
    out[-1] = b''
open(wt + '/' + rel, 'wb').write(b'\n'.join(out))
print(rel, 'lines', len(out))
