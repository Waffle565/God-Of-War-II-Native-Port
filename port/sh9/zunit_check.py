"""gpu-sh9: the raw stage's zUnit (bit pattern Z -> depth, nearest) against float32(double(z) / zmax) rounded to nearest,
for every Z16 / Z24 value and 2^24 Z32 samples (the CPU twin gsZUnit in gs_hw_backend.cpp is the same code)."""
import numpy as np

def zunit(z, n):
    z = z.astype(np.uint64)
    if n != 32:
        z &= (1 << n) - 1
    out = np.zeros(z.shape, np.uint32)
    nz = z != 0
    L = np.zeros(z.shape, np.int64)
    L[nz] = np.floor(np.log2(z[nz].astype(np.float64))).astype(np.int64)
    # exact MSB fix-up
    L = np.where((z >> L.astype(np.uint64)) >= 2, L + 1, L)
    L = np.where(nz & ((np.uint64(1) << L.astype(np.uint64)) > z), L - 1, L)
    if n == 32:
        Lu = L.astype(np.uint64)
        m = np.where(L <= 23, z << (np.uint64(23) - np.minimum(Lu, 23)), z >> (np.maximum(Lu, 23) - np.uint64(23)))
        sh = np.maximum(L - 23, 0).astype(np.uint64)
        rem = z & ((np.uint64(1) << sh) - np.uint64(1))
        hlf = np.where(sh > 0, np.uint64(1) << np.maximum(sh, 1) - np.uint64(1), np.uint64(0))
        up = np.where((L > 23) & ((rem > hlf) | ((rem == hlf) & ((m & 1) != 0))), 1, 0).astype(np.uint64)
        bits = (((127 + L - 33) << 23).astype(np.uint64) + m + up)
        out = np.where(nz, bits, 0).astype(np.uint32)
        return out.view(np.float32)
    full = z == (1 << n) - 1
    z32 = z.astype(np.uint32)
    if n == 24:
        hi = (z32 << 8) | (z32 >> 16)
        lo = (z32 << 16) | (z32 >> 8)
    else:
        hi = (z32 << 16) | z32
        lo = hi
    p1 = (n - L).astype(np.uint32)
    s = (40 - p1).astype(np.uint32)
    t = np.where(s >= 32, hi >> np.where(s >= 32, s - 32, 0), (hi << np.where(s < 32, 32 - s, 0)) | (lo >> np.where(s < 32, s, 0)))
    bits = ((127 - p1).astype(np.uint32) << 23) + ((t >> 1) & 0x7FFFFF) + (t & 1)
    out = np.where(nz, bits, 0).astype(np.uint32)
    out = np.where(full, np.float32(1.0).view(np.uint32), out)
    return out.view(np.float32)

for n, zmax in ((16, 65535.0), (24, 16777215.0)):
    z = np.arange(1 << n, dtype=np.uint64)
    ref = np.minimum(z.astype(np.float64) / zmax, 1.0).astype(np.float32)
    got = zunit(z, n)
    print('Z%d' % n, 'values', z.size, 'differ', int((ref.view(np.uint32) != got.view(np.uint32)).sum()))
rng = np.random.default_rng(1)
z = np.concatenate([rng.integers(0, 1 << 32, 1 << 24, dtype=np.uint64), np.arange(1 << 20, dtype=np.uint64),
                    (1 << 32) - 1 - np.arange(1 << 20, dtype=np.uint64)])
ref = np.minimum(z.astype(np.float64) / float(np.float32(4294967295.0)), 1.0).astype(np.float32)
got = zunit(z, 32)
print('Z32 samples', z.size, 'differ', int((ref.view(np.uint32) != got.view(np.uint32)).sum()))
