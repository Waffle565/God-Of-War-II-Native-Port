"""Which movie sound track a PC run played, and in sync to the end (docs/lang-audio.md "Checks").

Decodes track <n> of a movie (SPU ADPCM, SShd interleave) to 48 kHz PCM and finds, for windows at the start, middle
and end of the track, the offset into a run's GOW_AUDIO_PCM dump (s16 stereo 48 kHz) with the best normalized
correlation. Played in sync: one constant offset for all windows with correlation near 1; another track (the English
one) correlates far less at the same offsets.

usage: python -I tools/lang_audio/pcm_match.py <pcm dump> <disc> <movie> <track> [<track> ...]
(the first track is located; each window prints every track's correlation and its offset from the start)
"""
import os
import struct
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gow2_lang_audio as g  # noqa: E402
import make_overlay as mo  # noqa: E402

F0 = [0, 60, 115, 98, 122]
F1 = [0, 0, -52, -55, -60]


def decode(track):
    head = track[:g.HEADER]
    assert head[:4] == b'SShd'
    _, kind, rate, channels, interleave = struct.unpack_from('<5I', head, 4)
    data = track[g.HEADER:]
    block = interleave * channels
    out = [[] for _ in range(channels)]
    hist = [[0, 0] for _ in range(channels)]
    for b in range(len(data) // block):
        for c in range(1):  # the left channel
            chunk = data[b * block + c * interleave:b * block + (c + 1) * interleave]
            for f in range(0, len(chunk), 16):
                shift = chunk[f] & 15
                shift = 9 if shift > 12 else shift
                filt = min((chunk[f] >> 4) & 7, 4)
                h1, h2 = hist[c]
                for k in range(28):
                    nib = (chunk[f + 2 + k // 2] >> ((k & 1) * 4)) & 15
                    s = ((nib << 12) & 0xffff)
                    s = (s - 0x10000 if s & 0x8000 else s) >> shift
                    v = max(-32768, min(32767, s + ((h1 * F0[filt] + h2 * F1[filt] + 32) >> 6)))
                    h2, h1 = h1, v
                    out[c].append(v)
                hist[c] = [h1, h2]
    return rate, interleave, np.array(out[0], dtype=np.float64)


def best(ref, pcm, lo, hi):
    """offset in [lo, hi) of pcm where ref fits best, and that correlation"""
    seg = pcm[lo:hi + len(ref)]
    n = 1 << int(np.ceil(np.log2(len(seg) + len(ref))))
    corr = np.fft.irfft(np.fft.rfft(seg, n) * np.conj(np.fft.rfft(ref, n)), n)[:len(seg) - len(ref) + 1]
    cs = np.concatenate(([0.0], np.cumsum(seg * seg)))
    win = np.maximum(cs[len(ref):] - cs[:-len(ref)], 0)
    ref2 = (ref * ref).sum()
    win[win < 0.01 * ref2] = np.inf  # near-silent stretches of the dump do not count
    energy = np.sqrt(win) * np.sqrt(ref2) + 1e-9
    k = int(np.argmax(corr / energy))
    return lo + k, float(corr[k] / energy[k])


def main(args):
    """args: dump, disc, movie, then the tracks to compare (the first one is located in the dump)"""
    pcm = np.frombuffer(open(args[0], 'rb').read(), dtype='<i2').astype(np.float64)
    left = pcm[0::2]
    disc, movie, numbers = args[1], args[2], [int(a) for a in args[3:]]
    tracks = [decode(g.track(mo.disc_file(disc, movie), n))[2] for n in numbers]
    print(f'dump: {len(left) / 48000:.1f} s; {movie} tracks {numbers}: {len(tracks[0]) / 48000:.1f} s')

    # coarse: the first track's 1 s windows on a 4 kHz low-pass copy (tolerates the output resampler's jitter)
    def low(x):
        return x[:len(x) // 12 * 12].reshape(-1, 12).mean(1)
    lo_dump, lo_ref = low(pcm[0::2] + pcm[1::2]), None
    offsets = []
    for ts in (5, len(tracks[0]) // 48000 // 2, len(tracks[0]) // 48000 - 6):
        lo_ref = low(tracks[0])[ts * 4000:ts * 4000 + 4000]
        at, c = best(lo_ref, lo_dump, 0, len(lo_dump) - 4000)
        offsets.append(at / 4000 - ts)
    base = int(np.median(offsets) * 48000)
    print(f'movie starts at {base / 48000:.2f} s of the dump (coarse offsets {[round(o, 2) for o in offsets]})')
    # fine: 0.2 s windows every 10 s, each track's best correlation within +-0.1 s of the start offset
    for ts in range(5, len(tracks[0]) // 48000 - 1, 10):
        s = ts * 48000
        row = []
        for n, t in zip(numbers, tracks):
            at, c = best(t[s:s + 9600], left, base + s - 4800, base + s + 4800)
            row.append(f'track {n}: {c:.3f} at {(at - s - base) / 48:+.0f} ms')
        print(f'{ts:4d} s  ' + ' | '.join(row))


if __name__ == '__main__':
    if len(sys.argv) < 5:
        sys.exit(__doc__)
    main(sys.argv[1:])
