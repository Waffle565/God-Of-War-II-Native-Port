"""gow2-gpu6: summary of a GOW_MESH_CENSUS run log (docs/gpu-mesh.md "Phase 0").
usage: censum.py <run.log> [t0 t1]  -> per kind: the last cumulative [mesh-census] line (or the difference of the lines
at t1 and t0, a time window), plus the [mesh-blocks] lines (block table and per-window changes)."""
import re
import sys

log = sys.argv[1]
t0 = float(sys.argv[2]) if len(sys.argv) > 3 else None
t1 = float(sys.argv[3]) if len(sys.argv) > 3 else None
rows = {}  # (t, kind) -> dict
blocks = []
pat = re.compile(r'\[mesh-census\] t=(\d+) kind=(\d+) batches=(\d+) KB=(\d+)(.*)')
for line in open(log, errors='replace'):
    m = pat.search(line)
    if m:
        t, k, b, kb, rest = int(m[1]), int(m[2]), int(m[3]), int(m[4]), m[5]
        all_part, nonv_part = rest.split('| non-V4_32', 1) if '| non-V4_32' in rest else (rest, '')
        d = {'b': b, 'kb': kb}
        for c, v in re.findall(r' (\w+)=([\d.]+)%', all_part):
            d[c] = float(v) * kb / 100
        mv = re.match(r' KB=(\d+)', nonv_part)
        d['vkb'] = int(mv[1]) if mv else 0
        vpart = nonv_part.split('| masked', 1)[0]
        for c, v in re.findall(r' (\w+)=([\d.]+)%', vpart):
            d['v_' + c] = float(v) * d['vkb'] / 100
        mm = re.search(r'masked=([\d.]+)%', rest)
        d['masked'] = float(mm[1]) * kb / 100 if mm else 0
        rows[(t, k)] = d
    elif '[mesh-blocks]' in line or '[mesh-tags]' in line:
        blocks.append(line.strip())
ts = sorted({t for t, _ in rows})


def at(t, k):
    c = [tt for tt in ts if tt <= t and (tt, k) in rows]
    return rows[(c[-1], k)] if c else None


kinds = sorted({k for _, k in rows})
tend = ts[-1] if t1 is None else t1
print(f'window: {t0 if t0 is not None else 0} .. {tend} s')
print('kind batches   KB   stable(refS+inS)%  refS%  inS%  first%  changed%  tag%  none%  | vertexKB stable%  refS%  inC%  inF%  refC%  masked%')
for k in kinds:
    a = at(tend, k)
    if a is None:
        continue
    if t0 is not None:
        z = at(t0, k) or {}
        a = {key: a.get(key, 0) - z.get(key, 0) for key in set(a) | set(z)}
    kb = a.get('kb', 0)
    if kb <= 0:
        continue
    pct = lambda *cs: 100.0 * sum(a.get(c, 0) for c in cs) / kb
    vkb = a.get('vkb', 0)
    vp = lambda *cs: (100.0 * sum(a.get('v_' + c, 0) for c in cs) / vkb) if vkb else 0.0
    print(f"{k:4d} {a.get('b', 0):8.0f} {kb:7.0f}   {pct('refS', 'inS'):6.2f}   {pct('refS'):6.2f} {pct('inS'):6.2f} {pct('refF', 'inF'):6.2f} {pct('refC', 'inC'):7.2f} {pct('tag'):5.2f} {pct('none', 'spr'):5.2f}"
          f"  | {vkb:7.0f} {vp('refS', 'inS'):6.2f} {vp('refS'):6.2f} {vp('inC'):5.2f} {vp('inF'):5.2f} {vp('refC'):5.2f} {pct('masked'):6.2f}")
for b in blocks[-6:]:
    print(b[:400])
