"""gow2-irxfix: fullcheck items run as fullcheck runs them (port/comb4/shchk.py + the PCSX2 comparison with the frames
already in port/pcsx2cmp/runs/FC_<run>, FC_P2REUSE=1; a new PCSX2 run is never started: pcsx2_run is replaced by a stub),
extra env, into port/irxfix/runs/<prefix>_<item slug>; no state.json written. Runner: FCBIN.
usage: python -u port/irxfix/chk.py <prefix> <item regex> [ENV=VALUE ...]"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'port', 'fullcheck'))
os.environ['FC_P2REUSE'] = '1'
import fullcheck as fc  # noqa: E402
fc.RUNS = os.path.join(H, 'runs')
os.chdir(ROOT)
pre, rx, extra = sys.argv[1], re.compile(sys.argv[2]), sys.argv[3:]
orig = fc.port_run
fc.port_run = lambda run, secs, guion, caps, env=(), card=None, timeout=None: orig(
    pre + '_' + run, secs, guion, caps, list(env) + extra, card, timeout)
fc.pcsx2_run = lambda run, card, steps: (os.path.join(fc.P2RUNS, run), 'gow2-irxfix: no new PCSX2 run')
for it in [i for i in fc.items() if rx.search(i['id'])]:
    rec = fc.run_item(it, {}, True)
    d = os.path.join(fc.RUNS, pre + '_' + fc.slug(it['id']))
    log = open(os.path.join(d, 'run.log'), errors='replace').read().splitlines() if os.path.exists(os.path.join(d, 'run.log')) else []
    sh = [l for l in log if 'calls/mismatches' in l][-1:]
    stops = [l for l in log if '[snd989-batch] stops' in l][-1:]
    reached = [l for l in log if 'IRX code reached' in l][:3]
    print('%s %s %s %s' % (pre, it['id'], rec['status'], '; '.join(rec['notes'])[:300]), flush=True)
    for l in stops + reached + [x[:420] for x in sh]:
        print('   ', l, flush=True)
