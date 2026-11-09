# mcls.py <card.ps2> [dir]: PS2 memory card image (.ps2, 528-byte pages) check: superblock, root and subdirectory
# listing; with <dir> also each file's length and non-zero bytes (docs/play.md "Save and load").
import sys, struct
d = open(sys.argv[1], 'rb').read()
P = 528
def page(p): return d[p*P:p*P+512]
sb = page(0)
print('magic', sb[:28], 'version', sb[28:40], 'size', len(d))
ppc, = struct.unpack_from('<H', sb, 0x2A)
alloc_off, alloc_end, root = struct.unpack_from('<III', sb, 0x34)
ifc = struct.unpack_from('<32I', sb, 0x50)
def clus(c): p = c*ppc; return page(p) + page(p+1)
def fat(c):
    # FAT entry of allocatable cluster c: ifc_list -> indirect FAT cluster -> FAT cluster (256 u32 per cluster)
    per = 256
    fc_index = c // per
    ind = clus(ifc[fc_index // per])
    fc, = struct.unpack_from('<I', ind, 4 * (fc_index % per))
    return struct.unpack_from('<I', clus(fc), 4 * (c % per))[0]
def chain(c):
    out = []
    while c != 0xFFFFFFFF and len(out) < 10000:
        out.append(c); n = fat(c)
        if n == 0xFFFFFFFF or not (n & 0x80000000): break
        c = n & 0x7FFFFFFF
        if c == 0x7FFFFFFF: break
    return out
def entries(c, count):
    data = b''.join(clus(alloc_off + x) for x in chain(c))
    for i in range(count):
        e = data[i*512:(i+1)*512]
        mode, length = struct.unpack_from('<II', e, 0)
        cl, = struct.unpack_from('<I', e, 0x10)
        name = e[0x40:0x60].split(b'\0')[0].decode('latin1')
        yield mode, length, cl, name
rootent = list(entries(root, 2))
n = rootent[0][1]
for mode, length, cl, name in entries(root, n):
    print(f'{mode:05x} {length:8d} {name}')
    if mode & 0x20 and name not in ('.', '..'):
        for m2, l2, c2, n2 in entries(cl, length):
            print(f'    {m2:05x} {l2:8d} {n2}')
if len(sys.argv) > 2:
    sub = [e for e in entries(root, n) if e[3] == sys.argv[2]][0]
    for m2, l2, c2, n2 in entries(sub[2], sub[1]):
        if m2 & 0x10:
            data = b''.join(clus(alloc_off + x) for x in chain(c2))[:l2]
            nz = sum(1 for b in data if b)
            print(f'{n2:20s} len={l2} nonzero={nz} head={data[:16].hex()}')
