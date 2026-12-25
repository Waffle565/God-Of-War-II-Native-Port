"""sw-cpu2ab (2026-12-25, launch check): does a region of a console screenshot match the reference? Grey, 48x48,
mean absolute difference (0-255). Exit 0 = match (diff <= threshold), 1 = mismatch, 2 = unreadable.
Regions (1280x720 shots): tile = the first home-menu tile, highlighted (GoW II's icon in ref/tile_gow2.jpg);
user = the 5th card of the "who uses the software" picker, highlighted (the test user "Claude", ref/user_claude.jpg);
hbmenu = the Homebrew menu's header + app grid (ref/hbmenu.jpg, r22_t_T: hbmenu took over GoW II's title id at launch);
here a MATCH means the launch landed outside the game.
usage: python shotcheck.py tile|user|hbmenu <shot.jpg> [threshold, default 20]"""
import os
import sys
from PIL import Image, ImageChops, ImageStat

HERE = os.path.dirname(os.path.abspath(__file__))
REG = {'tile': ((556, 550, 714, 708), 'tile_gow2.jpg'), 'user': ((860, 414, 1020, 620), 'user_claude.jpg'),
       'hbmenu': ((0, 0, 1280, 560), 'hbmenu.jpg')}


def crop(path, box):
    return Image.open(path).convert('L').resize((1280, 720)).crop(box).resize((48, 48))


def main(argv):
    box, ref = REG[argv[1]]
    thr = float(argv[3]) if len(argv) > 3 else 20.0
    try:
        a, b = crop(argv[2], box), crop(os.path.join(HERE, 'ref', ref), box)
    except Exception as e:
        print(f'shotcheck {argv[1]}: unreadable ({e})'); return 2
    d = ImageStat.Stat(ImageChops.difference(a, b)).mean[0]
    ok = d <= thr
    print(f'shotcheck {argv[1]}: diff {d:.1f} (threshold {thr:g}) {"match" if ok else "MISMATCH"}')
    return 0 if ok else 1


sys.exit(main(sys.argv))
