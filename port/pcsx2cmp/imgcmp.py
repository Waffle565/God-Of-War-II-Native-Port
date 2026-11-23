"""Image tools for the PCSX2 comparison (numpy only, no PIL): PNG read / write, resize, difference scores, montages.

usage:
  python -I imgcmp.py pair <pcsx2.png> <port.png> <out_montage.png> [label]   -> prints scores, writes A | B | diff
  python -I imgcmp.py best <port.png> <cand1.png> [cand2.png ...]              -> candidate closest to the port frame
  python -I imgcmp.py info <png> ...
Scores are computed at the common size 512x448 (the GS frame), after an optional global shift search of +-3 px:
  mad = mean |A - B| over RGB (0-255), p95 = 95th percentile of the per-pixel max channel diff,
  psnr (dB), mean RGB of each (colour / brightness drift), lum_hi = share of pixels whose luma differs by > 24.
"""
import struct
import sys
import zlib

import numpy as np

W, H = 512, 448


def _bmp_path(path):
    return path + '.bmp'


def convert(paths):
    """PNG -> 24-bit BMP next to it (<png>.bmp) with Windows' own decoder (System.Drawing), one PowerShell call for all
    files not converted yet: libpng's adaptive filters are too slow to undo in Python."""
    import os
    import subprocess
    todo = [os.path.abspath(p) for p in paths if not os.path.exists(_bmp_path(p))
            or os.path.getmtime(_bmp_path(p)) < os.path.getmtime(p)]
    if not todo:
        return
    lst = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'runs', '_convert.txt')
    os.makedirs(os.path.dirname(lst), exist_ok=True)
    open(lst, 'w', encoding='utf-8').write(chr(10).join(todo))
    ps = ("Add-Type -AssemblyName System.Drawing; foreach ($p in Get-Content -Encoding UTF8 '%s') { "
          "$i = [System.Drawing.Image]::FromFile($p); $b = New-Object System.Drawing.Bitmap $i.Width, $i.Height, "
          "([System.Drawing.Imaging.PixelFormat]::Format24bppRgb); $g = [System.Drawing.Graphics]::FromImage($b); "
          "$g.DrawImage($i, 0, 0, $i.Width, $i.Height); $g.Dispose(); $i.Dispose(); "
          "$b.Save($p + '.bmp', [System.Drawing.Imaging.ImageFormat]::Bmp); $b.Dispose() }") % lst
    subprocess.run(['powershell', '-NoProfile', '-c', ps], check=True)


def read_png(path):
    convert([path])
    data = open(_bmp_path(path), 'rb').read()
    off, = struct.unpack('<I', data[10:14])
    w, h = struct.unpack('<ii', data[18:26])
    stride = (w * 3 + 3) & ~3
    px = np.frombuffer(data, np.uint8, stride * abs(h), off).reshape(abs(h), stride)[:, :w * 3].reshape(abs(h), w, 3)
    if h > 0:
        px = px[::-1]
    return px[:, :, ::-1].copy()


def write_png(path, img):
    img = np.ascontiguousarray(img.astype(np.uint8))
    h, w = img.shape[:2]
    rows = np.zeros((h, w * 3 + 1), np.uint8)
    rows[:, 1:] = img.reshape(h, w * 3)

    def chunk(kind, body):
        return struct.pack('>I', len(body)) + kind + body + struct.pack('>I', zlib.crc32(kind + body) & 0xFFFFFFFF)

    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(rows.tobytes(), 6)) + chunk(b'IEND', b'')
    open(path, 'wb').write(png)


def resize(img, w, h):
    """Area average when shrinking by an integer factor, else bilinear."""
    ih, iw = img.shape[:2]
    if iw % w == 0 and ih % h == 0:
        fx, fy = iw // w, ih // h
        return img.reshape(h, fy, w, fx, 3).astype(np.float32).mean(axis=(1, 3))
    ys = (np.arange(h) + 0.5) * ih / h - 0.5
    xs = (np.arange(w) + 0.5) * iw / w - 0.5
    y0 = np.clip(np.floor(ys).astype(int), 0, ih - 1)
    x0 = np.clip(np.floor(xs).astype(int), 0, iw - 1)
    y1, x1 = np.clip(y0 + 1, 0, ih - 1), np.clip(x0 + 1, 0, iw - 1)
    wy = np.clip(ys - y0, 0, 1)[:, None, None]
    wx = np.clip(xs - x0, 0, 1)[None, :, None]
    f = img.astype(np.float32)
    top = f[y0][:, x0] * (1 - wx) + f[y0][:, x1] * wx
    bot = f[y1][:, x0] * (1 - wx) + f[y1][:, x1] * wx
    return top * (1 - wy) + bot * wy


def norm(img):
    return resize(img, W, H)


def best_shift(a, b, r=3):
    """Integer shift of b (in 512x448 pixels) that minimises the luma difference to a (border excluded)."""
    la, lb = a.mean(axis=2), b.mean(axis=2)
    best = (1e9, 0, 0)
    m = r + 1
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            d = np.abs(la[m:-m, m:-m] - lb[m + dy:H - m + dy, m + dx:W - m + dx]).mean()
            best = min(best, (d, dx, dy))
    return best[1], best[2]


def scores(a, b, shift=True):
    dx = dy = 0
    if shift:
        dx, dy = best_shift(a, b)
    m = 4
    A = a[m:-m, m:-m]
    B = b[m + dy:H - m + dy, m + dx:W - m + dx]
    d = np.abs(A - B)
    mad = d.mean()
    mse = ((A - B) ** 2).mean()
    psnr = 10 * np.log10(255 ** 2 / max(mse, 1e-6))
    dmax = d.max(axis=2)
    la, lb = A @ [0.299, 0.587, 0.114], B @ [0.299, 0.587, 0.114]
    return dict(mad=round(float(mad), 2), p95=round(float(np.percentile(dmax, 95)), 1), psnr=round(float(psnr), 2),
                lum_hi=round(float((np.abs(la - lb) > 24).mean()), 4), shift=(dx, dy),
                meanA=[round(float(v), 1) for v in A.reshape(-1, 3).mean(0)],
                meanB=[round(float(v), 1) for v in B.reshape(-1, 3).mean(0)]), d


def label(img, text):
    """Tiny 5x7 bitmap font banner (digits, upper-case letters, a few signs) on the top-left."""
    font = _font()
    s = 2
    x = 4
    for chr_ in text.upper():
        g = font.get(chr_)
        if g is None:
            x += 4 * s
            continue
        for r, bits in enumerate(g):
            for c in range(5):
                if bits >> (4 - c) & 1:
                    img[4 + r * s:4 + (r + 1) * s, x + c * s:x + (c + 1) * s] = (255, 255, 0)
        x += 6 * s
    return img


def _font():
    g = {
        'A': [14, 17, 17, 31, 17, 17, 17], 'B': [30, 17, 17, 30, 17, 17, 30], 'C': [14, 17, 16, 16, 16, 17, 14],
        'D': [30, 17, 17, 17, 17, 17, 30], 'E': [31, 16, 16, 30, 16, 16, 31], 'F': [31, 16, 16, 30, 16, 16, 16],
        'G': [14, 17, 16, 23, 17, 17, 15], 'H': [17, 17, 17, 31, 17, 17, 17], 'I': [14, 4, 4, 4, 4, 4, 14],
        'J': [7, 2, 2, 2, 2, 18, 12], 'K': [17, 18, 20, 24, 20, 18, 17], 'L': [16, 16, 16, 16, 16, 16, 31],
        'M': [17, 27, 21, 21, 17, 17, 17], 'N': [17, 17, 25, 21, 19, 17, 17], 'O': [14, 17, 17, 17, 17, 17, 14],
        'P': [30, 17, 17, 30, 16, 16, 16], 'Q': [14, 17, 17, 17, 21, 18, 13], 'R': [30, 17, 17, 30, 20, 18, 17],
        'S': [15, 16, 16, 14, 1, 1, 30], 'T': [31, 4, 4, 4, 4, 4, 4], 'U': [17, 17, 17, 17, 17, 17, 14],
        'V': [17, 17, 17, 17, 17, 10, 4], 'W': [17, 17, 17, 21, 21, 21, 10], 'X': [17, 17, 10, 4, 10, 17, 17],
        'Y': [17, 17, 10, 4, 4, 4, 4], 'Z': [31, 1, 2, 4, 8, 16, 31], '0': [14, 17, 19, 21, 25, 17, 14],
        '1': [4, 12, 4, 4, 4, 4, 14], '2': [14, 17, 1, 2, 4, 8, 31], '3': [30, 1, 1, 14, 1, 1, 30],
        '4': [2, 6, 10, 18, 31, 2, 2], '5': [31, 16, 30, 1, 1, 17, 14], '6': [6, 8, 16, 30, 17, 17, 14],
        '7': [31, 1, 2, 4, 8, 8, 8], '8': [14, 17, 17, 14, 17, 17, 14], '9': [14, 17, 17, 15, 1, 2, 12],
        '.': [0, 0, 0, 0, 0, 12, 12], '-': [0, 0, 0, 14, 0, 0, 0], '=': [0, 0, 31, 0, 31, 0, 0],
        '/': [1, 1, 2, 4, 8, 16, 16], ':': [0, 12, 12, 0, 12, 12, 0], '+': [0, 4, 4, 31, 4, 4, 0],
        '(': [2, 4, 8, 8, 8, 4, 2], ')': [8, 4, 2, 2, 2, 4, 8], '_': [0, 0, 0, 0, 0, 0, 31],
    }
    return g


def montage(a, b, d, out, names=('PCSX2', 'PORT'), scale=1):
    """a | b | diff (x4, clipped) at 512x448 per tile (or `scale` times)."""
    heat = np.clip(d.max(axis=2) * 4, 0, 255)
    dimg = np.zeros((H, W, 3), np.float32)
    m = 4
    dimg[m:-m, m:-m, 0] = heat
    dimg[m:-m, m:-m, 1] = heat * 0.5
    tiles = [a.copy(), b.copy(), dimg]
    if scale != 1:
        tiles = [np.repeat(np.repeat(t, scale, 0), scale, 1) for t in tiles]
    tiles = [label(np.clip(t, 0, 255).astype(np.uint8), n) for t, n in zip(tiles, (*names, 'DIFF X4'))]
    sep = np.full((tiles[0].shape[0], 4, 3), 255, np.uint8)
    write_png(out, np.concatenate([tiles[0], sep, tiles[1], sep, tiles[2]], axis=1))


def main():
    cmd = sys.argv[1]
    if cmd == 'info':
        for p in sys.argv[2:]:
            img = read_png(p)
            print(p, img.shape)
    elif cmd == 'pair':
        a, b = norm(read_png(sys.argv[2])), norm(read_png(sys.argv[3]))
        s, d = scores(a, b)
        print(s)
        montage(a, b, d_full(a, b, s['shift']), sys.argv[4])
    elif cmd == 'best':
        convert(sys.argv[2:])
        b = norm(read_png(sys.argv[2]))
        res = []
        for p in sys.argv[3:]:
            s, _ = scores(norm(read_png(p)), b)
            res.append((s['mad'], p, s))
        for r in sorted(res)[:5]:
            print(r[0], r[1], r[2]['shift'])


def d_full(a, b, shift):
    dx, dy = shift
    bs = np.roll(np.roll(b, -dy, axis=0), -dx, axis=1)
    return np.abs(a - bs)


if __name__ == '__main__':
    main()
