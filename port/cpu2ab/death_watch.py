"""sw-cpu2ab (2026-12-25): is a screenshot the "you died" screen (port/cpu2ab/ref/death_it.jpg, Italian UI)?
Mean absolute difference of 160x90 greyscale thumbnails; exit 0 = death screen (diff < 12), 1 = not.
usage: python death_watch.py <shot.jpg>"""
import os
import sys
from PIL import Image, ImageChops, ImageStat

REF = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ref', 'death_it.jpg')
a = Image.open(sys.argv[1]).convert('L').resize((160, 90))
b = Image.open(REF).convert('L').resize((160, 90))
d = ImageStat.Stat(ImageChops.difference(a, b)).mean[0]
print(f'death diff {d:.1f}')
sys.exit(0 if d < 12 else 1)
