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

usage: python -I tools/pad_icons/make_overlay.py <disc folder> <out folder>
"""
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gow2_pad_icons  # noqa: E402

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'texts'))
import gow2_texts  # noqa: E402  (the Switch wording of the message table, docs/texts.md)

SECTOR = 2048
SPLIT = 10_000_000
FILES = ['R_PERMA.WAD', 'R_SHELLA.WAD']


def main(disc, out):
    layout = {}
    sectors = 0
    for line in open(os.path.join(disc, '.disc_layout')):
        f = line.split()
        if f and f[0] == 'file':
            layout[f[3]] = (int(f[1]), int(f[2]))
        elif f and f[0] == 'sectors':
            sectors = int(f[1])
    toc_lsn, toc_size = layout['GODOFWAR.TOC']
    paks = [layout['PART1.PAK'], layout['PART2.PAK']]
    toc = bytearray(open(os.path.join(disc, 'GODOFWAR.TOC'), 'rb').read())
    assert len(toc) == toc_size
    n = struct.unpack_from('<I', toc)[0]
    table = 4 + 36 * n
    entries = {}
    for i in range(n):
        name = toc[4 + 36 * i:28 + 36 * i].split(b'\0')[0].decode('latin1')
        entries[name] = i
    os.makedirs(out, exist_ok=True)
    next_lsn = sectors  # past the end of the disc, inside PART2's range
    lines = []
    for name in FILES:
        i = entries[name]
        size, copies, first = struct.unpack_from('<III', toc, 4 + 36 * i + 24)
        word = struct.unpack_from('<I', toc, table + 4 * first)[0]
        pak, sector = divmod(word, SPLIT)
        with open(os.path.join(disc, ['PART1.PAK', 'PART2.PAK'][pak]), 'rb') as f:
            f.seek(sector * SECTOR)
            wad = f.read(size)
        new = gow2_pad_icons.apply(wad, verbose=True)
        if name == 'R_PERMA.WAD':
            new = gow2_texts.apply(new, verbose=True)
        outname = name.replace('.WAD', '_nx.WAD')
        open(os.path.join(out, outname), 'wb').write(new)
        offset = next_lsn - paks[1][0]
        if (offset * SECTOR + len(new)) >= 1 << 32:
            raise SystemExit(f'{name}: past 4 GiB of PART2')
        struct.pack_into('<I', toc, 4 + 36 * i + 24, len(new))
        for c in range(copies):  # every copy reads the new file
            struct.pack_into('<I', toc, table + 4 * (first + c), SPLIT + offset)
        lines.append(f'file {next_lsn} {len(new)} {outname}')
        next_lsn += (len(new) + SECTOR - 1) // SECTOR
    open(os.path.join(out, 'GODOFWAR_nx.toc'), 'wb').write(toc)
    head = ['# en_en_nx: USA disc with Switch button icons (tools/pad_icons/make_overlay.py)', f'sectors {next_lsn}',
            f'file {toc_lsn} {len(toc)} GODOFWAR_nx.toc']
    open(os.path.join(out, 'en_en_nx.layout'), 'w', newline='\n').write('\n'.join(head + lines) + '\n')
    print(f'{out}: en_en_nx.layout, {len(FILES)} WADs past LSN {sectors}')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
