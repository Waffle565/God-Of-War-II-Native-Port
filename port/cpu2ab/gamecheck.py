"""sw-cpu2ab (2026-12-25, positive launch check after r22_t_T, where hbmenu took over GoW II's title id): is a console
screenshot GoW II's title menu? Normalised correlation of the edge image of the "GOD OF WAR II" logo region against
ref/title_gow2.jpg (the logo is the same in every language; the animated background behind it barely moves the edges).
Calibrated on 40 title-menu shots of r15-r21 (>= 0.979) vs 223 other shots (stay / load / picker / tile / HOME / quit
cycles, <= 0.128) and r22's hbmenu shots (0.0). Exit 0 = title menu (score >= threshold), 1 = not, 2 = unreadable.
usage: python gamecheck.py <shot.jpg> [threshold, default 0.7]"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
BOX = (70, 105, 850, 232)  # the logo in a 1280x720 shot


def feat(path):
    im = Image.open(path).convert('L').resize((1280, 720)).crop(BOX).filter(ImageFilter.FIND_EDGES).resize((195, 32))
    a = np.asarray(im, dtype=float)
    a = a - a.mean()
    n = np.linalg.norm(a)
    return a / (n if n else 1.0)


def main(argv):
    thr = float(argv[2]) if len(argv) > 2 else 0.7
    try:
        score = float((feat(argv[1]) * feat(os.path.join(HERE, 'ref', 'title_gow2.jpg'))).sum())
    except Exception as e:
        print(f'gamecheck: unreadable ({e})')
        return 2
    ok = score >= thr
    print(f'gamecheck title menu: score {score:.3f} (threshold {thr:g}) {"GoW II title menu" if ok else "NOT the GoW II title menu"}')
    return 0 if ok else 1


sys.exit(main(sys.argv))
