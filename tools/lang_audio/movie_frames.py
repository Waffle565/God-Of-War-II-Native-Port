"""Compare the pictures of the USA and European movies (docs/lang-audio.md "Movie pictures with text").

Decodes a movie from both discs (PyAV / ffmpeg's mpeg2video, offline; the port decodes with libmpeg2), takes the
picture shown at every <step> seconds of the movie's own time stamps on both, and measures how much they differ
(grey 160x112, the largest mean difference over 10x8-pixel blocks). Encoding noise stays low; a block with other text
(a caption, a name, a credit) stands out.

usage: python -I tools/lang_audio/movie_frames.py scan <USA disc> <European disc> <out.tsv> [MOVIE ...] [--step s]
         (one line per movie: frames and fps on both, length, then the spans where a block differs for >= 1.6 s)
       python -I tools/lang_audio/movie_frames.py shot <USA disc> <European disc> <MOVIE> <t> [t ...] --out <folder>
         (the USA and European pictures at movie time t as one side-by-side PNG per time, half size)
"""
import io
import os
import struct
import sys
import zlib

import av
import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'pad_icons'))
import make_overlay as mo  # noqa: E402


def pictures(data, times=None, step=None):
    """pictures at the given movie times (seconds from the first picture, full RGB) or every step seconds (grey
    160x112); also the picture count and frame rate"""
    c = av.open(io.BytesIO(data), format='mpeg')
    v = c.streams.video[0]
    rate = float(v.average_rate)
    out, t0, last, count, sizes = {}, None, None, 0, {}
    want = sorted(times) if times else None
    k = 0
    for f in c.decode(video=0):
        count += 1
        t = float(f.pts * v.time_base) if f.pts is not None else count / rate
        if t0 is None:
            t0 = t
        t -= t0
        if want is not None:
            while k < len(want) and t >= want[k] - 0.5 / rate:
                out[want[k]] = f.to_ndarray(format='rgb24')
                k += 1
            if k == len(want):
                break
        else:
            slot = int(t / step + 1e-6)
            if slot != last:
                last = slot
                g = f.to_ndarray(format='gray').astype(np.float32)
                if g.shape != (448, 640):  # some European movies are 640x512: same picture, scaled
                    sizes[g.shape] = sizes.get(g.shape, 0) + 1
                    g = g[(np.arange(448) * g.shape[0]) // 448][:, (np.arange(640) * g.shape[1]) // 640]
                g = g.reshape(112, 4, 160, 4).mean(axis=(1, 3))
                out[slot] = g
    c.close()
    if sizes:
        print('  other picture size %s' % sizes, flush=True)
    return out, count, rate


def block_map(a, b):
    return np.abs(a - b).reshape(14, 8, 16, 10).mean(axis=(1, 3))


def scan(usa, eu, out, names, step, limit=30.0, hold=1.6):
    """per movie: the spans where one block differs by more than <limit> grey levels for at least <hold> seconds
    (each USA picture against the best-matching European picture within one step: motion blur and frame timing
    differences come and go, a different caption stays)"""
    _, _, ue = mo.read_toc(eu)
    with open(out, 'w') as f:
        f.write('movie usa_frames usa_fps eu_frames eu_fps length_s spans(start-end:blocks:max)\n')
        for name in names:
            if name not in ue:
                continue
            a, na, ra = pictures(mo.disc_file(usa, name), step=step)
            b, nb, rb = pictures(mo.disc_file(eu, name), step=step)
            maps = {}
            for k in sorted(a):
                cands = [block_map(a[k], b[k + d]) for d in (-1, 0, 1) if k + d in b]
                if cands:
                    maps[k] = min(cands, key=lambda m: float(m.mean()))
            keys = sorted(maps)
            run = np.zeros((14, 16), int)
            peak = np.zeros((14, 16))
            spans = []
            need = int(round(hold / step))
            for k in keys + [keys[-1] + 1 if keys else 0]:
                hot = maps[k] > limit if k in maps else np.zeros((14, 16), bool)
                ended = (run >= need) & ~hot
                for r, c in zip(*np.nonzero(ended)):
                    spans.append(((k - run[r, c]) * step, k * step, r, c, peak[r, c]))
                run = np.where(hot, run + 1, 0)
                if k in maps:
                    peak = np.where(hot, np.maximum(peak, maps[k]), 0)
            merged = {}
            for t0, t1, r, c, pk in spans:
                key = (round(t0), round(t1))
                merged.setdefault(key, []).append((r, c, pk))
            line = '%s %d %.3f %d %.3f %.1f %s' % (
                name, na, ra, nb, rb, na / ra,
                ' '.join('%d-%d:%dblk:%.0f' % (k[0], k[1], len(v), max(x[2] for x in v)) for k, v in sorted(merged.items())))
            print(line[:400], flush=True)
            f.write(line + '\n')


def write_png(path, rgb):
    h, w, _ = rgb.shape
    raw = b''.join(b'\0' + rgb[y].tobytes() for y in range(h))

    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
                + chunk(b'IDAT', zlib.compress(raw, 6)) + chunk(b'IEND', b''))


def shot(usa, eu, name, times, folder):
    os.makedirs(folder, exist_ok=True)
    a, _, _ = pictures(mo.disc_file(usa, name), times=times)
    b, _, _ = pictures(mo.disc_file(eu, name), times=times)
    for t in times:
        if t in a and t in b:
            h = max(a[t].shape[0], b[t].shape[0])
            img = np.concatenate([np.pad(x, ((0, h - x.shape[0]), (0, 0), (0, 0))) for x in (a[t], b[t])], axis=1)
            p = os.path.join(folder, '%s_%06.1f.png' % (name.split('.')[0], t))
            write_png(p, np.ascontiguousarray(img[::2, ::2]))
            print(p)


def main(argv):
    step = 0.5
    if '--step' in argv:
        i = argv.index('--step')
        step = float(argv[i + 1])
        del argv[i:i + 2]
    if argv[0] == 'scan':
        usa, eu, out = argv[1:4]
        names = argv[4:] or sorted(n for n in mo.read_toc(usa)[2] if n.endswith('.PSS'))
        scan(usa, eu, out, names, step)
    elif argv[0] == 'shot':
        i = argv.index('--out')
        folder = argv[i + 1]
        del argv[i:i + 2]
        shot(argv[1], argv[2], argv[3], [float(t) for t in argv[4:]], folder)


if __name__ == '__main__':
    main(sys.argv[1:])
