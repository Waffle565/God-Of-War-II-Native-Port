import sys, collections
cnt = collections.Counter(); samp = collections.defaultdict(list)
for line in open(sys.argv[1], errors='replace'):
    if not line.startswith('rpc 123456'): continue
    p = line.split(); cmd = int(p[2], 16)
    try: i = p.index(':')
    except ValueError: continue
    w = [int(x, 16) for x in p[i+1:]]
    subs = []
    if cmd == 0x4d:
        n = w[0]; k = 1
        for _ in range(n):
            if k >= len(w): break
            h = w[k]; c = h & 0xffff; s = (h >> 16) & 0xffff; s4 = (s + 3) // 4
            subs.append((c, w[k+1:k+1+s4])); k += 1 + s4
    else:
        subs.append((cmd, w))
    for c, pl in subs:
        key = (c, pl[1] if c in (0x4c, 0x68) and len(pl) > 1 else None)
        cnt[key] += 1
        if len(samp[key]) < 4: samp[key].append(' '.join('%x' % x for x in pl[:12]))
for k, v in sorted(cnt.items(), key=lambda x: -x[1]):
    print('%02x fn %s : %d   e.g. %s' % (k[0], '%02x' % k[1] if k[1] is not None else '-', v, ' | '.join(samp[k][:2])))
