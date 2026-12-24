import re, sys, bisect, collections
log, symf, disf = sys.argv[1], sys.argv[2], sys.argv[3]
syms = []
for l in open(symf):
    p = l.split(None, 3)
    if len(p) < 4 or not re.fullmatch(r'[0-9a-f]+', p[1]): continue
    a, s, n = int(p[0], 16), int(p[1], 16), p[3].strip()
    syms.append((a, a + s, n))
syms.sort(); starts = [s[0] for s in syms]
def owner(pc):
    i = bisect.bisect_right(starts, pc) - 1
    if i >= 0 and pc < syms[i][1]: return syms[i][2]
    return None
def grp(n):
    if n is None: return 'other'
    m = re.search(r'(?:nat_|real_|sub_00)([0-9A-F]{6})', n)
    if m and ('RealEnv' in n or 'real_' in n or n.startswith('sub_00')): return m.group(1)
    if 'realSlow' in n or 'slowRd' in n or 'slowWr' in n or 'RealEnv' in n or 'ps2RlRd' in n: return 'slow'
    if 'PS2Runtime::' in n: return 'stub'
    return 'other'
ins = {}
for l in open(disf):
    m = re.match(r'^\s+([0-9a-f]+):\t(?:[0-9a-f]{8}\s+\t)?(\S+)\s*(.*)$', l)
    if m: ins[int(m.group(1), 16)] = (m.group(2), m.group(3))
tbn = {}; cur = None
ex = collections.Counter()
for l in open(log, errors='replace'):
    if l.startswith('IN:'): cur = 'want'; continue
    if cur == 'want':
        m = re.match(r'^0x([0-9a-f]+):', l)
        if m: cur = int(m.group(1), 16); tbn[cur] = 0; continue
    if isinstance(cur, int) and l.startswith('OBJD-T:'):
        tbn[cur] += len(l.split(':', 1)[1].strip()) // 8; continue
    if l.startswith('Trace'):
        m = re.search(r'\[[0-9a-f]+/([0-9a-f]+)/', l)
        if m: ex[int(m.group(1), 16)] += 1
        cur = None
agg = collections.defaultdict(lambda: [0] * 7)
for pc, k in ex.items():
    n = tbn.get(pc, 0)
    g = grp(owner(pc))
    a = agg[g]
    for q in range(n):
        op, args = ins.get(pc + 4 * q, ('?', ''))
        a[0] += k
        isld = op.startswith('ld'); isst = op.startswith('st')
        if isld: a[1] += k
        if isst: a[2] += k
        if isld and '[sp' in args: a[3] += k
        if isst and '[sp' in args: a[4] += k
        if op == 'bl' or op == 'blr': a[5] += k
        if isst and re.search(r'\[x\d+, #(512|1372|1376)\]', args): a[6] += k
print('group       insn        ld        st     sp-ld     sp-st       bl  pc/ds-st')
tot = [0] * 7
for g in sorted(agg):
    a = agg[g]
    print('%-8s %9d %9d %9d %9d %9d %8d %8d' % (g, *a))
    if re.fullmatch(r'[0-9A-F]{6}', g) or g == 'slow': tot = [x + y for x, y in zip(tot, a)]
print('%-8s %9d %9d %9d %9d %9d %8d %8d' % ('FNS', *tot))
