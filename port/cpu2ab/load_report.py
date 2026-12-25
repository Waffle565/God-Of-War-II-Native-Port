"""sw-cpu2ab (2026-12-25), long run part 2: loads and memory figures from one run's log.txt.
Each load = a game state path that ends in 9 -> 11 (level load -> gameplay); its kind from the state before it:
14 -> 9 death + continue, 12 -> 9 pause-menu checkpoint restart, 12 -> 1 ... 5 -> 6 -> 9 quit to the title + Load,
3 -> 5 the first Load from the title. Load time = from leaving gameplay / pause / death screen (the menu choice made)
to 9 -> 11 for restarts and deaths; for a title Load, from 3 -> 5 (slot picked) to 9 -> 11.
Memory at each load end: the last [gs-dk-img] (image pool: chunks, used_kb, slots, free_slots) and [gs-dk] textures
before it; plus fps per 5 min and error lines. usage: python load_report.py <run dir>"""
import os
import re
import sys


def kv(ln):
    return dict(re.findall(r'(\w+)=(-?[\d.]+)', ln))


def main(argv):
    d = argv[1]
    st_t, prev, img, tex, perf_t, present = None, [], {}, '-', 0.0, None
    loads, fps, errs = [], [], {}
    for ln in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
        if ln.startswith('[gow-perf] t='):
            perf_t = float(kv(ln).get('t', 0))
            if present is not None:
                fps.append((perf_t, present / 5.0))
            present = None
        elif ln.startswith('[gs-hw-present]'):
            present = float(kv(ln).get('full', 0))
        elif ln.startswith('[gs-dk-img]'):
            img = kv(ln)
        elif ln.startswith('[gs-dk] draws='):
            tex = kv(ln).get('textures', '-')
        elif 'game state' in ln and ln.startswith('[gow2-save]'):
            m = re.search(r't=([\d.]+) game state (\d+) -> (\d+)', ln)
            if not m:
                continue
            t, a, b = float(m[1]), int(m[2]), int(m[3])
            prev.append((t, a, b))
            if a == 9 and b == 11:
                path = [x for x in prev[-6:]]
                kinds = [(x[1], x[2]) for x in path]
                if (14, 9) in kinds:
                    kind, t0 = 'death', next(x[0] for x in path if (x[1], x[2]) == (14, 9))
                elif (12, 9) in kinds:
                    kind, t0 = 'restart', next(x[0] for x in path if (x[1], x[2]) == (12, 9))
                elif (12, 1) in kinds:
                    kind, t0 = 'quit+load', next(x[0] for x in path if (x[1], x[2]) == (3, 5))
                else:
                    kind, t0 = 'first load', next((x[0] for x in path if (x[1], x[2]) == (3, 5)), t)
                loads.append((t, kind, t - t0, img.get('chunks', '-'), img.get('used_kb', '-'), img.get('slots', '-'),
                              img.get('free_slots', '-'), tex))
                prev = []
        for key in ('OUT OF BUFFERS', 'allocation failed', 'out of memory', 'assert', 'fatal', 'panic', 'abort'):
            if key in ln:
                errs[key] = errs.get(key, 0) + 1
    print(f'{d}: {len(loads)} loads')
    print('| # | game t (min) | kind | load s | img chunks | img used KB | img slots | free slots | textures |')
    print('|---|---|---|---|---|---|---|---|---|')
    for i, x in enumerate(loads, 1):
        print(f'| {i} | {x[0] / 60:.1f} | {x[1]} | {x[2]:.1f} | {x[3]} | {x[4]} | {x[5]} | {x[6]} | {x[7]} |')
    by = {}
    for x in loads:
        by.setdefault(x[1], []).append(x[2])
    print('load time by kind: ' + ', '.join(f'{k} n={len(v)} mean {sum(v) / len(v):.1f} s max {max(v):.1f} s' for k, v in by.items()))
    end = fps[-1][0] if fps else 0
    b, rows = 0.0, []
    while b < end:
        w = [f for t, f in fps if b < t <= b + 300]
        if w:
            rows.append(f'{b / 60:.0f}-{(b + 300) / 60:.0f}: {sum(w) / len(w):.1f} (min {min(w):.1f})')
        b += 300
    print('fps per 5 min: ' + '; '.join(rows))
    print('error keywords: ' + (', '.join(f'{k} {v}' for k, v in errs.items()) or 'none'))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
