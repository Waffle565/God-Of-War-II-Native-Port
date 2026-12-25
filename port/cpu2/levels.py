"""cpu2-chk: the four check modes together on many levels / fights / a movie (OREF needs as many routes as possible).
Uses port/fullcheck/fullcheck.py's reach (warp or start card), pad scripts and run_port.sh (per-run PC lock), with
FCBIN=port/cpu2/bin, FC_OUT=port/cpu2/fc, the GS worker on. usage: python -I port/cpu2/levels.py [item ids...]
Prints one line per item: the last [gs-out-ref] / [vif-plan] / [w1-setup] / [gs-drawcache] counters and BAD lines."""
import os, re, subprocess, sys
H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
os.environ['FC_OUT'] = os.path.join(H, 'fc')
os.environ['FCBIN'] = os.path.join(H, os.environ.get('PCBIN', 'bin'))
sys.path.insert(0, os.path.join(ROOT, 'port', 'fullcheck'))
import fullcheck as fc  # noqa: E402

ITEMS = ['level:RHOD10', 'level:ISLE20', 'level:BOG80', 'level:PEGA50', 'level:PAL17', 'level:SPIR40',
         'level:ATLAS230', 'level:ZEUS10', 'boss:Colossus_of_Rhodes', 'boss:Kraken', 'boss:Theseus',
         'boss:Zeus_Blade_of_Olympus', 'movie:COLOSSUSEYE']
FLAGS = os.environ.get('CPU2_FLAGS', 'GOW_GSOUT_REF=2 GOW_VIF_PLAN=2 GOW_W1_SETUP=2 GOW_GS_DRAWCACHE=2 GOW_PERF_DIAG=1').split()
BASE = ['PS2X_GS_WORKER=1', 'GOW_GS_FINISH_ASINCRONO=1', 'GOW_EE_PACE_STEPS=64']
PAT = re.compile(r'\[(gs-out-ref|vif-plan|w1-setup|gs-drawcache)\] (mode|\S+ mode)')


def larp():
    o = subprocess.run(['tasklist', '/FI', 'IMAGENAME eq larp.exe', '/NH'], capture_output=True, text=True).stdout
    return 'larp.exe' in o.lower()


BASH = r'C:\Program Files\Git\usr\bin\bash.exe'
HW = '/c/Users/lovas/Claude/God Of War II/port/hw'


def window_env():
    """port/hw/pc_window_env.sh pc_window_setup at this launch: (PC_DESKTOP, env words) or None (refused)"""
    r = subprocess.run([BASH, '-lc', 'source "%s/pc_window_env.sh"; pc_window_setup "%s" && echo "$PC_DESKTOP|$WENV"' % (
        HW, os.environ['FCBIN'].replace('\\', '/'))], capture_output=True, text=True)
    if r.returncode or '|' not in r.stdout:
        return None
    d, w = r.stdout.strip().splitlines()[-1].split('|', 1)
    return d, w.split()


GOWDESK = os.path.join(ROOT, 'port', 'hw', 'gowdesk', 'gowdesk.exe')


def watch_start(log):
    for f in (log, log + '.stop'):
        if os.path.exists(f):
            os.remove(f)
    return subprocess.Popen([GOWDESK, 'watch', '1500', log, log + '.stop'], creationflags=0x08000000)


def watch_stop(p, log):
    open(log + '.stop', 'w').close()
    try:
        p.wait(timeout=15)
    except subprocess.TimeoutExpired:
        p.kill()
    os.remove(log + '.stop')
    t = open(log, errors='replace').read() if os.path.exists(log) else ''
    return '\nVISIBLE ' not in '\n' + t and t.rstrip().endswith('visible 0'), t


def one(it):
    we = window_env()
    if we is None:
        print('window rule refused: stop', flush=True)
        raise SystemExit(8)
    os.environ['PC_DESKTOP'] = we[0]  # run_port.sh starts the exe through gowdesk on that hidden desktop
    env = list(BASE) + we[1] + FLAGS
    card, secs, guion, caps = None, 108, fc.LOAD + ',' + fc.PLAY, []
    if it['kind'] in ('level', 'boss'):
        L = it['level']
        if it['start']:
            card = fc.card_for(L, entity=fc.BOSS_SPOT.get(it.get('res')))
        else:
            card = fc.BASECARD
            env.append('GOW_WARP=' + L)
            secs, guion = 124, fc.LOAD + ',' + fc.PLAY.replace('78:', '100:').replace('82:', '104:')
        if it['kind'] == 'boss':
            secs, guion = 182, fc.LOAD + ',' + fc.FIGHT
    else:
        card = fc.BASECARD
        env += ['GOW_MOVIE=' + it['movie'], 'GOW_MOVIE_NOW=1']
        secs, guion = 116, fc.LOAD
    run = 'cpu2_' + fc.slug(it['id'])
    wlog = os.path.join(H, 'watch_%s.log' % run)
    w = watch_start(wlog)
    try:
        rc, out, d = fc.port_run(run, secs, guion, caps, env, card)
    finally:
        ok, wl = watch_stop(w, wlog)
    print('  watcher: ' + (wl.strip().splitlines()[-1] if wl.strip() else 'no log'), flush=True)
    if not ok:
        print('WINDOW VISIBLE: stop\n' + wl, flush=True)
        raise SystemExit(7)
    text = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read() if os.path.exists(os.path.join(d, 'run.log')) else ''
    last = {}
    for l in text.splitlines():
        m = PAT.search(l)
        if m:
            last[m.group(1)] = l.strip()[:260]
    bad = [l.strip()[:200] for l in text.splitlines() if ('BAD' in l or 'differs' in l) and re.search(r'gs-out-ref|vif-plan|w1-setup|drawcache|setchk', l)]
    states = re.findall(r'game state \d+ -> (\d+)', text)
    ex = open(os.path.join(d, 'exit.txt')).read().strip() if os.path.exists(os.path.join(d, 'exit.txt')) else '?'
    print('== %s (%s, %s, states %s)' % (it['id'], ex, run, ','.join(states[-4:])), flush=True)
    for k in ('gs-out-ref', 'vif-plan', 'w1-setup', 'gs-drawcache'):
        print('  ' + last.get(k, '[%s] no counter line' % k), flush=True)
    for b in bad[:5]:
        print('  ' + b, flush=True)
    for f in os.listdir(d):
        if f.endswith('.ppm') or f.endswith('.jpg'):
            os.remove(os.path.join(d, f))


def main():
    want = sys.argv[1:] or ITEMS
    its = {i['id']: i for i in fc.items()}
    for w in want:
        if larp():
            print('LARP running: stop', flush=True)
            return 9
        one(its[w])
    print('LEVELS_DONE', flush=True)


if __name__ == '__main__':
    sys.exit(main())
