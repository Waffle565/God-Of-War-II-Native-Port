"""gow2-fullcheck4: compare a diagnostic run (runs/<run>) with an item's PCSX2 frames. usage: rccmp.py <LEVEL> <run> ..."""
import glob, json, os, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, H)
L, runs = sys.argv[1], sys.argv[2:]
sys.argv = ['x']
import fullcheck as f  # noqa: E402
st = json.load(open(os.path.join(H, 'state.json')))['level:' + L]
for r in runs:
    shots = sorted(glob.glob(os.path.join(H, 'runs', r, 'gow_pad_test_*.ppm')))
    c = f.compare(r, os.path.join(f.ROOT, st['pcsx2']), shots)
    print(r, 'item mad', st['cmp']['mad'], '->', c and c['mad'], 'blockmax', c and c['blockmax'], c and c['montage'])
