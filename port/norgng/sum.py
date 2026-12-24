"""nor-gng: sum the GOW_NORGNG census of one PC run (docs/optimize-plan.md s. 13.8).
usage: python port/norgng/sum.py <run.log> [from_s] [to_s]
  from_s default: the census t of the first window that ends >= 15 s after 'game state -> 11' (gameplay), mapped by
  the log order (census t starts at the first VIF1 chain, a few s after the process); to_s default: end.
Prints per kind (runs >= 0.5 % of all): runs / frame, skippable % (trap), skippable by content %, the reasons; faults
per s and per frame, hot pages, top pages and writers over the window."""
import collections, re, sys

log = sys.argv[1]
lines = open(log, encoding='utf-8', errors='replace').read().splitlines()
KIND = re.compile(r'\[norgng-kind\] t=(\d+) kind=(\d+) (.*)')
FAULT = re.compile(r'\[norgng-fault\] t=(\d+) (.*)')
PAGE = re.compile(r'\[norgng-page\] t=(\d+) guest=(0x[0-9A-F]+) faults=(\d+)')
WR = re.compile(r'\[norgng-writer\] t=(\d+) (.*) faults=(\d+)')
FPS = re.compile(r'\[gow2-fps\] t=([\d.]+) fps=([\d.]+)')
GS11 = re.compile(r'game state \d+ -> 11')

# map: the first census window after gameplay + 15 s (by log position)
gs_line = next((i for i, l in enumerate(lines) if GS11.search(l)), None)
fps_t = [(i, float(m.group(1)), float(m.group(2))) for i, l in enumerate(lines) for m in [FPS.search(l)] if m]
t_from = float(sys.argv[2]) if len(sys.argv) > 2 else None
t_to = float(sys.argv[3]) if len(sys.argv) > 3 else 1e9
if t_from is None:
    if gs_line is None:
        print('no gameplay state 11 in the log'); t_from = 0
    else:
        gs_pt = next((t for i, t, f in fps_t if i > gs_line), 0)  # process t at gameplay (next fps line)
        want = gs_pt + 15
        later = [(i, t) for i, t, f in fps_t if t >= want]
        start_line = later[0][0] if later else gs_line
        t_from = next((float(KIND.search(l).group(1)) for l in lines[start_line:] if KIND.search(l)), 0)
# frames per census window: fps lines inside the census t range, by log position
win_lines = [i for i, l in enumerate(lines) if FAULT.search(l)]
kinds = collections.defaultdict(collections.Counter)
faults = collections.Counter()
pages = collections.Counter()
writers = collections.Counter()
hot_max = 0
tmin, tmax, nwin = None, None, 0
first_line = last_line = None
for i, l in enumerate(lines):
    m = KIND.search(l)
    if m:
        t = float(m.group(1))
        if t_from <= t <= t_to:
            for kv in m.group(3).split():
                k, v = kv.split('=')
                kinds[int(m.group(2))][k] += int(v)
        continue
    m = FAULT.search(l)
    if m:
        t = float(m.group(1))
        if t_from <= t <= t_to:
            nwin += 1
            tmin = t if tmin is None else tmin
            tmax = t
            first_line = i if first_line is None else first_line
            last_line = i
            kv = dict(x.split('=') for x in m.group(2).split())
            for k in ('faults', 'ee', 'other', 'hostwrites', 'reprotect', 'newprot'):
                faults[k] += int(kv[k])
            hot_max = max(hot_max, int(kv['hot']))
            faults['pages_ever'] = int(kv['pages_ever'])
        continue
    m = PAGE.search(l)
    if m and t_from <= float(m.group(1)) <= t_to:
        pages[m.group(2)] += int(m.group(3))
        continue
    m = WR.search(l)
    if m and t_from <= float(m.group(1)) <= t_to:
        writers[m.group(2)] += int(m.group(3))
if not nwin:
    print('no census windows in range'); sys.exit(1)
secs = 10.0 * nwin  # (one window = 10 s; the first in range covers the 10 s before its t)
fr = [f for i, t, f in fps_t if first_line is not None and first_line - 400 <= i <= last_line]
fps = sum(fr) / len(fr) if fr else 60.0
frames = secs * fps
print('%s: census t %.0f..%.0f (%d windows, %.0f s), fps %.1f -> %.0f frames' % (log, tmin - 10, tmax, nwin, secs, fps, frames))
allruns = sum(c['runs'] for c in kinds.values())
print('kind  runs/f   skip%  content%  new%  aged%  dirty%  dynV%  dynRow%  hot%  noStatic%  dirtySameBytes%')
for k in sorted(kinds, key=lambda k: -kinds[k]['runs']):
    c = kinds[k]
    if c['runs'] < 0.005 * allruns:
        continue
    p = lambda x: 100.0 * c[x] / c['runs']
    print('%4d %7.1f  %6.1f  %7.1f  %5.1f  %5.1f  %6.1f  %5.1f  %7.1f  %5.1f  %8.1f  %8.1f' % (
        k, c['runs'] / frames, p('skip'), p('skipContent'), p('new'), p('aged'), p('dirty'), p('dynVertex'), p('dynRow'),
        p('hotPage'), p('noStatic'), p('dirtySameBytes')))
print('faults: %d = %.2f / s = %.3f / frame (ee %d, other threads %d, host writes %d); re-protects %d = %.2f / frame; '
      'new pages %d; pages ever protected %d; hot pages (max in a window) %d' % (
          faults['faults'], faults['faults'] / secs, faults['faults'] / frames, faults['ee'], faults['other'],
          faults['hostwrites'], faults['reprotect'], faults['reprotect'] / frames, faults['newprot'], faults['pages_ever'], hot_max))
print('top pages:', ', '.join('%s:%d' % kv for kv in pages.most_common(10)))
print('top writers:', '; '.join('%s:%d' % kv for kv in writers.most_common(10)))
