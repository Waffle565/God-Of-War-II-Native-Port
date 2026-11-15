"""Disc overlay with the Switch button icons (docs/switch.md "Button icons").

Writes into <out>: R_PERMA_nx.WAD and R_SHELLA_nx.WAD (tools/pad_icons/gow2_pad_icons.py; R_PERMA also gets the
Switch wording of the message table, tools/texts/gow2_texts.py, docs/texts.md), GODOFWAR_nx.toc (the
disc TOC with both files moved) and en_en_nx.layout, the overlay ps2xIOP disc_source.cpp reads through
PS2X_DISC_OVERLAY (the Switch runtime picks lang/en_en_nx.layout unless env.txt GOW_PAD_ICONS=ps).

GODOFWAR.TOC (GoW II): u32 count, count x {name[24], u32 size, u32 copies, u32 first}, then one u32 per copy:
pak * 10,000,000 + sector inside that PAK (mogaika/god_of_war_browser drivers/toc/gow2.go). The patched WADs are
larger than their disc slots (the next file starts right after), so they go past the end of the disc in PART2's
range (as GoW1's text overlays: tools/lang_pack.py; a PAK is addressed with 32-bit byte offsets, so a file must start
and end below 4 GiB from its PAK's start).

European languages (docs/texts.md "European languages"): with `--eu <European disc folder>` the same is written for
fr de it es ru from that disc's R_PLOC<L>.WAD (tools/texts/gow2_langs.py): R_PERMA_<l>_nx.WAD, GODOFWAR_<l>_nx.toc,
<l>_<l>_nx.layout (the runtime's name for text <l> / voice <l>; the voices stay the USA disc's English ones), and
R_SHELLA_ru_nx.WAD for Russian (its font); the other languages share R_SHELLA_nx.WAD with English.

Dubbed voices and movies (docs/lang-audio.md, tools/lang_audio/gow2_lang_audio.py): with --eu each language also gets
VOICE_<l>_nx.bin (the European dubs of the VAG / VPK streams, sector-aligned, past the WADs; its TOC points the USA
names at them) and, with --movies, <l>_mov/<NAME>.PSS.dub (GOWDUB2: the language's sound track for the USA movie) with
a `dub <lsn> <size> <file>` line per speaking movie (--psw: the 16:9 PSW files too; the game plays the PSS);
--movie-langs: movie dubs for those languages only (the installed overlay: it fr de es, Russian keeps English movies).

usage: python -I tools/pad_icons/make_overlay.py <disc folder> <out folder> [--eu <European disc folder>]
           [--movies | --movie-langs it,fr,...] [--psw] [--langs it,fr,...]
"""
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gow2_pad_icons  # noqa: E402

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'texts'))
import gow2_texts  # noqa: E402  (the Switch wording of the message table, docs/texts.md)
import gow2_langs  # noqa: E402  (the European disc's languages)

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'lang_audio'))
import gow2_lang_audio  # noqa: E402  (dubbed voices and movie tracks)

SECTOR = 2048
SPLIT = 10_000_000
FILES = ['R_PERMA.WAD', 'R_SHELLA.WAD']


def read_layout(disc):
    layout, sectors = {}, 0
    for line in open(os.path.join(disc, '.disc_layout')):
        f = line.split()
        if f and f[0] == 'file':
            layout[f[3]] = (int(f[1]), int(f[2]))
        elif f and f[0] == 'sectors':
            sectors = int(f[1])
    return layout, sectors


def read_toc(disc):
    toc = open(os.path.join(disc, 'GODOFWAR.TOC'), 'rb').read()
    n = struct.unpack_from('<I', toc)[0]
    return toc, n, {toc[4 + 36 * i:28 + 36 * i].split(b'\0')[0].decode('latin1'): i for i in range(n)}


def disc_file(disc, name):
    """one file of the disc's PAKs (its first copy)"""
    toc, n, entries = read_toc(disc)
    size, copies, first = struct.unpack_from('<III', toc, 4 + 36 * entries[name] + 24)
    pak, sector = divmod(struct.unpack_from('<I', toc, 4 + 36 * n + 4 * first)[0], SPLIT)
    with open(os.path.join(disc, ['PART1.PAK', 'PART2.PAK'][pak]), 'rb') as f:
        f.seek(sector * SECTOR)
        return f.read(size)


def make(disc, out, lang='en', eu=None, movies=False, psw=False):
    layout, sectors = read_layout(disc)
    toc_lsn, toc_size = layout['GODOFWAR.TOC']
    paks = [layout['PART1.PAK'], layout['PART2.PAK']]
    toc, n, entries = read_toc(disc)
    toc = bytearray(toc)
    assert len(toc) == toc_size
    table = 4 + 36 * n
    os.makedirs(out, exist_ok=True)
    tag = '' if lang == 'en' else f'_{lang}'
    next_lsn = sectors  # past the end of the disc, inside PART2's range
    lines = []
    for name in FILES:
        i = entries[name]
        size, copies, first = struct.unpack_from('<III', toc, 4 + 36 * i + 24)
        new = disc_file(disc, name)
        if lang != 'en':
            letter = gow2_langs.LETTER[lang]
            if name == 'R_PERMA.WAD':
                ploc = disc_file(eu, f'R_PLOC{letter}.WAD')
                new = gow2_langs.put_table(new, gow2_langs.table(new, ploc, lang))
                if lang == 'ru':
                    new = gow2_langs.ru_font(new, ploc, 'FLP_HUDA', 'FLP_HUDR')
            elif lang == 'ru':
                new = gow2_langs.ru_font(new, disc_file(eu, 'R_SHELLR.WAD'), 'FLP_ShellA', 'FLP_ShellR')
        new = gow2_pad_icons.apply(new, verbose=True)
        if name == 'R_PERMA.WAD' and lang == 'en':
            new = gow2_texts.apply(new, verbose=True)
        own = name == 'R_PERMA.WAD' or lang == 'ru'  # the other languages share English's R_SHELLA_nx.WAD
        outname = name.replace('.WAD', (tag if own else '') + '_nx.WAD')
        open(os.path.join(out, outname), 'wb').write(new)
        offset = next_lsn - paks[1][0]
        if (offset * SECTOR + len(new)) >= 1 << 32:
            raise SystemExit(f'{name}: past 4 GiB of PART2')
        struct.pack_into('<I', toc, 4 + 36 * i + 24, len(new))
        for c in range(copies):  # every copy reads the new file
            struct.pack_into('<I', toc, table + 4 * (first + c), SPLIT + offset)
        lines.append(f'file {next_lsn} {len(new)} {outname}')
        next_lsn += (len(new) + SECTOR - 1) // SECTOR
    if lang != 'en':
        next_lsn = voices(disc, eu, lang, out, toc, n, entries, paks, next_lsn, lines)
        if movies:
            lines += dubs(disc, eu, lang, out, entries, paks, psw)
    tocname = f'GODOFWAR{tag}_nx.toc'
    open(os.path.join(out, tocname), 'wb').write(toc)
    what = 'USA disc with Switch button icons' if lang == 'en' else \
        f'USA disc, {lang} text, voices and movie sound from the European disc, Switch button icons and wording'
    head = [f'# {lang}_{lang}_nx: {what} (tools/pad_icons/make_overlay.py)',
            f'sectors {next_lsn}', f'file {toc_lsn} {len(toc)} {tocname}']
    open(os.path.join(out, f'{lang}_{lang}_nx.layout'), 'w', newline='\n').write('\n'.join(head + lines) + '\n')
    print(f'{out}: {lang}_{lang}_nx.layout, {len(FILES)} WADs past LSN {sectors}')


def voices(disc, eu, lang, out, toc, n, entries, paks, next_lsn, lines):
    """VOICE_<l>_nx.bin at next_lsn, the TOC's VAG / VPK entries pointed at its dubs; returns the next free LSN"""
    table = 4 + 36 * n
    blob = bytearray()
    for name, data in gow2_lang_audio.voices(disc, eu, lang):
        i = entries[name]
        size, copies, first = struct.unpack_from('<III', toc, 4 + 36 * i + 24)
        offset = next_lsn + len(blob) // SECTOR - paks[1][0]
        struct.pack_into('<I', toc, 4 + 36 * i + 24, len(data))
        for c in range(copies):
            struct.pack_into('<I', toc, table + 4 * (first + c), SPLIT + offset)
        blob += data + bytes(-len(data) % SECTOR)
    if not blob:
        return next_lsn
    end = next_lsn + len(blob) // SECTOR - paks[1][0]
    if end * SECTOR >= 1 << 32:
        raise SystemExit(f'{lang} voices: past 4 GiB of PART2')
    name = f'VOICE_{lang}_nx.bin'
    open(os.path.join(out, name), 'wb').write(blob)
    lines.append(f'file {next_lsn} {len(blob)} {name}')
    return next_lsn + len(blob) // SECTOR


def dubs(disc, eu, lang, out, entries, paks, psw):
    """<l>_mov/<NAME>.dub per speaking movie; returns the layout's dub lines"""
    toc, n, _ = read_toc(disc)
    folder = f'{lang}_mov'
    os.makedirs(os.path.join(out, folder), exist_ok=True)
    lines = []
    for name, src in gow2_lang_audio.speaking_movies(disc, eu):
        if name.endswith('.PSW') and not psw:
            continue
        movie = disc_file(disc, name)
        dub = gow2_lang_audio.dub_file(movie, disc_file(eu, src), gow2_lang_audio.DIGIT[lang])
        if dub is None:
            continue  # no speech: one track only
        size, copies, first = struct.unpack_from('<III', toc, 4 + 36 * entries[name] + 24)
        pak, sector = divmod(struct.unpack_from('<I', toc, 4 + 36 * n + 4 * first)[0], SPLIT)
        lsn = paks[pak][0] + sector
        path = f'{folder}/{name}.dub'
        open(os.path.join(out, path), 'wb').write(dub)
        lines.append(f'dub {lsn} {size} {path}')
    return lines


def main(disc, out, eu=None, movies=False, psw=False, langs=None):
    make(disc, out)
    if eu:
        for lang in gow2_langs.LETTER:
            if not langs or lang in langs:
                make(disc, out, lang, eu, movies is True or lang in (movies or ()), psw)


if __name__ == '__main__':
    a = sys.argv[1:]
    eu = None
    if '--eu' in a:
        k = a.index('--eu')
        eu = a[k + 1]
        del a[k:k + 2]
    langs = None
    if '--langs' in a:
        k = a.index('--langs')
        langs = a[k + 1].split(',')
        del a[k:k + 2]
    movies = False
    if '--movie-langs' in a:
        k = a.index('--movie-langs')
        movies = a[k + 1].split(',')
        del a[k:k + 2]
    flags = {f for f in ('--movies', '--psw') if f in a}
    a = [x for x in a if x not in flags]
    if len(a) != 2:
        sys.exit(__doc__)
    main(a[0], a[1], eu, True if '--movies' in flags else movies, '--psw' in flags, langs)
