"""sw-cpu2ab (2026-12-25, coordinator's extra task): READ-ONLY copy of the users' Switch saves to the PC.
Remote commands used: LIST, MDTM (falls back to the LIST date), RETR only (GoW1's tools/switch_ftp.py login, through
port/hw/redact_run.py). Never writes, renames or deletes anything on the console.
Every file below <sd dir> is downloaded twice (pass 1 -> <dest>, pass 2 -> <dest>/../.verify_<name>, then removed);
manifest.txt in <dest>: relative path, size, remote mtime, md5; the md5s of both passes must match.
usage: python -I save_backup.py <sd dir> <dest dir> [top-level names to keep, comma separated, * = prefix]"""
import hashlib
import importlib.util
import os
import shutil
import time
import sys

GOW1_TOOLS = r'C:\Users\lovas\Claude\God Of War\tools'
spec = importlib.util.spec_from_file_location('switch_ftp', os.path.join(GOW1_TOOLS, 'switch_ftp.py'))
sf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sf)


def listing(sw, d):
    for k in range(4):  # sys-ftpd answers one LIST per connection; a 451 / reset right after a session: retry
        try:
            sw.connect()
            lines = []
            sw.ftp.retrlines('LIST ' + sf.sd(d), lines.append)
            break
        except Exception:
            sw.close()
            if k == 3:
                raise
            time.sleep(5 * (k + 1))
    out = []
    for ln in lines:
        p = ln.split(None, 8)
        if len(p) < 9 or p[8] in ('.', '..'):
            continue
        out.append((p[8], ln.startswith('d'), int(p[4]), ' '.join(p[5:8])))
    return out


def walk(sw, d):
    for name, is_dir, size, date in listing(sw, d):
        p = d.rstrip('/') + '/' + name
        if is_dir:
            yield from walk(sw, p)
        else:
            yield p, size, date


def mdtm(sw, p, fallback):
    try:
        sw.connect()
        r = sw.ftp.sendcmd('MDTM ' + sf.sd(p))
        return r.split()[-1] if r.startswith('213') else fallback
    except Exception:  # MDTM not supported by sys-ftpd: the LIST date
        return fallback


def md5(f):
    h = hashlib.md5()
    with open(f, 'rb') as fh:
        for b in iter(lambda: fh.read(1 << 20), b''):
            h.update(b)
    return h.hexdigest()


def pull(sw, files, root, dest):
    for p, _, _ in files:
        out = os.path.join(dest, *p[len(root):].strip('/').split('/'))
        os.makedirs(os.path.dirname(out), exist_ok=True)
        for k in range(4):  # sys-ftpd resets some RETRs (10054 / 451): Switch.get's 3 tries, then up to 3 more rounds
            sw.close()
            try:
                sw.get(p, out)
                break
            except SystemExit as e:
                print(f'retry {k + 1}: {p}: {e}')
                if k == 3:
                    raise
                time.sleep(15)


def main(argv):
    root, dest = argv[1].rstrip('/'), argv[2]
    host, port, user, password = sf.settings(argv)
    sw = sf.Switch(host, port, user, password)
    try:
        keep = argv[3].split(',') if len(argv) > 3 else None
        ok = lambda rel: keep is None or any(rel.split('/')[0] == k or (k.endswith('*') and rel.split('/')[0].startswith(k[:-1])) for k in keep)  # noqa: E731
        files = [f for f in walk(sw, root) if ok(f[0][len(root):].strip('/'))]
        times = {p: mdtm(sw, p, date) for p, _, date in files}
        os.makedirs(dest, exist_ok=True)
        pull(sw, files, root, dest)
        ver = os.path.join(os.path.dirname(dest.rstrip('/\\')), '.verify_' + os.path.basename(dest.rstrip('/\\')))
        pull(sw, files, root, ver)
    finally:
        sw.close()
    bad, total, rows = 0, 0, []
    for p, size, _ in files:
        rel = p[len(root):].strip('/')
        a = os.path.join(dest, *rel.split('/')); b = os.path.join(ver, *rel.split('/'))
        ma, mb = md5(a), md5(b); sz = os.path.getsize(a)
        if ma != mb or sz != size:
            bad += 1
        total += sz
        rows.append(f'{rel}\t{sz}\t{times[p]}\t{ma}' + ('' if ma == mb and sz == size else f'\tMISMATCH pass2 {mb} remote size {size}'))
    with open(os.path.join(dest, 'manifest.txt'), 'w', encoding='utf-8', newline='\n') as fh:
        fh.write(f'# read-only copy of sdmc:/{root} (LIST / MDTM / RETR only), downloaded twice, md5 compared\n')
        fh.write('# relative path\tsize\tremote mtime\tmd5\n')
        fh.write('\n'.join(rows) + '\n')
    shutil.rmtree(ver)
    print(f'{root}: {len(files)} files, {total} bytes, pass1 == pass2 md5 and remote size: {"ok" if not bad else f"{bad} MISMATCH"}')
    sys.exit(1 if bad else 0)


main(sys.argv)
