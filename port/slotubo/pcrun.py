"""perf-slotubo (2026-12-27; copy of port/gpucut/pcrun.py, census off, GOW_GPU_IMGHASH=1; was a copy of port/gpucensus/census.py with this folder's exe port/gpucut/bin and runs port/gpucut/runs): per-draw GPU census on the PC replay of a GS chain bench capture (docs/performance.md
"GPU census"). Boots the census exe (port/gpucensus/bin, pcbuild.sh) to the title, replays the capture K times with
GOW_GPU_CENSUS=1 (gpu_census.csv + [gpu-census] / [gpu-census-img] lines in run.log) and the Switch's settings
(PS2X_GS_HW_SCALE=1, GOW_GPU_MESH_RING_MB=8, GOW_VU1PKT_PARTKEYS=1, GOW_VU1PKT_PARTEEXP=1). Hidden desktop + outside
watcher (visible 0 required), audio off (run_port.sh), PC run lock per run. The capture holds game data: port/gswb/cap/
(gitignored), never in git; run dirs port/gpucensus/runs/ (gitignored: *.csv / *.ppm are large).
usage: python -I -u port/gpucensus/census.py <tag> [extra env words...]   (env CENSUS_K, CENSUS_SECS, CENSUS_CAP)"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
os.environ['PCBIN'] = os.path.join('..', 'slotubo', 'bin')
sys.path.insert(0, os.path.join(ROOT, 'port', 'cpu2'))
import levels as lv  # noqa: E402
fc = lv.fc
os.environ['FCBIN'] = os.path.join(H, os.environ.get('CENSUS_BIN', 'bin'))
fc.RUNS = os.path.join(H, 'runs')

CAP = os.path.join(ROOT, 'port', 'gswb', 'cap', os.environ.get('CENSUS_CAP', 'con_spir38.gswb'))
SWITCH = ['PS2X_GS_HW_SCALE=1', 'GOW_GPU_MESH_RING_MB=8', 'GOW_VU1PKT_PARTKEYS=1', 'GOW_VU1PKT_PARTEEXP=1']
PAT = re.compile(r'\[gsw-rep\]|\[gs-slotubo\]|\[gpu-census\] (ON|OFF|installed)|ERROR|rror:|exception|crash', re.I)


def run(tag, extra):
    if not os.path.exists(CAP):
        print('no capture %s' % CAP, flush=True)
        raise SystemExit(2)
    we = lv.window_env()
    if we is None:
        print('window rule refused: stop', flush=True)
        raise SystemExit(8)
    os.environ['PC_DESKTOP'] = we[0]
    env = list(lv.BASE) + we[1] + SWITCH + ['GOW_GSW_REPLAY=' + CAP, 'GOW_GSW_HASH=1',
                                            'GOW_GSW_REPLAY_K=' + os.environ.get('CENSUS_K', '3'), 'GOW_GPU_IMGHASH=1', 'GOW_DK_GPU_TIME=1'] + extra
    name = 'su_' + tag
    wlog = os.path.join(H, 'watch_%s.log' % name)
    w = lv.watch_start(wlog)
    try:
        rc, out, d = fc.port_run(name, int(os.environ.get('CENSUS_SECS', '240')), '', [], env, fc.BASECARD)
    finally:
        ok, wl = lv.watch_stop(w, wlog)
    print('== %s rc %s watcher: %s' % (name, rc, wl.strip().splitlines()[-1] if wl.strip() else 'no log'), flush=True)
    if not ok:
        print('WINDOW VISIBLE: stop', flush=True)
        raise SystemExit(7)
    text = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read()
    for l in text.splitlines():
        if PAT.search(l):
            print('  ' + l.strip()[:300], flush=True)
    print('  gpu-img lines %d' % len(re.findall(r'\[gpu-img\]', text)), flush=True)
    return d


if __name__ == '__main__':
    run(sys.argv[1], sys.argv[2:])
