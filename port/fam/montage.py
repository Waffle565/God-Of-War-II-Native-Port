"""gpu-fam: console visual check. One image with a test phase's shots next to the default's (Pb) shots, row by row
(s_1..s_12, fight_end), downscaled, plus a per-row mean absolute difference (0-255) of 64x36 grey thumbnails.
usage: python montage.py <test run dir> <reference run dir> <out.jpg>"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageStat

W, H = 320, 180


def shots(d):
    names = [f's_{i}.jpg' for i in range(1, 13)] + ['fight_end.jpg']
    return [(n, os.path.join(d, n)) for n in names]


def main():
    test, ref, out = sys.argv[1:4]
    rows = []
    for (n, a), (_, b) in zip(shots(test), shots(ref)):
        if not (os.path.exists(a) and os.path.exists(b)):
            continue
        ia, ib = Image.open(a).convert('RGB'), Image.open(b).convert('RGB')
        ta, tb = ia.convert('L').resize((64, 36)), ib.convert('L').resize((64, 36))
        mad = ImageStat.Stat(ImageChops.difference(ta, tb)).mean[0]
        rows.append((n, ia.resize((W, H)), ib.resize((W, H)), mad))
    img = Image.new('RGB', (2 * W + 120, H * len(rows)), (0, 0, 0))
    d = ImageDraw.Draw(img)
    for i, (n, a, b, mad) in enumerate(rows):
        img.paste(a, (0, i * H))
        img.paste(b, (W, i * H))
        d.text((2 * W + 6, i * H + 6), f'{n}\nmad {mad:.1f}', fill=(255, 255, 0))
        print(f'{n} mad {mad:.1f}')
    img.save(out, quality=80)


if __name__ == '__main__':
    main()
