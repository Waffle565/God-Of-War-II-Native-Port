"""perf-comb11 (2026-12-27): merge two .gcda files of one object whose function sets differ (gcov-tool merge then keeps one
file whole: "mismatched profiles (N functions vs M functions)"). Output = NEW's header and function list; a function's
counters get OLD's added when OLD has the same (ident, lineno_checksum, cfg_checksum) with the same counter tags and sizes;
summary runs / sum_max = NEW + OLD (as gcov-tool sums them for matching objects). Format (GCC 16, little endian): magic,
version, stamp, checksum; records tag, length in bytes, data; counters 64-bit; a negative length = all counters zero; a zero word ends the file.
usage: python3 gcda_merge.py <new.gcda> <old.gcda> <out.gcda>"""
import struct
import sys

T_FUNC, T_SUM = 0x01000000, 0xa1000000


def parse(path):
    b = open(path, 'rb').read()
    w = lambda o: struct.unpack_from('<I', b, o)[0]  # noqa: E731
    hdr = b[:16]
    if hdr[:4] != b'adcg':
        raise SystemExit('not a gcda: %s' % path)
    o, summ, funcs = 16, None, []
    while o < len(b):
        if len(b) - o == 4 and w(o) == 0:  # the end word
            break
        tag, ln = w(o), struct.unpack_from('<i', b, o + 4)[0]
        o += 8
        if tag == T_SUM:
            summ = list(struct.unpack_from('<II', b, o)); o += ln
        elif tag == T_FUNC:
            if ln != 12:
                raise SystemExit('function record length %d' % ln)
            funcs.append([struct.unpack_from('<III', b, o), []]); o += 12
        elif (tag & 0xffff0000) >= 0x01a10000 and (tag & 0xff000000) == 0x01000000:
            if not funcs:
                raise SystemExit('counters before a function')
            if ln < 0:
                cnt = [0] * (-ln // 8)
            else:
                cnt = list(struct.unpack_from('<%dQ' % (ln // 8), b, o)); o += ln
            funcs[-1][1].append([tag, cnt])
        else:
            raise SystemExit('unknown tag %08x at %d in %s' % (tag, o - 8, path))
    return hdr, summ, funcs


def write(path, hdr, summ, funcs):
    out = bytearray(hdr)
    out += struct.pack('<Ii', T_SUM, 8) + struct.pack('<II', *summ)
    for key, ctrs in funcs:
        out += struct.pack('<Ii', T_FUNC, 12) + struct.pack('<III', *key)
        for tag, cnt in ctrs:
            if any(cnt):
                out += struct.pack('<Ii', tag, 8 * len(cnt)) + struct.pack('<%dQ' % len(cnt), *cnt)
            else:
                out += struct.pack('<Ii', tag, -8 * len(cnt))
    out += struct.pack('<I', 0)  # the end word
    open(path, 'wb').write(out)


def main(a):
    hn, sn, fn = parse(a[1])
    _, so, fo = parse(a[2])
    old = {k: c for k, c in fo}
    merged, kept = [], 0
    for key, ctrs in fn:
        oc = old.get(key)
        if oc is not None and [(t, len(c)) for t, c in oc] == [(t, len(c)) for t, c in ctrs]:
            ctrs = [[t, [x + y for x, y in zip(c, d[1])]] for (t, c), d in zip(ctrs, oc)]
            kept += 1
        merged.append([key, ctrs])
    summ = [(sn[0] + so[0]) & 0xffffffff, (sn[1] + so[1]) & 0xffffffff]
    write(a[3], hn, summ, merged)
    print('new %d functions, old %d, merged with old counts %d, new only / changed %d; runs %d sum_max %d'
          % (len(fn), len(fo), kept, len(fn) - kept, summ[0], summ[1]))
    h2, s2, f2 = parse(a[3])
    assert s2 == summ and len(f2) == len(merged)


if __name__ == '__main__':
    main(sys.argv)
