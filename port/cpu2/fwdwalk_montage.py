"""port/cpu2/fwdwalk.py helper: <run dir>'s gow_pad_test_<n>.ppm -> montage.jpg (3 per row, 480 px wide), ppm removed."""
import glob, os, re, sys
from PIL import Image
d = sys.argv[1]
shots = sorted(glob.glob(os.path.join(d, 'gow_pad_test_*.ppm')), key=lambda s: int(re.findall(r'_(\d+)\.ppm', s)[0]))
if shots:
    ims = []
    for s in shots:
        im = Image.open(s).convert('RGB')
        im.thumbnail((480, 270))
        ims.append(im)
    w, h = ims[0].size
    cols = 3
    m = Image.new('RGB', (w * cols, h * ((len(ims) + cols - 1) // cols)))
    for i, im in enumerate(ims):
        m.paste(im, ((i % cols) * w, (i // cols) * h))
    m.save(os.path.join(d, 'montage.jpg'), quality=82)
    for s in shots:
        os.remove(s)
