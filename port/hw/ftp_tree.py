"""gow2-hw1: folder trees on the Switch over FTP (GoW1's tools/switch_ftp.py login and connection, imported read only).
usage: python -I ftp_tree.py gettree <sd dir> <local dir>    every file below <sd dir>, same layout
       python -I ftp_tree.py rmtree <sd dir>                 delete every file and folder below and <sd dir> itself
       python -I ftp_tree.py tree <sd dir>                   list files with sizes
Never prints the login."""
import importlib.util
import os
import sys

GOW1_TOOLS = r'C:\Users\lovas\Claude\God Of War\tools'
spec = importlib.util.spec_from_file_location('switch_ftp', os.path.join(GOW1_TOOLS, 'switch_ftp.py'))
sf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sf)


SW = None


def entries(ftp, d):
    # sys-ftpd answers only one LIST per connection: a fresh connection for every listing
    lines = []
    SW.connect()
    SW.ftp.retrlines('LIST ' + sf.sd(d), lines.append)
    out = []
    for line in lines:
        parts = line.split(None, 8)
        if len(parts) < 9 or parts[8] in ('.', '..'):
            continue
        out.append((parts[8], line.startswith('d'), int(parts[4])))
    return out


def walk(ftp, d):
    for name, is_dir, size in entries(ftp, d):
        p = d.rstrip('/') + '/' + name
        if is_dir:
            yield from walk(ftp, p)
            yield p, True, 0
        else:
            yield p, False, size


def fresh():
    # gpu-sh12: every RETR / DELE on a fresh connection too. The first connection (sw below) sat idle while the
    # listings opened their own, and sys-ftpd had dropped it: the RETR after the walk timed out (the traceback after
    # "ACCEPT ok" in console_hw.sh's store pull, port/sh11/c1.log)
    SW.connect()
    return SW.ftp


def main(argv):
    cmd = argv[1]
    host, port, user, password = sf.settings(argv)
    sw = sf.Switch(host, port, user, password)
    global SW
    SW = sf.Switch(host, port, user, password)
    sw.connect()
    ftp = sw.ftp
    try:
        if cmd == 'tree':
            for p, is_dir, size in walk(ftp, argv[2]):
                if not is_dir:
                    print(f'{size:9d} {p}')
        elif cmd == 'gettree':
            root, local = argv[2].rstrip('/'), argv[3]
            n = fails = 0
            for p, is_dir, size in list(walk(ftp, root)):
                if is_dir:
                    continue
                dest = os.path.join(local, *p[len(root):].strip('/').split('/'))
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                # gpu-sh15: through Switch.get (reconnect + retry on a network error, .part then rename): a RETR on a
                # fresh connection still timed out once per pull in port/sh14/m1.log (sys-ftpd sometimes never answers
                # the first RETR after the listings); the retry's new connection gets it
                SW.close()
                try:
                    SW.get(p, dest)
                except sf.Missing as e:
                    print(f'skipped: {e}')
                    continue
                except SystemExit:  # 3 tries failed (sys-ftpd "451" on some store files, port/sh14/m1.log): go on
                    print(f'failed: {p}')
                    fails += 1
                    continue
                n += 1
            print(f'{n} files -> {local}' + (f' ({fails} failed)' if fails else ''))
        elif cmd == 'rmtree':
            root = argv[2].rstrip('/')
            if root.count('/') < 2 or not root.startswith('switch/gow2/'):
                sys.exit('refused: only below switch/gow2/')
            n = 0
            for p, is_dir, size in list(walk(ftp, root)):
                f = fresh()
                (f.rmd if is_dir else f.delete)(sf.sd(p))
                n += 1
            fresh().rmd(sf.sd(root))
            print(f'deleted {root} ({n} entries)')
        else:
            sys.exit(__doc__)
    finally:
        sw.close()
        SW.close()


main(sys.argv)
