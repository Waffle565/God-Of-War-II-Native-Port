"""gow2-mipmesh census: every level (card start or warp) on the PC with GOW_GS_HW_MIPCEN=1; keeps run.log's [gs-hw-mip*]
lines per level in port/mipmesh/census/<LEVEL>.txt (resumable: a level with a .txt is skipped). FCBIN = runner dir under
port/fullcheck/bin* (run_port.sh kills only that path). usage: python -u port/mipmesh/census.py [LEVEL ...]"""
import glob, os, re, shutil, sys, time
H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'port', 'fullcheck'))
import fullcheck as fc  # noqa: E402
fc.RUNS = os.path.join(H, 'runs')
OUT = os.path.join(H, 'census')
os.makedirs(OUT, exist_ok=True)
os.chdir(ROOT)
inv = fc.inventory.load() if hasattr(fc.inventory, 'load') else None
its = [i for i in fc.items() if i['kind'] == 'level']
want = set(sys.argv[1:])
for it in its:
    L = it['level']
    if want and L not in want:
        continue
    o = os.path.join(OUT, L + '.txt')
    if os.path.exists(o):
        continue
    env, secs, guion, caps = ['GOW_GS_HW_MIPCEN=1'], 108, fc.LOAD + ',' + fc.PLAY, [70, 99]
    if it['start']:
        card = fc.card_for(L)
    else:
        card = fc.BASECARD
        env.append('GOW_WARP=' + L)
        secs, guion, caps = 124, fc.LOAD + ',' + fc.PLAY.replace('78:', '100:').replace('82:', '104:'), [112, 118]
    rc, out, d = fc.port_run('mc_' + L, secs, guion, caps, env, card)
    log = os.path.join(d, 'run.log')
    lines = [l for l in open(log, errors='replace')] if os.path.exists(log) else []
    keep = [l for l in lines if '[gs-hw-mip' in l or 'gow2-fps' in l[:12]]
    with open(o, 'w') as f:
        f.write('rc %s %s\n' % (rc, out.strip()[-120:]))
        f.writelines(keep[-80:])
    for p in glob.glob(os.path.join(d, '*.ppm')):
        os.remove(p)
    print(L, 'mipcen lines', sum('mipcen' in l for l in keep), flush=True)
    time.sleep(30)  # a gap for the other agents waiting on the PC lock
