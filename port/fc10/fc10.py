"""gow2-fc10: helper of port/fc10/run.sh (the full fullcheck suite on comb10) and its watcher.
usage (FC_OUT must point at port/fc10/fc, as run.sh sets it):
  python port/fc10/fc10.py next              first item (fullcheck order) without a result in the comb10 state, or nothing
  python port/fc10/fc10.py rx <id>           the --only regex that matches exactly that item
  python port/fc10/fc10.py status <id>       its status in the comb10 state ('-' = none)
  python port/fc10/fc10.py drop <id>         remove its record (run.sh: the item ran across a pause -> redo it)
  python port/fc10/fc10.py slowmenu <id>     1 when it is UNREACHED and its menu ran < 40 fps (load artefact: redo)
  python port/fc10/fc10.py giveup <id> <n>   record UNREACHED 'fc10: no result after <n> attempts' (no endless loop)
  python port/fc10/fc10.py needp2 <id>       1 when the item would need a NEW PCSX2 reference run (level / boss with a
      start locator = card reach, no 6 frames in port/pcsx2cmp/runs/FC_<run>), else 0 (warp items have no PCSX2 side)
  python port/fc10/fc10.py unchecked <id>    record UNCHECKED (never PASS: run.sh with port/fc10/nop2.req, PCSX2 not
      usable while the user is at the PC) + a line in port/fc10/unchecked.txt = the rerun queue for when the user is away
  python port/fc10/fc10.py watch             the watcher (docs/fullcheck.md "comb10 full suite"): every 30 s, each newly
      finished comb10 item -> port/fc10/results.txt; an item that PASSED in the comb8 partial suite
      (port/fullcheck/results_comb8_partial/comb8_items.json) and is not PASS now -> one ALERT line in port/fc10/alerts.txt
      and on stdout at once. Exits after run.sh's FC10_DONE / FC10_STOPPED line in port/fc10/progress.txt.
"""
import glob, json, os, re, sys, time

H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
FC = os.path.join(ROOT, 'port', 'fullcheck')
os.environ.setdefault('FC_OUT', os.path.join(H, 'fc'))
STATE = os.path.join(os.path.abspath(os.environ['FC_OUT']), 'state.json')
C8 = os.path.join(FC, 'results_comb8_partial', 'comb8_items.json')


def load(p):
    for _ in range(5):  # save_state replaces the file atomically; retry a read that races it anyway
        try:
            return json.load(open(p)) if os.path.exists(p) else {}
        except (ValueError, OSError):
            time.sleep(1)
    return {}


def save(st):
    tmp = STATE + '.tmp'
    json.dump(st, open(tmp, 'w'), indent=1)
    os.replace(tmp, STATE)


def ids():
    sys.path.insert(0, FC)
    import fullcheck  # noqa: E402  (FC_OUT is read at import)
    return [i['id'] for i in fullcheck.items()]


def slug(s):
    return re.sub(r'[^A-Za-z0-9]+', '_', s)


def watch():
    c8 = load(C8)
    seen = set()
    res = os.path.join(H, 'results.txt')
    al = os.path.join(H, 'alerts.txt')
    prog = os.path.join(H, 'progress.txt')
    if os.path.exists(res):  # a restarted watcher does not report the same items again
        seen = {l.split()[0] for l in open(res) if l.strip()}
    while True:
        done = os.path.exists(prog) and re.search(r'FC10_(DONE|STOPPED)', open(prog).read())
        st = load(STATE)
        for iid, r in st.items():
            if iid in seen or 'status' not in r:
                continue
            seen.add(iid)
            old = c8.get(iid, {}).get('status', '-')
            notes = '; '.join(r.get('notes', []))[:160]
            rd = os.path.join(os.path.dirname(STATE), 'runs')
            logs = sorted(glob.glob(os.path.join(rd, slug(iid), 'run.log')) + glob.glob(os.path.join(rd, slug(iid) + '_*', 'run.log')))
            log = ' '.join(l.replace('\\', '/') for l in logs) or os.path.join(rd, slug(iid)).replace('\\', '/') + ' (no run.log)'
            # the suite judges pictures (+ crash / hang / unreached / IRX / VU1 counters); fps is only a hang sign and is
            # measured while other jobs run on the PC: marked dirty (coordinator 2026-12-24)
            fps = (r.get('metrics') or {}).get('fps_mean')
            line = '%s comb10 %s comb8 %s | %s | fps %s (dirty) | %s' % (iid, r['status'], old, notes, fps, log)
            with open(res, 'a') as f:
                f.write(line + '\n')
            if old == 'PASS' and r['status'] not in ('PASS', 'UNCHECKED'):
                a = 'ALERT %s %s' % (time.strftime('%Y-%m-%d %H:%M:%S'), line)
                with open(al, 'a') as f:
                    f.write(a + '\n')
                print(a, flush=True)
        if done:
            print('WATCH_END %s: %d items, alerts %d' % (done.group(0), len(seen),
                  sum(1 for _ in open(al)) if os.path.exists(al) else 0), flush=True)
            return
        time.sleep(30)


def main():
    a = sys.argv[1:]
    cmd = a[0] if a else ''
    if cmd == 'watch':
        return watch()
    st = load(STATE)
    if cmd == 'next':
        for i in ids():
            if i not in st:
                print(i)
                return
    elif cmd == 'rx':
        print('^' + re.escape(a[1]) + '$')
    elif cmd == 'status':
        print(st.get(a[1], {}).get('status', '-'))
    elif cmd == 'drop':
        st.pop(a[1], None)
        save(st)
    elif cmd == 'needp2':
        sys.path.insert(0, FC)
        import fullcheck  # noqa: E402
        it = {i['id']: i for i in fullcheck.items()}[a[1]]
        d = os.path.join(ROOT, 'port', 'pcsx2cmp', 'runs', 'FC_' + slug(a[1]))
        print(1 if it['kind'] in ('level', 'boss') and it.get('start') and len(glob.glob(os.path.join(d, 'g_*.png'))) < 6 else 0)
    elif cmd == 'unchecked':
        st[a[1]] = {'id': a[1], 'kind': a[1].split(':')[0], 'status': 'UNCHECKED',
                    'notes': ['fc10: not run, needs a new PCSX2 reference (PCSX2 off while the user is at the PC): rerun queue port/fc10/unchecked.txt'],
                    't': time.strftime('%Y-%m-%d %H:%M')}
        save(st)
        with open(os.path.join(H, 'unchecked.txt'), 'a') as f:
            f.write(a[1] + '\n')
    elif cmd == 'slowmenu':  # 1: the item is UNREACHED and its menu (fps lines up to 55 s) ran below 40 fps on average
        r = st.get(a[1], {})
        lg = os.path.join(os.path.dirname(STATE), 'runs', slug(a[1]), 'run.log')
        v = []
        if os.path.exists(lg):
            for l in open(lg, errors='replace'):
                m = re.search(r'\[gow2-fps\] t=([0-9.]+) fps=([0-9.]+)', l)
                if m and float(m.group(1)) <= 55:
                    v.append(float(m.group(2)))
        print(1 if r.get('status') == 'UNREACHED' and v and sum(v) / len(v) < 40 else 0)
    elif cmd == 'giveup':
        st[a[1]] = {'id': a[1], 'kind': a[1].split(':')[0], 'status': 'UNREACHED',
                    'notes': ['fc10: no result after %s attempts (harness)' % a[2]], 't': time.strftime('%Y-%m-%d %H:%M')}
        save(st)
    else:
        print(__doc__)


if __name__ == '__main__':
    main()
