#!/usr/bin/env python3
"""gow2-iopn6: summary of a console check folder (console_snd6.sh): per run interpreted / missing_audible windows,
movie pictures, save states, fight fps (presents per 5 s window of [gs-dk], the last N windows of run1), batches.
usage: con_sum.py <folder> [fight windows, default 34]"""
import os
import re
import sys

d = sys.argv[1]
nwin = int(sys.argv[2]) if len(sys.argv) > 2 else 34
for run in ('runM', 'run1', 'run2'):
    p = os.path.join(d, run, 'log.txt')
    if not os.path.exists(p):
        print(run, 'no log')
        continue
    t = open(p, encoding='latin-1').read()
    interp = re.findall(r'interpreted=(\d+)', t)
    miss = re.findall(r'missing_audible=(\d+)', t)
    print('%s: windows %d, interpreted != 0: %d, missing_audible != 0: %d (max %s)' % (
        run, len(interp), sum(1 for x in interp if x != '0'), sum(1 for x in miss if x != '0'),
        max((int(x) for x in miss), default=0)))
    m = re.findall(r'\[MPEG:wait\].*?served=(\d+) ended=(\d+)', t)
    if m:
        print('  movie: served %s ended %s' % m[-1])
    s = re.findall(r'game state (\d+) -> (\d+)', t)
    if s:
        print('  states: ' + ' '.join('%s->%s' % x for x in s))
    b = re.findall(r'\[snd989-batch\][^\n]*', t)
    if b:
        print('  ' + b[-1])
    c = re.findall(r'compiled 989nomid_irx=(\d+)', t)
    if c:
        print('  compiled 989NOMID per window avg %.3f M' % (sum(map(int, c)) / len(c) / 1e6))
    if run == 'run1':
        pr = [int(x) / 5.0 for x in re.findall(r'\[gs-dk\] draws=\d+ submits=\d+ presents=(\d+)', t)][-nwin:]
        if pr:
            print('  fight fps avg %.1f (%.1f-%.1f, %d windows)' % (sum(pr) / len(pr), min(pr), max(pr), len(pr)))
    if re.search(r'989 ERROR|Exception|abort', t):
        print('  ERROR lines:', re.findall(r'[^\n]*(?:989 ERROR|Exception|abort)[^\n]*', t)[:3])
