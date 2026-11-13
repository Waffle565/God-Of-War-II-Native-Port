# gow2-nat20 hunk set 3 (after gow2-nat19's 5a8c1ad): the header reads of runUnlit / the set-up / kself on HdrBuf's named
# fields; HdrBuf +66 / +70..+78 named. usage: python p3.py <vu dir>
import re, sys
d = sys.argv[1]
def rd(f): return open(d + '/' + f, 'rb').read().decode()
def wr(f, s): open(d + '/' + f, 'wb').write(s.encode())
F = {64: 'sphA', 65: 'sphB', 66: 'sphC', 67: 'amb', 68: 'lc2', 69: 'flags', 70: 'lc[0]', 71: 'lc[1]', 72: 'lc[2]',
     73: 'lcm[0]', 74: 'lcm[1]', 75: 'lcm[2]', 76: 'colLit', 77: 'colAdd', 78: 'colScale', 83: 'scale[1]'}
# carry: the fields
c = rd('ps2_vu1_pkt_carry.inl')
old = '''    Qw h66;          // +66: (read by the lit / skin set-up)\r\n'''
assert c.count(old) == 1
c = c.replace(old, '''    Qw sphC;         // +66: path A's vf2.xyz (0x03a0 / 0x1120 set-up)\r\n''')
c = c.replace('''    Qw sphA;         // +64: the sphere test's pair A (vf9.xyz)\r\n    Qw sphB;         // +65: pair B (vf5.xyz)\r\n''',
              '''    Qw sphA;         // +64: the sphere test's pair A (vf9.xyz), path A's vf3\r\n    Qw sphB;         // +65: pair B (vf5.xyz), path A's vf1.xyz\r\n''')
old = '''    Qw k70[9];       // +70..+78: constants / colours (+73, +76..+78 for the lit kinds)\r\n'''
assert c.count(old) == 1
c = c.replace(old, '''    Qw lc[3];        // +70..+72: the lit loops' light rows (lc[0..2].xyz)\r\n    Qw lcm[3];       // +73..+75: the light colour rows (vf27..29)\r\n    Qw colLit;       // +76: vf7 (the lit colour)\r\n    Qw colAdd;       // +77: vf31 (the colour offset)\r\n    Qw colScale;     // +78: .w vf30's scale, .x the ST row's\r\n''')
old = '''    uint32_t entry() const { return (flags[1] & 0x7FFu) * 8u; }\r\n'''
assert c.count(old) == 1
c = c.replace(old, old + '''    // a matrix row at +off (16 + a batch tag's .w: anywhere up to +94, the decoders check the range)\r\n    const Qw &row(uint32_t off) const { return pkt[off]; }\r\n''')
c = c.replace('offsetof(HdrBuf, clipSave) == 79u * 16u', 'offsetof(HdrBuf, lc) == 70u * 16u && offsetof(HdrBuf, colScale) == 78u * 16u &&\r\n                  offsetof(HdrBuf, clipSave) == 79u * 16u')
wr('ps2_vu1_pkt_carry.inl', c)
def fields(s):
    s = re.sub(r'\bH\[mo \+ static_cast<uint32_t>\(k\)\]', 'H.row(mo + static_cast<uint32_t>(k))', s)
    def f(m):
        n = int(m.group(1))
        assert n in F, n
        return 'H.' + F[n]
    return re.sub(r'\bH\[(\d+)\]', f, s)
# set-up: H is the header buffer by its fields
s = rd('ps2_vu1_pkt_setup.inl')
n = s.count('const Qw *H')
s = s.replace('const Qw *H', 'const HdrBuf &H')
s = fields(s)
assert 'H[' not in re.sub(r'//.*', '', s), [l for l in s.split('\n') if 'H[' in l][:3]
wr('ps2_vu1_pkt_setup.inl', s)
print('setup signatures', n)
# pkt.inl: runUnlit's reads, the callers, kself, kickHeader
s = rd('ps2_vu1_pkt.inl')
s = s.replace('    inline bool kickHeader(const Qw *h, std::vector<uint8_t> &out)\r\n    {\r\n',
              '    inline bool kickHeader(const HdrBuf &hb, std::vector<uint8_t> &out)\r\n    {\r\n        const Qw *h = hb.q(); // gow2-nat20: the header packet from +0\r\n')
i0 = s.index('    inline bool runUnlit('); i1 = s.index('    inline int runKind(')
body = s[i0:i1]
body = re.sub(r'\bH\[(\d+)\]', lambda m: 'hd.' + {0: 'pkt[0]', 69: 'flags', 64: 'sphA', 65: 'sphB', 67: 'amb', 68: 'lc2'}[int(m.group(1))], body)
for a in ['kickHeader(H, ', 'p1120CheckedA(ra, r, H, ', 'p1120Checked(r, H, ', 'pathAChecked(v, r, H, ', 'tagCheckedA(ra, r, H, ', 'tagChecked(v, r, H, ']:
    body = body.replace(a, a.replace('H, ', 'hd, '))
s = s[:i0] + body + s[i1:]
k = s.count('const Qw *H = reinterpret_cast<const Qw *>(m0.data() + hq * 16u);')
s = s.replace('const Qw *H = reinterpret_cast<const Qw *>(m0.data() + hq * 16u);', 'const HdrBuf &H = *reinterpret_cast<const HdrBuf *>(m0.data() + hq * 16u);')
wr('ps2_vu1_pkt.inl', s)
print('kself H', k, 'runUnlit H left', len(re.findall(r'\bH\b', body)))
