#!/usr/bin/env python3
"""gow2-nat34: exact block replacements that keep a file's line endings. usage: rep.py <edits.py>
edits.py defines EDITS = [(path, old, new), ...] (old / new with \n; matched as CRLF or LF, written in the same ending)."""
import sys
ns = {}; exec(open(sys.argv[1]).read(), ns)
for path, old, new in ns['EDITS']:
    b = open(path, 'rb').read()
    done = False
    for eol in (b'\r\n', b'\n'):
        o = old.encode().replace(b'\n', eol); n = new.encode().replace(b'\n', eol)
        c = b.count(o)
        if c == 1:
            b = b.replace(o, n); done = True; break
        if c > 1: sys.exit(f'{path}: old block found {c} times')
    if not done: sys.exit(f'{path}: old block not found: {old[:80]!r}')
    open(path, 'wb').write(b); print('ok', path.split('/')[-1])
