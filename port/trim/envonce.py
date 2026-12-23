#!/usr/bin/env python3
"""gow2-trim: rewrite function-local guarded env switches `static const T name = [] { ... }();` (T integral, <= 4 bytes)
into `const T name = PS2X_ENV_ONCE(T, [] { ... });` (runtime/ps2_inline.h: same init lambda, no guard variable).
Only indented (function-local) statements; namespace-scope ones have no per-call guard. Prints every rewrite.
usage: envonce.py <file> ..."""
import re, sys

TYPES = {'bool', 'int', 'unsigned', 'uint32_t', 'int32_t', 'uint16_t', 'int16_t', 'uint8_t', 'int8_t', 'unsigned int'}
HEAD = re.compile(r'^(\s+)static const ([A-Za-z_][A-Za-z_0-9: ]*?) ([A-Za-z_][A-Za-z_0-9]*) = \[\]')


def convert(text):
    out, i, n = [], 0, 0
    lines = text.split('\n')
    pos = 0
    src = text
    res = []
    last = 0
    for m in re.finditer(r'(?m)^(\s+)static const ([A-Za-z_][A-Za-z_0-9: ]*?) ([A-Za-z_][A-Za-z_0-9]*) = \[\]', src):
        typ = m.group(2).strip()
        if typ not in TYPES:
            print(f'  skip type {typ} {m.group(3)}')
            continue
        # the lambda body: from the first '{' after '[]' to its matching '}', then '()' and ';'
        b = src.index('{', m.end())
        depth, k = 0, b
        while True:
            c = src[k]
            if c == '{':
                depth += 1
            elif c == '}':
                depth -= 1
                if depth == 0:
                    break
            k += 1
        tail = re.match(r'\(\)\s*;', src[k + 1:])
        if not tail:
            print(f'  skip (no "();") {m.group(3)}')
            continue
        lam = src[m.end() - 2:k + 1]  # '[] ... }'
        res.append(src[last:m.start()])
        res.append(f'{m.group(1)}const {typ} {m.group(3)} = PS2X_ENV_ONCE({typ}, {lam});')
        last = k + 1 + tail.end()
        n += 1
        print(f'  {m.group(3)} ({typ}) line {src.count(chr(10), 0, m.start()) + 1}')
    res.append(src[last:])
    return ''.join(res), n


for f in sys.argv[1:]:
    # raw bytes in and out (newline=''): mixed CRLF / LF files keep every line ending (a rewritten statement keeps the
    # original's line breaks inside the lambda)
    t = open(f, encoding='utf-8', newline='').read()
    print(f)
    t2, n = convert(t)
    if n:
        open(f, 'w', encoding='utf-8', newline='').write(t2)
