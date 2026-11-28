"""fullcheck: contact sheet of one item's port captures (for review). usage: python sheet.py <item slug> [cols] -> runs/<slug>/sheet.jpg"""
import glob, os, re, sys
from PIL import Image
H = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
d = os.path.join(H, 'runs', sys.argv[1]); cols = int(sys.argv[2]) if len(sys.argv) > 2 else 6
fs = sorted(glob.glob(os.path.join(d, 'gow_pad_test_*.jpg')), key=lambda s: int(re.findall(r'_(\d+)\.jpg', s)[0]))
w, h = 240, 168
if not fs: sys.exit("no captures")
rows = (len(fs) + cols - 1) // cols
out = Image.new('RGB', (cols * w, rows * h))
for i, f in enumerate(fs):
    out.paste(Image.open(f).convert('RGB').resize((w, h)), ((i % cols) * w, (i // cols) * h))
out.save(os.path.join(d, 'sheet.jpg'), quality=80)
print(os.path.join(d, 'sheet.jpg'), len(fs))
