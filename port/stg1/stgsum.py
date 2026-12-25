"""gow2-stg1: per-frame tables from an update_stg1 log (GOW_DK_GPU_TIME=1 + GOW_DK_GPU_FS=1 and / or GOW_DK_VSDIAG=1|2).
Windows = the 5 s [gs-dk] blocks closed by a [gow-perf] line with t in (T0, T1] (default the fight window 105-330 s).
Prints:
  - busy / vsdiag ms per frame ([gs-dk-gpu]);
  - by fragment stage ([gs-dk-gpu-fs], top-12 per window): ms/f, M fragments/f, ns/fragment, ms/f behind a mesh vertex
    stage, the instruction count from port/gfxplan/stages_comb10.txt when listed;
  - by vertex stage, vertex-only ([gs-dk-gpu-vsonly], top-10 per window): ms/f, K vertex invocations/f, ns/vertex, next
    to the same stage's normal draw time ([gs-dk-gpu-vs]) = the fragment side by difference.
Sums of per-window top lists: a stage outside a window's top list counts 0 there.
usage: python -I port/stg1/stgsum.py <run dir or log.txt> [T0 T1]"""
import os
import re
import sys
from collections import defaultdict


def load_instr(here):
    instr = {}
    path = os.path.join(here, '..', 'gfxplan', 'stages_comb10.txt')
    if not os.path.exists(path):
        return instr
    for line in open(path, encoding='utf-8', errors='replace'):
        p = line.split()
        if len(p) > 2 and p[0] == 'frag' and p[2].isdigit():
            instr[p[1][-8:]] = int(p[2])
    return instr


def parse(log_path, t0, t1):
    wins, cur = [], {}
    for line in open(log_path, encoding='utf-8', errors='replace'):
        if line.startswith('[gs-dk] draws='):
            cur = {'pres': int(re.search(r'presents=(\d+)', line).group(1))}
        elif line.startswith('[gs-dk-gpu] busy_ms') and 'pres' in cur:
            cur['busy'] = float(re.search(r'busy_ms=([\d.]+)', line).group(1))
            m = re.search(r' vsdiag=([\d.]+)', line)
            cur['vsdiag'] = float(m.group(1)) if m else 0.0
        elif line.startswith('[gs-dk-gpu-vs]') and 'busy' in cur:
            cur['vs'] = re.findall(r'([0-9a-f]{8})=([\d.]+)/([\d.]+)M', line)
        elif line.startswith('[gs-dk-gpu-fs]') and 'busy' in cur:
            cur['fs'] = re.findall(r'([0-9a-f]{8})=([\d.]+)/([\d.]+)M/m([\d.]+)/n(\d+)', line)
        elif line.startswith('[gs-dk-gpu-vsonly]') and 'busy' in cur:
            body = line.split('Mv', 1)[1] if 'Mv' in line else ''
            cur['vso'] = re.findall(r'([0-9a-f]{8})=([\d.]+)/([\d.]+)Mv', body)
            cur['mode'] = re.search(r'mode=(\d)', line).group(1)
        elif line.startswith('[gow-perf]'):
            m = re.search(r'\bt=([\d.]+)', line)
            if m and 'busy' in cur and t0 < float(m.group(1)) <= t1:
                wins.append(cur)
            cur = {}
    return wins


def main():
    src = sys.argv[1]
    log_path = os.path.join(src, 'log.txt') if os.path.isdir(src) else src
    t0, t1 = (float(sys.argv[2]), float(sys.argv[3])) if len(sys.argv) > 3 else (105.0, 330.0)
    instr = load_instr(os.path.dirname(os.path.abspath(__file__)))
    wins = parse(log_path, t0, t1)
    pres = sum(w['pres'] for w in wins)
    if not pres:
        sys.exit(f'no windows with presents in ({t0}, {t1}] s')
    print(f"windows {len(wins)} presents {pres} busy {sum(w['busy'] for w in wins) / pres:.2f} ms/f"
          f" vsdiag {sum(w['vsdiag'] for w in wins) / pres:.2f} ms/f"
          f" mode {wins[0].get('mode', '-')}")
    fs = defaultdict(lambda: [0.0, 0.0, 0.0])
    for w in wins:
        for h, ms, mf, mesh, _ in w.get('fs', []):
            e = fs[h]
            e[0] += float(ms); e[1] += float(mf); e[2] += float(mesh)
    if fs:
        print('fragment stage  ms/f  Mfrag/f  ns/frag  mesh ms/f  instr')
        for h, (ms, mf, mesh) in sorted(fs.items(), key=lambda kv: -kv[1][0]):
            nsf = ms / mf if mf else 0.0
            print(f'  {h}  {ms / pres:5.2f}  {mf / pres:6.3f}  {nsf:6.2f}  {mesh / pres:6.2f}  {instr.get(h, "-")}')
    vso, vsd = defaultdict(lambda: [0.0, 0.0]), defaultdict(float)
    for w in wins:
        for h, ms, mv in w.get('vso', []):
            vso[h][0] += float(ms); vso[h][1] += float(mv)
        for h, ms, _ in w.get('vs', []):
            vsd[h] += float(ms)
    if vso:
        print('vertex stage  vertex-only ms/f  Kvert/f  ns/vert  draw ms/f  draw - vertex-only')
        for h, (ms, mv) in sorted(vso.items(), key=lambda kv: -kv[1][0]):
            nsv = ms / mv if mv else 0.0
            d = vsd.get(h, 0.0)
            print(f'  {h}  {ms / pres:6.2f}  {mv * 1e3 / pres:7.1f}  {nsv:6.1f}  {d / pres:6.2f}  {(d - ms) / pres:6.2f}')


if __name__ == '__main__':
    main()
