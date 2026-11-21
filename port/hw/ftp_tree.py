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
            n = 0
            for p, is_dir, size in walk(ftp, root):
                if is_dir:
                    continue
                dest = os.path.join(local, *p[len(root):].strip('/').split('/'))
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                with open(dest, 'wb') as f:
                    ftp.retrbinary('RETR ' + sf.sd(p), f.write)
                n += 1
            print(f'{n} files -> {local}')
        elif cmd == 'rmtree':
            root = argv[2].rstrip('/')
            if root.count('/') < 2 or not root.startswith('switch/gow2/'):
                sys.exit('refused: only below switch/gow2/')
            n = 0
            for p, is_dir, size in walk(ftp, root):
                (ftp.rmd if is_dir else ftp.delete)(sf.sd(p))
                n += 1
            ftp.rmd(sf.sd(root))
            print(f'deleted {root} ({n} entries)')
        else:
            sys.exit(__doc__)
    finally:
        sw.close()


main(sys.argv)
