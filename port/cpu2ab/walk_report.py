"""sw-cpu2ab (2026-12-25), level walk / thermal stop: one run's log.txt as a timeline per 5 s window: game time, fps
(gs-hw-present full / 5), game-state changes, [cd-native] sectors read (a zone streaming in = a burst while in
gameplay), [switch-power] temperatures + tskin, every [switch-therm] line and error keywords.
usage: python -I walk_report.py <run dir> [min sectors to flag, default 2000]"""
import os
import re
import sys


def kv(ln):
    return dict(re.findall(r'(\w+)=(-?[\d.]+)', ln))


def main(argv):
    d, flag = argv[1], int(argv[2]) if len(argv) > 2 else 2000
    t, present, rows, notes, errs = 0.0, None, [], [], {}
    temp, sect = '', 0
    for ln in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
        if ln.startswith('[gow-perf] t='):
            t = float(kv(ln).get('t', 0))
            rows.append((t, (present or 0) / 5.0, sect, temp))
            present, sect = None, 0
        elif ln.startswith('[gs-hw-present]'):
            present = float(kv(ln).get('full', 0))
        elif ln.startswith('[cd-native] window='):
            sect += int(kv(ln).get('sectors', 0))
        elif ln.startswith('[switch-power] t='):
            m = re.search(r'bat ([\d.-]+) C \d+ mV \| soc ([\d.-]+) C pcb ([\d.-]+) C(?: tskin ([\d.-]+) C)?', ln)
            if m:
                temp = f'soc {m[2]} pcb {m[3]} bat {m[1]}' + (f' tskin {m[4]}' if m[4] else '')
        elif ln.startswith('[switch-therm]') or ('game state' in ln and ln.startswith('[gow2-save]')):
            notes.append((t, ln.strip()[:200]))
        elif ln.startswith('[switch] exit') or 'exiting' in ln or ln.startswith('[switch-power] summary'):
            notes.append((t, ln.strip()[:200]))
        for key in ('OUT OF BUFFERS', 'allocation failed', 'out of memory', 'assert', 'fatal', 'panic', 'abort', 'crash'):
            if key in ln:
                errs[key] = errs.get(key, 0) + 1
    print(f'{d}: {len(rows)} windows, last t={t:.0f} s')
    for x in notes:
        print(f'  t~{x[0]:.0f} {x[1]}')
    print('t s | fps | sectors | temps (last meter line)')
    for i, (tt, fps, s, tp) in enumerate(rows):
        if s >= flag or i % 12 == 0 or fps < 25:
            print(f'{tt:6.0f} | {fps:5.1f} | {s:6d}{" <-- burst" if s >= flag else ""} | {tp}')
    print('errors:', errs or 'none')


if __name__ == '__main__':
    main(sys.argv)
