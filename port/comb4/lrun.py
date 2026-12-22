"""gow2-comb4: copy of port/mipmesh/lrun.py (runs + shots in port/comb4). gow2-mipmesh: one level run on the PC from its start card (as fullcheck's level / tee items), FCBIN = runner dir under
port/fullcheck/bin*. usage: python -u port/mipmesh/lrun.py <tag> <LEVEL> <tee|run> [ENV=VALUE ...]
tee: GOW_GPU_MESH_TEE=1 + shots 3400..6000 step 200, port/gpu13/teediff.py -> runs/<tag>/teediff.txt (differing shots
kept in port/mipmesh/shots/<tag>); run: 108 s, the [gs-hw-mip*] lines -> runs/<tag>/mip.txt"""
import glob, os, sys
H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'port', 'fullcheck'))
import fullcheck as fc  # noqa: E402
fc.RUNS = os.path.join(H, 'runs')
os.chdir(ROOT)
tag, L, mode, env = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
card = fc.card_for(L)
d = os.path.join(fc.RUNS, tag)
if mode == 'tee':
    secs = int(os.environ.get('TEE_SECS', '108'))  # longer: more shots (the tee runs at a few fps)
    fc.port_run(tag, secs, fc.LOAD + ',' + fc.PLAY, [], env + ['GOW_GPU_MESH_TEE=1', 'GOW_GPU_MESH_TEE_SHOTS=' +
                ','.join(str(x) for x in range(3400, 20001, 100))], card)
    sd = os.path.join(H, 'shots', tag)
    rc, out = fc.sh('python port/gpu13/teediff.py "%s" "%s" > "%s/teediff.txt" 2>&1; rm -f "%s"/*.ppm' % (
        d.replace(chr(92), '/'), sd.replace(chr(92), '/'), d.replace(chr(92), '/'), d.replace(chr(92), '/')))
    lines = open(os.path.join(d, 'teediff.txt'), errors='replace').read().splitlines()
    shots = [l for l in lines if 'max' in l]
    nz = [l for l in shots if len(l.split()) > 4 and l.split()[4] != '0.0000']
    print('%s %s tee: %d shots, %d differ %s' % (tag, L, len(shots), len(nz), nz[:2]), flush=True)
else:
    fc.port_run(tag, 108, fc.LOAD + ',' + fc.PLAY, [70, 99], env, card)
    keep = [l for l in open(os.path.join(d, 'run.log'), errors='replace') if '[gs-hw-mip' in l or 'gow2-fps' in l[:12]]
    open(os.path.join(d, 'mip.txt'), 'w').writelines(keep)
    print('%s %s run: %s' % (tag, L, ''.join(keep[-4:])), flush=True)
