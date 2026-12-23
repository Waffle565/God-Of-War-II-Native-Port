#!/usr/bin/env python3
"""gow2-trim: give every line of the working file the line ending its HEAD version had (lines matched by difflib on their
text without the ending); changed / new lines take the ending of the HEAD line they replace, else the file's most common
one. For tools that stripped CRs (Git Bash sed -i). usage (in the repo): fixeol.py <path> ..."""
import difflib, subprocess, sys
for p in sys.argv[1:]:
    head = subprocess.run(['git', 'show', 'HEAD:./' + p], capture_output=True).stdout.decode('utf-8')
    cur = open(p, encoding='utf-8', newline='').read()
    H = head.splitlines(keepends=True)
    C = cur.splitlines(keepends=True)
    strip = lambda l: l.rstrip('\r\n')
    end = lambda l: l[len(strip(l)):]
    crlf = sum(1 for l in H if l.endswith('\r\n'))
    common = '\r\n' if crlf * 2 > len(H) else '\n'
    sm = difflib.SequenceMatcher(None, [strip(l) for l in H], [strip(l) for l in C], autojunk=False)
    out = []
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        for k, j in enumerate(range(j1, j2)):
            e = end(C[j])
            if not e:  # last line without newline
                out.append(C[j]); continue
            if tag == 'equal' or (tag == 'replace' and i1 + k < i2):
                he = end(H[i1 + k]) or common
            else:
                he = end(H[i1 - 1]) if i1 > 0 else common
            out.append(strip(C[j]) + he)
    new = ''.join(out)
    if new != cur:
        open(p, 'w', encoding='utf-8', newline='').write(new)
    print(p, 'fixed' if new != cur else 'same')
