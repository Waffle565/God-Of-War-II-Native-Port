"""warp-sw (2026-12-26): visitors' direction probe. Rhodes card, GOW_WARP=<level> (the level BEFORE an exit), then a
blind forward walk (stick + jumps), RAM dumps and frame shots along the way. Per run: the count of each RHODnn level name
(lowercase, as the streamer writes them) in each RAM dump, so a level that gets streamed in shows as a rising count.
Hidden desktop + outside watcher (visible 0 required), audio off (run_port.sh), PC run lock per run (fullcheck.port_run).
usage: python -I -u port/cpu2/fwdwalk.py <LEVEL>[:<walk>] ...   walk = a, b or c (see WALKS); output port/cpu2/fc/runs/fw_<level>_<walk>"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, H)
import levels as lv  # noqa: E402  (sets FC_OUT / FCBIN, window helpers)
fc = lv.fc

WARP_AT = 58  # the Load ends ~58 s (state 11), the warp fires 0.5 s after
# blind walks after the arrival (~60 s): long forward pushes, jumps (x) to climb ledges, small turns
WALKS = {
    'a': '62:lup*25,70:x*0.2,76:x*0.2,82:x*0.2,88:lup*20,90:x*0.2,95:x*0.2,100:x*0.2,110:lleft*1.5,112:lup*25,'
         '118:x*0.2,124:x*0.2,130:x*0.2,138:lright*3,142:lup*25,150:x*0.2,156:x*0.2',
    'b': '62:ldown*25,70:x*0.2,76:x*0.2,88:lright*20,95:x*0.2,100:x*0.2,110:lleft*25,118:x*0.2,124:x*0.2,'
         '136:lup*25,144:x*0.2,150:x*0.2',
    'c': '62:lright*25,70:x*0.2,76:x*0.2,88:lup*20,95:x*0.2,100:x*0.2,110:lleft*25,118:x*0.2,124:x*0.2,'
         '136:ldown*25,144:x*0.2,150:x*0.2',
}
SECS = 175
DUMPS = '61,90,120,150,172'
CAPS = [61, 75, 90, 105, 120, 135, 150, 165, 172]
NAMES = re.compile(rb'rhod\d\d')


def counts(path):
    d = open(path, 'rb').read()
    c = {}
    for m in NAMES.finditer(d.lower()):
        k = m.group().decode()
        c[k] = c.get(k, 0) + 1
    return c


def one(level, walk):
    we = lv.window_env()
    if we is None:
        print('window rule refused: stop', flush=True)
        raise SystemExit(8)
    os.environ['PC_DESKTOP'] = we[0]
    env = list(lv.BASE) + we[1] + ['GOW_WARP=' + level, 'GOW_WARP_STAY=600', 'GOW_RAMDUMP=' + DUMPS]
    run = 'fw_%s_%s' % (level.lower(), walk)
    wlog = os.path.join(H, 'watch_%s.log' % run)
    w = lv.watch_start(wlog)
    try:
        rc, out, d = fc.port_run(run, SECS, fc.LOAD + ',' + WALKS[walk], CAPS, env, fc.BASECARD)
    finally:
        ok, wl = lv.watch_stop(w, wlog)
    print('== %s watcher: %s' % (run, wl.strip().splitlines()[-1] if wl.strip() else 'no log'), flush=True)
    if not ok:
        print('WINDOW VISIBLE: stop', flush=True)
        raise SystemExit(7)
    text = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read()
    for l in text.splitlines():
        if re.search(r'\[gow2-warp\]|game state \d+ -> |ERROR|rror:', l):
            print('  ' + l.strip()[:160], flush=True)
    fps = [float(x) for x in re.findall(r'\[gow2-fps\][^\n]*?fps=([\d.]+)', text)]
    if fps:
        print('  fps min %.1f max %.1f (%d lines)' % (min(fps), max(fps), len(fps)), flush=True)
    for i in range(8):
        p = os.path.join(d, 'gow_ram_%d.bin' % i)
        if not os.path.exists(p):
            break
        c = counts(p)
        print('  dump %d: %s' % (i, ' '.join('%s=%d' % kv for kv in sorted(c.items()))), flush=True)
        os.remove(p)
    # frame shots: one montage jpg (python without -I: the login python has PIL), the ppm files removed
    import subprocess
    subprocess.run(['python', os.path.join(H, 'fwdwalk_montage.py'), d])


def main():
    for a in sys.argv[1:]:
        if lv.larp():
            print('LARP running: stop', flush=True)
            return 9
        level, _, walk = a.partition(':')
        one(level, walk or 'a')
    print('FWD_DONE', flush=True)


if __name__ == '__main__':
    sys.exit(main())
