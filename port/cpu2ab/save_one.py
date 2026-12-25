"""sw-cpu2ab (2026-12-25): READ-ONLY save backup, one file per FTP connection (the slow path for a sys-ftpd that resets
transfers). Remote commands: LIST, MDTM, RETR, SYST only (GoW1's tools/switch_ftp.py login; run it through
port/hw/redact_run.py). Never writes, renames or deletes anything on the console.
Each file: fresh connection, RETR, quit; up to TRIES attempts with growing pauses; every failure is printed with the
exact error and bytes received vs the LIST size. Pass 2 downloads every file again to <dest>/../.verify_<name>; the md5s
must match (and match the LIST size). manifest.txt in <dest>: relative path, size, remote mtime, md5.
VERIFY=<manifest.txt>: read-back only: <dest> is a scratch folder; each file downloaded once, size + md5 compared
with the manifest, new / missing files count as changes; exit 0 unchanged, 3 changed (port/cpu2ab/save_verify.sh).
LIST_ONLY=1: only the LIST manifest list_manifest.txt (the 1.2 GB lang/ tree is regenerable game data; see
docs/storage.md).
usage: python -I save_one.py <sd dir> <dest dir> [top-level names to keep, comma separated]"""
import ftplib
import hashlib
import importlib.util
import os
import re
import shutil
import sys
import time

spec = importlib.util.spec_from_file_location('switch_ftp', r'C:\Users\lovas\Claude\God Of War\tools\switch_ftp.py')
sf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sf)
TRIES = 3
PAUSES = (20, 60, 120)  # seconds before attempts 2, 3 (and between list retries)


def clean(text):
    return re.sub(r'\d{1,3}(\.\d{1,3}){3}(:\d+)?', '<ip>', str(text))[:300]


def session(sw):
    sw.connect()
    return sw.ftp


def listing(sw, d):
    for k in range(TRIES):
        try:
            lines = []
            session(sw).retrlines('LIST ' + sf.sd(d), lines.append)
            sw.close()
            break
        except Exception as e:
            sw.close()
            print(f'  LIST {d} attempt {k + 1} failed: {type(e).__name__}: {clean(e)}', flush=True)
            if k == TRIES - 1:
                raise
            time.sleep(PAUSES[k])
    out = []
    for ln in lines:
        p = ln.split(None, 8)
        if len(p) >= 9 and p[8] not in ('.', '..'):
            out.append((p[8], ln.startswith('d'), int(p[4]), ' '.join(p[5:8])))
    return out


def walk(sw, d, keep=None):  # keep: top-level names to enter / yield (None = all); the 732-file lang/ is never walked then
    for name, is_dir, size, date in listing(sw, d):
        if keep is not None and name not in keep:
            continue
        p = d.rstrip('/') + '/' + name
        if is_dir:
            yield from walk(sw, p)
        else:
            yield p, size, date


def mdtm(sw, p, fallback):
    try:
        r = session(sw).sendcmd('MDTM ' + sf.sd(p))
        return r.split()[-1] if r.startswith('213') else fallback
    except Exception:
        return fallback
    finally:
        sw.close()


def fetch(sw, p, size, out):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    for k in range(TRIES):
        got = [0]
        try:
            with open(out, 'wb') as fh:
                def sink(b):
                    fh.write(b); got[0] += len(b)
                session(sw).retrbinary('RETR ' + sf.sd(p), sink)
            sw.close()
            if got[0] == size:
                return
            print(f'  RETR {p} attempt {k + 1}: short, {got[0]} of {size} bytes', flush=True)
        except Exception as e:
            sw.close()
            print(f'  RETR {p} attempt {k + 1} failed: {type(e).__name__}: {clean(e)}; {got[0]} of {size} bytes',
                  flush=True)
        if k < TRIES - 1:
            time.sleep(PAUSES[k])
    raise RuntimeError(f'{p}: no complete copy after {TRIES} attempts')


def md5(f):
    h = hashlib.md5()
    with open(f, 'rb') as fh:
        for b in iter(lambda: fh.read(1 << 20), b''):
            h.update(b)
    return h.hexdigest()


def verify(sw, files, rel, manifest, tmp):
    want = {}
    for ln in open(manifest, encoding='utf-8'):
        if ln.startswith('#') or not ln.strip():
            continue
        f = ln.rstrip('\n').split('\t')
        want[f[0]] = (int(f[1]), f[3])
    have = {rel(p): (p, s) for p, s, _ in files}
    bad = [f'new file {r}' for r in sorted(set(have) - set(want))] + [f'missing {r}' for r in sorted(set(want) - set(have))]
    for r in sorted(set(have) & set(want)):
        p, s = have[r]
        if s != want[r][0]:
            bad.append(f'size {r}: {s} vs {want[r][0]}'); continue
        out = os.path.join(tmp, *r.split('/'))
        fetch(sw, p, s, out)
        m = md5(out)
        if m != want[r][1]:
            bad.append(f'md5 {r}: {m} vs {want[r][1]}')
        time.sleep(2)
    shutil.rmtree(tmp, ignore_errors=True)
    for b in bad:
        print('  CHANGED ' + b, flush=True)
    print(f'USER SAVES {"UNCHANGED" if not bad else "CHANGED"}: {len(want)} files of {os.path.basename(os.path.dirname(manifest))} ({manifest.split("GoW-Saves-Backup")[-1]})', flush=True)
    return 0 if not bad else 3


def main(argv):
    root, dest = argv[1].rstrip('/'), argv[2].rstrip('/\\')
    keep = argv[3].split(',') if len(argv) > 3 else None
    host, port, user, password = sf.settings(argv[:1])
    sw = sf.Switch(host, port, user, password)
    try:
        ftp = session(sw)
        print(f'server: {clean(ftp.getwelcome())} | SYST {clean(ftp.sendcmd("SYST"))}', flush=True)
    except Exception as e:
        print(f'server banner: {type(e).__name__}: {clean(e)}', flush=True)
    finally:
        sw.close()
    rel = lambda p: p[len(root):].strip('/')  # noqa: E731
    files = list(walk(sw, root, keep))
    names = ', '.join(f'{rel(p)}({s})' for p, s, _ in files)
    print(f'{root}: {len(files)} files listed: ' + (names if len(files) <= 20 else names[:300] + ' ...'), flush=True)
    if os.environ.get('VERIFY'):  # read-back of the user's saves against a backup manifest (one download, md5)
        sys.exit(verify(sw, files, rel, os.environ['VERIFY'], dest))
    if os.environ.get('LIST_ONLY'):  # LIST manifest only (sizes + LIST dates), nothing downloaded
        os.makedirs(dest, exist_ok=True)
        with open(os.path.join(dest, 'list_manifest.txt'), 'w', encoding='utf-8', newline='\n') as fh:
            fh.write(f'# LIST of sdmc:/{root} (not downloaded): relative path, size, LIST date\n')
            fh.write('\n'.join(f'{rel(p)}\t{s}\t{d}' for p, s, d in files) + '\n')
        print(f'{root}: {len(files)} files, {sum(s for _, s, _ in files)} bytes listed (LIST_ONLY)', flush=True)
        return
    times = {p: mdtm(sw, p, date) for p, _, date in files}
    ver = os.path.join(os.path.dirname(dest), '.verify_' + os.path.basename(dest))
    for base in (dest, ver):
        for p, size, _ in files:
            fetch(sw, p, size, os.path.join(base, *rel(p).split('/')))
            time.sleep(2)  # let sys-ftpd settle between connections
    bad, total, rows = 0, 0, []
    for p, size, _ in files:
        a = os.path.join(dest, *rel(p).split('/')); b = os.path.join(ver, *rel(p).split('/'))
        ma, mb, sz = md5(a), md5(b), os.path.getsize(a)
        good = ma == mb and sz == size
        bad += not good; total += sz
        rows.append(f'{rel(p)}\t{sz}\t{times[p]}\t{ma}' + ('' if good else f'\tMISMATCH pass2 {mb} remote size {size}'))
    with open(os.path.join(dest, 'manifest.txt'), 'w', encoding='utf-8', newline='\n') as fh:
        fh.write(f'# read-only copy of sdmc:/{root} (LIST / MDTM / RETR, one file per connection), downloaded twice, md5 compared\n')
        fh.write('# relative path\tsize\tremote mtime\tmd5\n')
        fh.write('\n'.join(rows) + '\n')
    shutil.rmtree(ver)
    print(f'{root}: {len(files)} files, {total} bytes, pass1 == pass2 md5 and remote size: {"ok" if not bad else f"{bad} MISMATCH"}',
          flush=True)
    sys.exit(1 if bad else 0)


main(sys.argv)
