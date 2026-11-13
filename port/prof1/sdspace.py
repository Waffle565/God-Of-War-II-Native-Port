"""gow2-prof1: SD space report over FTP (coordinator rule 2026-11-13: report SD free space and the size of the game's
log files). Prints the size of every file below switch/gow2 by top-level entry, the log files' size, and tries the
FTP free-space commands (AVBL, SITE DF / FREE, STAT /); sys-ftpd may answer none of them, then it says so.
Never prints the host or the credentials. usage: python -I sdspace.py"""
import ftplib
import importlib.util
import os
import re
import sys

spec = importlib.util.spec_from_file_location('ftp_tree_sf', r'C:\Users\lovas\Claude\God Of War\tools\switch_ftp.py')
sf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sf)
host, port, user, password = sf.settings(sys.argv)


def clean(text):
    return re.sub(r'\d{1,3}(\.\d{1,3}){3}(:\d+)?', '<ip>', str(text))[:200]


def listing(d):
    sw = sf.Switch(host, port, user, password)  # sys-ftpd: one LIST per connection
    sw.connect()
    lines = []
    try:
        sw.ftp.retrlines('LIST ' + sf.sd(d), lines.append)
    finally:
        sw.close()
    out = []
    for line in lines:
        p = line.split(None, 8)
        if len(p) >= 9 and p[8] not in ('.', '..'):
            out.append((p[8], line.startswith('d'), int(p[4])))
    return out


def size(d):
    t = 0
    for name, is_dir, n in listing(d):
        t += size(d + '/' + name) if is_dir else n
    return t


top = {}
for name, is_dir, n in listing('switch/gow2'):
    top[name] = size('switch/gow2/' + name) if is_dir else n
print('switch/gow2: ' + ', '.join(f'{k} {v / 1048576:.2f} MB' for k, v in sorted(top.items())) +
      f'; total {sum(top.values()) / 1048576:.2f} MB')
logs = sum(v for k, v in top.items() if k.startswith('log') or k == 'logs')
print(f'logs (log*.txt, logs/): {logs / 1048576:.2f} MB')
sw = sf.Switch(host, port, user, password)
sw.connect()
answered = False
for cmd in ('AVBL /', 'SITE DF', 'SITE FREE', 'STAT /'):
    try:
        r = sw.ftp.sendcmd(cmd)
        print(f'{cmd}: {clean(r)}')
        answered = True
    except (ftplib.Error, OSError, EOFError) as e:
        print(f'{cmd}: not supported ({clean(e)[:60]})')
        try:
            sw.connect()
        except (ftplib.Error, OSError, EOFError):
            break
sw.close()
if not answered:
    print('SD free space: sys-ftpd reports none (no free-space command answered)')
