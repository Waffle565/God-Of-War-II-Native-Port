"""sw-cpu2ab (2026-12-25): READ-ONLY SD report over FTP (LIST and the free-space queries FEAT / AVBL / STAT only;
nothing written, renamed or deleted). Prints one level of each folder given (files with sizes, folders with their
recursive size when the walk answers, else '?'), then the answers to the free-space queries (sys-ftpd may answer none).
Never prints the host or the credentials (run it through port/hw/redact_run.py anyway).
usage: python -I sd_report.py <sd dir>...   (+<sd dir>: entries of each child, flags/ expanded; -<sd dir>: one level, no folder sizes)"""
import importlib.util
import re
import sys
import time

spec = importlib.util.spec_from_file_location('switch_ftp', r'C:\Users\lovas\Claude\God Of War\tools\switch_ftp.py')
sf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sf)
host, port, user, password = sf.settings(sys.argv)
sw = sf.Switch(host, port, user, password)


def clean(text):
    return re.sub(r'\d{1,3}(\.\d{1,3}){3}(:\d+)?', '<ip>', str(text))[:300]


def listing(d):
    for k in range(4):  # a 451 / reset right after a session: retry
        try:
            sw.connect()
            lines = []
            sw.ftp.retrlines('LIST ' + sf.sd(d), lines.append)
            sw.close()
            break
        except Exception:
            sw.close()
            if k == 3:
                raise
            time.sleep(5 * (k + 1))
    out = []
    for ln in lines:
        p = ln.split(None, 8)
        if len(p) >= 9 and p[8] not in ('.', '..'):
            out.append((p[8], ln.startswith('d'), int(p[4]), ' '.join(p[5:8])))
    return out


def rsize(d, depth=0):
    if depth > 6:
        raise RuntimeError('deep')
    n = files = 0
    for name, is_dir, sz, _ in listing(d):
        if is_dir:
            a, b = rsize(d + '/' + name, depth + 1); n += a; files += b
        else:
            n += sz; files += 1
    return n, files


def tree2(d):  # one line per child: its entries, and the entries of a flags/ folder
    print(f'== {d} (entries per child)')
    for name, is_dir, sz, _ in listing(d):
        if not is_dir:
            print(f'  file {sz:13d} {name}'); continue
        try:
            kids = listing(d + '/' + name)
            parts = []
            for k, kd, ks, _ in kids:
                if kd and k == 'flags':
                    parts.append('flags/[' + ','.join(x[0] for x in listing(d + '/' + name + '/flags')) + ']')
                else:
                    parts.append(k + ('/' if kd else f'({ks})'))
            print(f'  {name}: ' + ' '.join(parts))
        except Exception as e:
            print(f'  {name}: listing failed ({clean(e)[:60]})')


for d in sys.argv[1:]:
    if d.startswith('+'):
        try:
            tree2(d[1:])
        except Exception as e:
            print(f'== {d[1:]}: listing failed ({clean(e)[:80]})')
        continue
    flat = d.startswith('-'); d = d.lstrip('-')
    print(f'== {d or "/"}')
    try:
        ents = listing(d)
    except Exception as e:
        print(f'  listing failed: {clean(e)}'); continue
    for name, is_dir, sz, date in ents:
        if is_dir and flat:
            print(f'  dir  {date}  {name}/')
        elif is_dir:
            try:
                n, f = rsize(d.rstrip('/') + '/' + name)
                print(f'  dir  {n:13d} {f:5d} files  {name}/')
            except Exception as e:
                print(f'  dir  {"?":>13} {"?":>5}        {name}/  ({clean(e)[:60]})')
        else:
            print(f'  file {sz:13d}  {date}  {name}')
for cmd in ('FEAT', 'AVBL', 'STAT'):
    try:
        sw.connect()
        print(f'{cmd}: {clean(sw.ftp.sendcmd(cmd))}')
    except Exception as e:
        print(f'{cmd}: no answer ({clean(e)[:120]})')
    finally:
        sw.close()
