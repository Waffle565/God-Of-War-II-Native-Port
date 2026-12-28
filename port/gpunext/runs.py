"""perf-gpunext: groups of consecutive GL draws with the same state (key, program, target, masks, blend, depth, textures)
in one census pass; per group: draws, texture barriers, fragments, whether the draws' boxes (bx0..by1) are pairwise
disjoint. usage: python -I port/gpunext/runs.py <run dir> [pass]"""
import collections, csv, os, sys
d = sys.argv[1]
rows = list(csv.DictReader(open(os.path.join(d, 'gpu_census.csv'))))
P = 42
passes = (1 + max(int(r['frame']) for r in rows)) // P
p = int(sys.argv[2]) - 1 if len(sys.argv) > 2 else passes - 1
R = [r for r in rows if p * P <= int(r['frame']) < (p + 1) * P]
F = 40.0
SKEY = ('frame', 'kind', 'key', 'prog', 'fbo', 'cmask', 'dmask', 'dtest', 'dfunc', 'blend', 'bsrc', 'bdst', 'tex', 'gstest', 'gsalpha', 'gsfbmsk')
groups, cur = [], []
for r in R:
    k = tuple(r[c] for c in SKEY)
    if cur and k == cur[0][0] and int(r['fbochg']) == 0:
        cur.append((k, r))
    else:
        if cur:
            groups.append(cur)
        cur = [(k, r)]
groups.append(cur)
agg = collections.defaultdict(lambda: [0, 0, 0, 0, 0, 0])  # groups, draws, tbar inside (after first), frags, disjoint groups, tbar saved if merged
for g in groups:
    if len(g) < 2:
        continue
    k = g[0][0]
    boxes = [tuple(int(x[1][c]) for c in ('bx0', 'by0', 'bx1', 'by1')) for x in g]
    disj = all(not (a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]) for i, a in enumerate(boxes) for b in boxes[i + 1:])
    tb = sum(int(x[1]['tbar']) for x in g[1:])
    kind = int(k[1], 16)
    name = 'k%05x key%s p%s fbo%s cm%s' % (kind & 0xFFFFF, k[2], k[3], k[4], k[5])
    a = agg[name]
    a[0] += 1; a[1] += len(g); a[2] += tb; a[3] += sum(int(x[1]['frags']) for x in g); a[4] += disj; a[5] += tb if disj else 0
print('pass %d: groups of >= 2 same-state draws (per frame; tbar = barriers between draws of the group)' % (p + 1))
print('%-48s %7s %7s %7s %9s %7s %7s' % ('group', 'groups', 'draws', 'tbar', 'frags', 'disj%', 'tbar_dj'))
tot = [0] * 6
for name, a in sorted(agg.items(), key=lambda kv: -kv[1][2]):
    if a[2] / F < 0.5 and a[1] / F < 3:
        continue
    print('%-48s %7.1f %7.1f %7.1f %9.0f %6.0f%% %7.1f' % (name, a[0] / F, a[1] / F, a[2] / F, a[3] / F, 100.0 * a[4] / a[0], a[5] / F))
    tot = [t + v for t, v in zip(tot, a)]
print('total listed: groups %.1f draws %.1f tbar %.1f frags %.0f tbar in disjoint groups %.1f' % (tot[0] / F, tot[1] / F, tot[2] / F, tot[3] / F, tot[5] / F))
