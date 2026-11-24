PT=[bin(i).count('1')&1 for i in range(256)]
CPM=[0x55,0x33,0x0F,0x00,0xAA,0xCC,0xF0]
CM=[sum(PT[b&CPM[i]]<<i for i in range(7)) for b in range(256)]
def ecc128(s):
    c=0x77;l0=0x7F;l1=0x7F
    for i,b in enumerate(s):
        c^=CM[b]
        if PT[b]: l0^=~i; l1^=i
    return bytes([c&0xff,l0&0x7F,l1&0xff])
def ecc_page(p): return b''.join(ecc128(p[k:k+128]) for k in range(0,512,128))
