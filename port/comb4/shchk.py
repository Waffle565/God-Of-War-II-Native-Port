"""gow2-comb4: one or more fullcheck items run as fullcheck runs them (same card / warp / input / length, IRX-code judge),
without PCSX2, with extra env (e.g. the 989snd shadow GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1), into port/comb4/runs/
<prefix>_<item slug>; state.json untouched. Runner: FCBIN. Prints status, IRX windows, batch stops and the 989snd
shadow's last counters. usage: python -u port/comb4/shchk.py <prefix> <item regex> [ENV=VALUE ...]"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'port', 'fullcheck'))
import fullcheck as fc  # noqa: E402
fc.RUNS = os.path.join(H, 'runs')
os.chdir(ROOT)
pre, rx, extra = sys.argv[1], re.compile(sys.argv[2]), sys.argv[3:]
orig = fc.port_run
fc.port_run = lambda run, secs, guion, caps, env=(), card=None, timeout=None: orig(
    pre + '_' + run, secs, guion, caps, list(env) + extra, card, timeout)
for it in [i for i in fc.items() if rx.search(i['id'])]:
    rec = fc.run_item(it, {}, False)
    d = os.path.join(fc.RUNS, pre + '_' + fc.slug(it['id']))
    log = open(os.path.join(d, 'run.log'), errors='replace').read().splitlines() if os.path.exists(os.path.join(d, 'run.log')) else []
    sh = [l for l in log if 'calls/mismatches' in l][-1:]
    stops = [l for l in log if '[snd989-batch] stops' in l][-1:]
    print('%s %s %s %s' % (pre, it['id'], rec['status'], '; '.join(rec['notes'])[:300]), flush=True)
    for l in stops + [x[:420] for x in sh]:
        print('   ', l, flush=True)
