"""Dubbed voices and movie sound from the European disc for the USA game (docs/lang-audio.md).

voices(usa, eu, lang): the European dub (<name>.VA<d> / .VP<d>) of every USA <name>.VAG / .VPK that has one.
dub_file(usa_movie, eu_movie, track): a GOWDUB2 file: the USA movie's track-0 sound packets get the European movie's
  sound track <track> (raw SPU ADPCM, same format and alignment, docs/lang-audio.md "Movies"); ps2xIOP disc_source.cpp
  applies it to the movie's sectors as they are read.

GOWDUB2 layout (little endian): +0 "GOWDUB2\\0", +8 u32 movie size, +12 u32 ranges, +16 u32 track bytes, +20..63 0,
then ranges x {u32 offset in the movie, u32 length} (the payload bytes of each track-0 packet, after its 4-byte
sub-stream header, in file order), then the track bytes (range r's bytes follow range r - 1's).

usage: python -I tools/lang_audio/gow2_lang_audio.py check <USA disc> <European disc> <lang> [MOVIE ...]
  (voices found, and per movie: dub built, applied to the USA movie in memory, its track compared with the European
  track; nothing is written)
       python -I tools/lang_audio/gow2_lang_audio.py overlay <USA disc> <European disc> <overlay folder> <lang>
  (the built overlay as the runtime serves it: every TOC file and every movie dub against the expected bytes)
"""
import os
import struct
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'pad_icons'))
import make_overlay as mo  # noqa: E402  (disc_file / read_toc)

# language -> the digit of the dub extensions and the movie sound track (SMPD 0x8b44, USA ELF 0x2d79c0)
DIGIT = {'fr': 1, 'de': 2, 'it': 3, 'es': 4, 'ru': 5}
HEADER = 0x28  # the SShd + SSbd block at the start of a track (kept from the USA movie)


def voices(usa, eu, lang):
    _, _, us = mo.read_toc(usa)
    _, _, ue = mo.read_toc(eu)
    d = str(DIGIT[lang])
    out = []
    for name in sorted(us):
        if name.endswith(('.VAG', '.VPK')) and name[:-1] + d in ue:
            out.append((name, mo.disc_file(eu, name[:-1] + d)))
    return out


def sound_packets(movie):
    """[(payload offset, payload length, track)] of the movie's sound packets, in file order"""
    out, i = [], 0
    while i + 4 <= len(movie):
        code = movie[i:i + 4]
        if code == b'\0\0\1\xba':
            i += 14 + (movie[i + 13] & 7)
            continue
        if code == b'\0\0\1\xb9':
            i += 4
            continue
        if movie[i:i + 3] != b'\0\0\1':
            raise ValueError(f'not a PES start at {i}')
        length = struct.unpack_from('>H', movie, i + 4)[0]
        if movie[i + 3] == 0xbd:
            at = i + 9 + movie[i + 8]  # past the PES header
            if movie[at:at + 3] != b'\xff\xa1\x00':
                raise ValueError(f'unknown sound sub-stream header at {at}: {movie[at:at + 4].hex()}')
            out.append((at + 4, i + 6 + length - (at + 4), movie[at + 3]))
        i += 6 + length
    return out


def track(movie, number):
    return b''.join(movie[o:o + n] for o, n, t in sound_packets(movie) if t == number)


def dub_file(usa_movie, eu_movie, number):
    ranges = [(o, n) for o, n, t in sound_packets(usa_movie) if t == 0]
    size = sum(n for _, n in ranges)
    usa = track(usa_movie, 0)
    new = track(eu_movie, number)
    if not new:
        return None
    new = usa[:HEADER] + new[HEADER:size]
    new += bytes(size - len(new))  # a shorter dub ends in silence (zero ADPCM frames)
    head = b'GOWDUB2\0' + struct.pack('<III', len(usa_movie), len(ranges), size)
    head += bytes(64 - len(head))
    return head + b''.join(struct.pack('<II', o, n) for o, n in ranges) + new


def apply_dub(movie, dub):
    """the movie as the runtime serves it with the dub (check)"""
    assert dub[:8] == b'GOWDUB2\0'
    size, ranges, total = struct.unpack_from('<III', dub, 8)
    assert size == len(movie)
    out = bytearray(movie)
    at = 64 + 8 * ranges
    for r in range(ranges):
        o, n = struct.unpack_from('<II', dub, 64 + 8 * r)
        out[o:o + n] = dub[at:at + n]
        at += n
    return bytes(out)


def speaking_movies(usa, eu):
    """USA movie names (PSS and PSW) whose European movie (same name, else the PSS) has more than one sound track"""
    _, _, us = mo.read_toc(usa)
    _, _, ue = mo.read_toc(eu)
    out = []
    for name in sorted(us):
        if name.endswith(('.PSS', '.PSW')):
            src = name if name in ue else name[:-1] + 'S'
            out.append((name, src))
    return out


def check(usa, eu, lang, names):
    v = voices(usa, eu, lang)
    print(f'{lang}: {len(v)} voices, {sum(len(b) for _, b in v)} bytes')
    for name, src in speaking_movies(usa, eu):
        if names and name not in names:
            continue
        u = mo.disc_file(usa, name)
        e = mo.disc_file(eu, src)
        dub = dub_file(u, e, DIGIT[lang])
        if dub is None:
            print(f'{name}: no {lang} track (no speech)')
            continue
        served = apply_dub(u, dub)
        got, want = track(served, 0), track(e, DIGIT[lang])
        n = len(got)
        same = got[HEADER:] == (want[HEADER:n] + bytes(max(0, n - len(want))))
        print(f'{name} <- {src} track {DIGIT[lang]}: dub {len(dub)} bytes, track {n} (eu {len(want)}), '
              f'video untouched {len(served) == len(u) and other_bytes_equal(u, served, dub)}, track matches {same}')


def other_bytes_equal(a, b, dub):
    """every byte outside the dub's ranges unchanged"""
    ranges = struct.unpack_from('<I', dub, 12)[0]
    prev = 0
    for r in range(ranges):
        o, n = struct.unpack_from('<II', dub, 64 + 8 * r)
        if a[prev:o] != b[prev:o]:
            return False
        prev = o + n
    return a[prev:] == b[prev:]




def overlay_check(usa, eu, folder, lang):
    """every file of the language's overlay TOC as the runtime serves it (layout files over the disc PAKs) against the
    expected bytes: the dub for dubbed VAG / VPK, the USA file otherwise (the overlay's own WADs skipped); every dub
    line applied to its USA movie: video bytes unchanged, track 0 = the European track"""
    layout, _ = mo.read_layout(usa)
    paks = [layout['PART1.PAK'], layout['PART2.PAK']]
    files, dubs = [], []
    for line in open(os.path.join(folder, f'{lang}_{lang}_nx.layout')):
        f = line.split()
        if f and f[0] == 'file':
            files.append((int(f[1]), int(f[2]), os.path.join(folder, f[3])))
        elif f and f[0] == 'dub':
            dubs.append((int(f[1]), int(f[2]), os.path.join(folder, f[3])))
    toc = open(os.path.join(folder, f'GODOFWAR_{lang}_nx.toc'), 'rb').read()
    n = struct.unpack_from('<I', toc)[0]
    _, _, ue = mo.read_toc(eu)
    d = str(DIGIT[lang])
    bad = served_dubs = 0
    for i in range(n):
        name = toc[4 + 36 * i:28 + 36 * i].split(b'\0')[0].decode('latin1')
        if name.startswith(('R_PERMA', 'R_SHELLA')):
            continue
        size, copies, first = struct.unpack_from('<III', toc, 4 + 36 * i + 24)
        want = mo.disc_file(eu, name[:-1] + d) if name.endswith(('.VAG', '.VPK')) and name[:-1] + d in ue \
            else (mo.disc_file(usa, name) if not name.endswith(('.PSS', '.PSW')) else None)
        for c in range(copies):
            pak, sector = divmod(struct.unpack_from('<I', toc, 4 + 36 * n + 4 * (first + c))[0], mo.SPLIT)
            lsn = paks[pak][0] + sector
            inner = [f for f in files if f[0] <= lsn < f[0] + (f[1] + 2047) // 2048]
            if inner:
                with open(inner[0][2], 'rb') as fh:
                    fh.seek((lsn - inner[0][0]) * 2048)
                    got = fh.read(size)
                served_dubs += 1
            elif want is not None:
                with open(os.path.join(usa, ['PART1.PAK', 'PART2.PAK'][pak]), 'rb') as fh:
                    fh.seek(sector * 2048)
                    got = fh.read(size)
            else:
                continue
            if want is not None and got != want:
                bad += 1
                print('MISMATCH', name, c)
    print(f'{lang}: TOC files checked, {served_dubs} copies served from the overlay files, {bad} mismatches')
    _, _, us = mo.read_toc(usa)
    usa_toc, un, _ = mo.read_toc(usa)
    by_lsn = {}
    for name in us:
        if name.endswith(('.PSS', '.PSW')):
            size, copies, first = struct.unpack_from('<III', usa_toc, 4 + 36 * us[name] + 24)
            pak, sector = divmod(struct.unpack_from('<I', usa_toc, 4 + 36 * un + 4 * first)[0], mo.SPLIT)
            by_lsn[paks[pak][0] + sector] = (name, size)
    ok = 0
    for lsn, size, path in dubs:
        name, real = by_lsn[lsn]
        movie = mo.disc_file(usa, name)
        dub = open(path, 'rb').read()
        served = apply_dub(movie, dub)
        e = track(mo.disc_file(eu, name if name in ue else name[:-1] + 'S'), DIGIT[lang])
        t = track(served, 0)
        good = size == real == len(movie) and other_bytes_equal(movie, served, dub) and \
            t[HEADER:] == (e[HEADER:len(t)] + bytes(max(0, len(t) - len(e))))
        ok += good
        if not good:
            print('DUB BAD', name)
    print(f'{lang}: {ok} of {len(dubs)} movie dubs good')


if __name__ == '__main__':
    if len(sys.argv) >= 5 and sys.argv[1] == 'check':
        check(sys.argv[2], sys.argv[3], sys.argv[4], set(sys.argv[5:]))
    elif len(sys.argv) == 6 and sys.argv[1] == 'overlay':
        overlay_check(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5])
    else:
        sys.exit(__doc__)
