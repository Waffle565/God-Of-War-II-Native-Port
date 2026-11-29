"""gow2-ram: contact sheet of a run's ppm captures. usage: python sheet.py <run dir> [cols] -> <run dir>/sheet.jpg"""
import glob, os, re, sys
from PIL import Image
d = sys.argv[1]; cols = int(sys.argv[2]) if len(sys.argv) > 2 else 5
fs = sorted(glob.glob(os.path.join(d, 'gow_pad_test_*.ppm')) + glob.glob(os.path.join(d, 'gow_pad_test_*.jpg')),
            key=lambda s: int(re.findall(r'_(\d+)\.(?:ppm|jpg)', s)[0]))
w, h = 320, 180
rows = (len(fs) + cols - 1) // cols
out = Image.new('RGB', (cols * w, rows * h))
for i, f in enumerate(fs):
    out.paste(Image.open(f).convert('RGB').resize((w, h)), ((i % cols) * w, (i // cols) * h))
out.save(os.path.join(d, 'sheet.jpg'), quality=75)
print(os.path.join(d, 'sheet.jpg'), len(fs))
