"""sw-cpu2ab: which row of the GoW II pause menu (Continue / Options / Restart from last checkpoint / Quit Game) is
highlighted: the highlighted row is drawn white, the others dim gold. Mean brightness of each row band (fractions of the
height measured on cal shots 2026-12-25), centre 60 % of the width. Prints the index 0-3 and the band means; exit 1 when
no row clearly stands out (not the pause menu). usage: python menu_sel.py <shot.jpg> [yn]"""
import sys
from PIL import Image, ImageStat

ROWS = (0.29, 0.42, 0.545, 0.675)
X0, X1 = 0.2, 0.8
if len(sys.argv) > 2 and sys.argv[2] == 'yn':  # the Yes / No confirm dialog (Si above, No below): short words, centre crop
    ROWS = (0.58, 0.70)
    X0, X1 = 0.42, 0.58
im = Image.open(sys.argv[1]).convert('L')
w, h = im.size
m = [ImageStat.Stat(im.crop((int(w * X0), int(h * (r - 0.035)), int(w * X1), int(h * (r + 0.035))))).mean[0] for r in ROWS]
best = max(range(len(ROWS)), key=lambda i: m[i])
second = sorted(m)[-2]
print(best, ' '.join(f'{x:.1f}' for x in m))
sys.exit(0 if m[best] > second * 1.25 else 1)
