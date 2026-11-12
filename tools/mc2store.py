"""Native save store (docs/saves.md) tools.
usage: python -I tools/mc2store.py list STORE              folders and files of a store (<card>.saves)
       python -I tools/mc2store.py cmp CARD STORE          every card file byte-equal to the store's host file, and
                                                           the same slots (name, mode, created, modified) in the same
                                                           order; exit 1 on a difference
       python -I tools/mc2store.py card CARD               the card image's folders and files (as the store would hold)
CARD = PS2 card image (.ps2 / play.mcd, 528- or 512-byte pages). Read only: nothing is written."""
import os, struct, sys


def read_card(path):
    d = open(path, 'rb').read()
    stride = 528 if len(d) == 16384 * 528 else 512
    page = lambda p: d[p * stride:p * stride + 512]
    sb = page(0)
    if not sb.startswith(b'Sony PS2 Memory Card Format '):
        raise SystemExit(f'{path}: not a formatted card')
    ppc, = struct.unpack_from('<H', sb, 0x2A)
    alloc_off, = struct.unpack_from('<I', sb, 0x34)
    root, = struct.unpack_from('<I', sb, 0x3C)
    ifc = struct.unpack_from('<32I', sb, 0x50)
    clus = lambda c: page(c * ppc) + page(c * ppc + 1)

    def fat(c):
        ind = clus(ifc[c // 256 // 256])
        fc, = struct.unpack_from('<I', ind, 4 * (c // 256 % 256))
        return struct.unpack_from('<I', clus(fc), 4 * (c % 256))[0]

    def data(c, n):
        out = b''
        while len(out) < n:
            out += clus(alloc_off + c)
            nx = fat(c)
            if nx == 0xFFFFFFFF or not nx & 0x80000000:
                break
            c = nx & 0x7FFFFFFF
        return out[:n]

    folders, files = [], {}

    def walk(c, path, count):
        raw = data(c, 512)
        if not count:
            count, = struct.unpack_from('<I', raw, 4)
        raw = data(c, count * 512)
        slots = []
        for i in range(count):
            e = raw[i * 512:(i + 1) * 512]
            mode, length = struct.unpack_from('<HxxI', e, 0)
            cl, = struct.unpack_from('<I', e, 0x10)
            name = e[0x40:0x60].split(b'\0')[0].decode('latin1')
            slots.append((name, mode, e[8:16].hex(), e[0x18:0x20].hex()))
            child = ('/' if path == '/' else path + '/') + name
            if i >= 2 and mode & 0x8000 and mode & 0x20:
                walk(cl, child, length)
            elif i >= 2 and mode & 0x8000 and mode & 0x10:
                files[child] = data(cl, length) if length else b''
        folders.insert(0, (path, slots)) if path == '/' else folders.append((path, slots))

    walk(root, '/', 0)
    return folders, files


def read_store(store):
    folders, order = {}, []
    for line in open(os.path.join(store, 'entries.txt'), encoding='utf-8'):
        if not line.strip() or line.startswith('#'):
            continue
        folder, name, mode, length, created, modified, attr = line.rstrip('\n').split('\t')
        if folder not in folders:
            folders[folder] = []
            order.append(folder)
        folders[folder].append((name, int(mode, 16), created, modified))
    files = {}
    for folder in order:
        for name, mode, _, _ in folders[folder][2:]:
            if mode & 0x8000 and mode & 0x10:
                path = ('/' if folder == '/' else folder + '/') + name
                files[path] = open(os.path.join(store, 'files', *[p for p in path.split('/') if p]), 'rb').read()
    return [(f, folders[f]) for f in order], files


def show(folders, files):
    for folder, slots in folders:
        print(folder)
        for name, mode, created, modified in slots:
            path = ('/' if folder == '/' else folder + '/') + name
            size = len(files[path]) if path in files else ''
            print(f'  {mode:04x} {name:32s} {size!s:>8} created {created} modified {modified}')


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    cmd = sys.argv[1]
    if cmd == 'list':
        show(*read_store(sys.argv[2]))
    elif cmd == 'card':
        show(*read_card(sys.argv[2]))
    elif cmd == 'cmp':
        cf, cfiles = read_card(sys.argv[2])
        sf, sfiles = read_store(sys.argv[3])
        bad = 0
        if sorted(cfiles) != sorted(sfiles):
            print('file sets differ:', sorted(set(cfiles) ^ set(sfiles)))
            bad += 1
        for path in sorted(set(cfiles) & set(sfiles)):
            same = cfiles[path] == sfiles[path]
            bad += not same
            print(f'{"same" if same else "DIFF"} {len(cfiles[path]):8d} {path}')
        if dict(cf) != dict(sf):
            print('slots differ:')
            for (p1, s1), (p2, s2) in zip(cf, sf):
                if (p1, s1) != (p2, s2):
                    print(' card ', p1, s1)
                    print(' store', p2, s2)
            bad += 1
        else:
            print(f'slots: {sum(len(s) for _, s in cf)} in {len(cf)} folders, same names / modes / times / order')
        sys.exit(1 if bad else 0)
    else:
        raise SystemExit(__doc__)


main()
