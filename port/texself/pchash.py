"""perf-texself (2026-12-28): copy of port/gpunext/pchash.py (exe port/texself/bin, runs port/texself/runs; PCBIN env overrides the exe dir). perf-gpunext (2026-12-28): copy of port/comb12/pchash.py (exe port/gpunext/bin, runs port/gpunext/runs). comb12 (2026-12-28): copy of port/c11d/pchash.py (exe port/comb12/bin, runs port/comb12/runs). c11d: copy of port/comb11/pchash.py (exe port/c11d/bin, runs port/c11d/runs). perf-comb11: copy of port/cullsoa/pchash.py for the combined branch (exe port/comb11/bin, runs port/comb11/runs; [gpu-img] lines stay in run.log for port/gpucut/imgcmp_con.py, capture from port/gswb/cap; GSWB_REP_ENV = the Switch settings + the lot-1 flags). Original: PC hash check of the GS chain bench (docs/performance.md "GS chain bench").
Stage cap: Rhodes card, GOW_WARP=SPIR38 (crowd fight, arrival ~61 s), L1 block held, capture of 300 full frames at
GOW_GSW_CAPTURE_AT (s after the first DMA chain) with GOW_GSW_HASH=1. Stage rep: boot to the title (no inputs), replay the
capture K=3 times with GOW_GSW_HASH=1. Pass rule: hash_bad 0 in every pass, runs / draws per pass equal.
PC exe port/gswb/bin (port/gswb/pcbuild.sh), GS worker on (PS2X_GS_WORKER=1, as on the Switch), hidden desktop + outside
watcher (visible 0 required), audio off (run_port.sh), PC run lock per run. The capture holds game data: port/gswb/cap/
(gitignored), never in git. usage: python -I -u port/gswb/pchash.py [cap] [rep]"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
os.environ['PCBIN'] = os.path.join('..', 'texself', os.environ.get('TS_BIN', 'bin'))  # levels.py: FCBIN = port/cpu2/<PCBIN>
sys.path.insert(0, os.path.join(ROOT, 'port', 'cpu2'))
import levels as lv  # noqa: E402  (FCBIN / FC_OUT, window helpers)
fc = lv.fc
fc.RUNS = os.path.join(H, 'runs')
os.environ['FCBIN'] = os.path.join(H, os.environ.get('TS_BIN', 'bin'))

CAP = os.path.join(H, '..', 'gswb', 'cap', os.environ.get('GSWB_CAP', 'pc_spir38.gswb'))
CAP_AT = os.environ.get('GSWB_CAP_AT', '95')
STAGES = {
    'cap': dict(secs=150, guion=fc.LOAD + ',62:l1*85', env=['GOW_WARP=SPIR38', 'GOW_WARP_STAY=600', 'GOW_GSW_CAPTURE=' + CAP,
                'GOW_GSW_CAPTURE_AT=' + CAP_AT, 'GOW_GSW_HASH=1',
                'GOW_GSW_CAPTURE_FRAMES=' + os.environ.get('GSWB_CAP_FRAMES', '300')]),
    'rep': dict(secs=int(os.environ.get('GSWB_REP_SECS', '150')), guion='',
                env=['GOW_GSW_REPLAY=' + CAP, 'GOW_GSW_HASH=1', 'GOW_GSW_REPLAY_K=3'] + os.environ.get('GSWB_REP_ENV', '').split()),
}
PAT = re.compile(r'\[gpu-cut\]|\[gs-setstage|\[cullsoa|\[stripsoa|\[gsw-(cap|rep)\]|\[gow2-warp\]|game state \d+ -> |ERROR|rror:|exception|crash', re.I)


def one(name):
    st = STAGES[name]
    if name == 'cap':
        os.makedirs(os.path.dirname(CAP), exist_ok=True)
    elif not os.path.exists(CAP):
        print('no capture %s: run cap first' % CAP, flush=True)
        raise SystemExit(2)
    we = lv.window_env()
    if we is None:
        print('window rule refused: stop', flush=True)
        raise SystemExit(8)
    os.environ['PC_DESKTOP'] = we[0]
    env = list(lv.BASE) + we[1] + st['env']
    run = 'texself_' + name + os.environ.get('GSWB_TAG', '')
    wlog = os.path.join(H, 'watch_%s.log' % run)
    w = lv.watch_start(wlog)
    try:
        rc, out, d = fc.port_run(run, st['secs'], st['guion'], [], env, fc.BASECARD)
    finally:
        ok, wl = lv.watch_stop(w, wlog)
    print('== %s rc %s watcher: %s' % (run, rc, wl.strip().splitlines()[-1] if wl.strip() else 'no log'), flush=True)
    if not ok:
        print('WINDOW VISIBLE: stop', flush=True)
        raise SystemExit(7)
    text = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read()
    for l in text.splitlines():
        if PAT.search(l):
            print('  ' + l.strip()[:400], flush=True)
    fps = [float(x) for x in re.findall(r'\[gow2-fps\][^\n]*?fps=([\d.]+)', text)]
    if fps:
        print('  fps last %.1f min %.1f' % (fps[-1], min(fps)), flush=True)
    ex = os.path.join(d, 'exit.txt')
    if os.path.exists(ex):
        print('  exit.txt: ' + open(ex).read().strip(), flush=True)
    return text


if __name__ == '__main__':
    for s in sys.argv[1:] or ['cap', 'rep']:
        one(s)
