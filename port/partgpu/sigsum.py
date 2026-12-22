"""gow2-partgpu: sum the census lines of a run log (GOW_VU1PKT_PARTCENSUS=2). usage: python sigsum.py <run.log> [top]"""
import re, sys, collections
top = int(sys.argv[2]) if len(sys.argv) > 2 else 25
S = collections.defaultdict(lambda: [0, 0, 0]); ph = [0.0] * 5; keys = 0.0; rt = collections.defaultdict(float); el = 0
for l in open(sys.argv[1], errors='replace'):
    m = re.search(r'\[vu1pkt-part-sig\] runs (\d+) elems (\d+) drawn (\d+) \| (.*)', l)
    if m:
        s = S[m.group(4).strip()]; s[0] += int(m.group(1)); s[1] += int(m.group(2)); s[2] += int(m.group(3)); continue
    m = re.search(r'\[vu1pkt-part-phase\] copy ([\d.]+) rnd ([\d.]+) age ([\d.]+) tracks ([\d.]+) tkeys ([\d.]+)', l)
    if m:
        for i in range(5): ph[i] += float(m.group(i + 1))
        continue
    m = re.search(r'\[vu1pkt-part-census\] runs \d+ elems (\d+) skipped \d+ keys ([\d.]+) ms \|(.*)', l)
    if m:
        el += int(m.group(1)); keys += float(m.group(2))
        for n, a, b, t in re.findall(r' (\w+) (\d+)/(\d+) ([\d.]+) ms', m.group(3)): rt[n] += float(t)
tot = sum(v[1] for v in S.values()) or 1
print('elements %d keys %.1f ms routines %s' % (el, keys, ' '.join('%s %.1f' % kv for kv in sorted(rt.items()))))
print('phases ms: copy %.1f rnd %.1f age %.1f tracks %.1f tkeys %.1f' % tuple(ph))
print('signatures %d' % len(S))
for k, v in sorted(S.items(), key=lambda kv: -kv[1][1])[:top]:
    print('%5.1f%% runs %d elems %d drawn %d | %s' % (100.0 * v[1] / tot, v[0], v[1], v[2], k))
