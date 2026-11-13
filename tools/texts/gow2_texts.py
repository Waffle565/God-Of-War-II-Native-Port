"""God of War II message table: the Switch wording (docs/texts.md).

Every on-screen sentence of the game (menus, save / load messages, hints, tutorials, move lists, button legends) is
in one UTF-8 text table, the MSGS_TXT record of R_PERMA.WAD (FLP_ShellA / FLP_HUDA only draw it; their own static
labels are "/10", "Total PlayTime", "3" and "R"). Layout of the table:

    *<id>[suffix]\\n          a message starts (suffix T = tutorial, H = hint, ...); MSGS_COUNT = number of such lines
    line\\n line\\n ...       its lines; MSGS_LINES = number of all other lines
    \\0                       end

Some messages are lists the game indexes by line (4000 the button legends, 4016, 4166, the move list entries; the
Load / Save header takes line 1 of 4502 or 4503 and line 2 of 4503), so every new text keeps its message's line
count; then MSGS_COUNT / MSGS_LINES stay valid. The USA table has no empty line, so a line left blank is " ". The record keeps its size
(the new table is shorter, the rest is padded with zero bytes), so nothing else in the WAD moves.

The Switch has no memory card, no card slots, no DUALSHOCK 2 and no controller ports: the save store
(docs/saves.md) is "save data". Start / Select are the + / - Buttons (ps2_pad.cpp). The font (FLP font char map) has
ASCII and Latin-1; only ASCII is used here.

usage: python -I tools/texts/gow2_texts.py list <R_PERMA.WAD> [regex]   messages (id, lines joined by " | ")
       python -I tools/texts/gow2_texts.py check <R_PERMA.WAD>          PS2 words left in the patched table
       python -I tools/texts/gow2_texts.py diff <R_PERMA.WAD>           old / new lines of every reworded message
"""
import re
import struct
import sys

GAME = 'God of War® II'

# id -> new lines (same count as the USA lines; English, the only language on the USA disc)
WORDING = {
    # controller (4454 "Unsupported controller" stays)
    '4455': ['Please connect', 'a controller.'],
    '4456': ['Please connect a controller', 'to continue.', ' '],
    '4457': ['The controller', 'has been disconnected.'],
    # save / load (native save store: one "card", no slots, nothing to insert or format)
    '4500': ['Save Data', ' '],
    '4501': ['Save Data', ' '],
    # the Load / Save screen header is line 1 of its own message + line 2 of 4503 (PC run): line 2 stays neutral
    '4502': ['Select save data to load.', ' '],
    '4503': ['Select where to save your game.', ' '],
    '4504': ['Saving', GAME, 'save data.'],
    '4505': ['Do not close the game', 'or turn off', 'the console.'],
    '4506': ['Create new', GAME, 'save data?'],
    '4507': ['Overwrite this', GAME, 'save data?'],
    '4508': [f'No {GAME}', 'save data', 'was found.'],
    '4509': ['Error loading', GAME, 'save data.'],
    '4510': ['Error saving', GAME, 'save data.'],
    '4511': ['Error creating', GAME, 'save data.'],
    '4512': ['Error reading', GAME, 'save data.'],
    '4513': ['Loading', GAME, 'save data.'],
    '4514': ['Load this', GAME, 'save data?'],
    '4515': ['There is not enough', 'free space', 'to create new', 'save data.'],
    '4516': ['Creating', GAME, 'save data.'],
    '4517': [f'No {GAME}', 'save data has been created yet.'],
    '4518': ['Save data', 'is not available.'],
    '4519': ['Save data', 'found.'],
    '4520': ['There is not enough free space', 'to create new', 'save data.'],
    '4521': ['At least 525 KB of free space is required for', f'{GAME} save data.'],
    '4522': ['There is not enough', 'free space', 'to create new', 'save data.'],
    '4523': ['The save data contains', 'unlocked Treasures', 'but no saved games.'],
    '4526': ['Save data created.'],
    '4527': ['Do you want to create save data?'],
    '4533': ['Save data', 'is not available.'],
}

# (id, old line, new line): single lines inside longer messages (tutorials, hints, the move list)
LINES = [
    ('112T', 'Press the Select Button to access it.', 'Press the - Button to access it.'),
    ('516', 'Press the Select Button to access it.', 'Press the - Button to access it.'),
    ('523T', 'Press the Select Button to access it.', 'Press the - Button to access it.'),
    ('294T', 'Press the Start Button and then use [CircleButton]', 'Press the + Button and then use [CircleButton]'),
    ('518T', 'your Weapons. Press the Start Button to access the', 'your Weapons. Press the + Button to access the'),
    ('723', 'Flick the right analog stick ([JoystickR])', 'Flick the right stick ([JoystickR])'),
]

# words that must not be left anywhere in the patched table (check); the disc messages 4450-4453 cannot show on
# the Switch (the disc is the RomFS) and stay as they are
PS2_WORDS = re.compile(r'(?i)memory card|\(PS2|dualshock|playstation|controller port|magicgate|(?<!Story )format|'
                       r'start button|select button|analog stick|PS2_MemoryCard_CardSlot|slot [12]')


def find(wad):
    """(MSGS_COUNT header pos, MSGS_LINES header pos, MSGS_TXT body pos, body size)"""
    p, pos = 0, {}
    while p + 32 <= len(wad):
        tag, _, size = struct.unpack_from('<HHI', wad, p)
        name = wad[p + 8:p + 32].split(b'\0')[0].decode('latin1')
        if name in ('MSGS_COUNT', 'MSGS_LINES', 'MSGS_TXT'):
            pos[name] = (p, size)
        p = (p + 32 + (0 if tag == 0 else size) + 15) & ~15
    return pos['MSGS_COUNT'][0], pos['MSGS_LINES'][0], pos['MSGS_TXT'][0] + 32, pos['MSGS_TXT'][1]


def parse(text):
    """[(key, [lines])] from the table text (without the final NUL)"""
    out = []
    for line in text.split('\n')[:-1]:
        if line.startswith('*'):
            out.append((line, []))
        else:
            out[-1][1].append(line)
    return out


def key_id(key):
    return key.strip('*').replace('*', '')  # '*112*T' -> '112T'


def read(wad):
    _, _, body, size = find(wad)
    raw = wad[body:body + size]
    return parse(raw[:raw.index(b'\0')].decode('utf-8'))


def counts(msgs):
    return len(msgs), sum(len(lines) for _, lines in msgs)


def reword(msgs):
    """new message list; raises when a wording entry does not match the USA table"""
    by_id = {key_id(k): i for i, (k, _) in enumerate(msgs)}
    by_num = {key_id(k).rstrip('TH'): i for i, (k, _) in enumerate(msgs)}
    out = [(k, list(lines)) for k, lines in msgs]
    for mid, new in WORDING.items():
        i = by_id.get(mid, by_num.get(mid))
        if i is None:
            raise ValueError(f'message {mid} not in the table')
        if len(new) != len(out[i][1]):
            raise ValueError(f'message {mid}: {len(new)} lines, the table has {len(out[i][1])}')
        out[i] = (out[i][0], list(new))
    for mid, old, new in LINES:
        i = by_id[mid]
        if old not in out[i][1]:
            raise ValueError(f'message {mid}: line {old!r} not found')
        out[i][1][out[i][1].index(old)] = new
    return out


def build(msgs):
    return ''.join(k + '\n' + ''.join(line + '\n' for line in lines) for k, lines in msgs).encode('utf-8') + b'\0'


def apply(wad, verbose=False):
    """the WAD with the reworded table; same size, MSGS_COUNT / MSGS_LINES unchanged"""
    wad = bytearray(wad)
    hc, hl, body, size = find(wad)
    msgs = read(wad)
    new = reword(msgs)
    assert counts(new) == counts(msgs) == (struct.unpack_from('<I', wad, hc + 4)[0],
                                           struct.unpack_from('<I', wad, hl + 4)[0])
    data = build(new)
    if len(data) > size:
        raise ValueError(f'new table {len(data)} bytes > record {size}')
    wad[body:body + size] = data + b'\0' * (size - len(data))
    if verbose:
        print(f'MSGS_TXT: {len(WORDING)} messages + {len(LINES)} lines reworded, {len(data)} of {size} bytes used')
    return bytes(wad)


def main(argv):
    if len(argv) < 3 or argv[1] not in ('list', 'check', 'diff'):
        sys.exit(__doc__)
    wad = open(argv[2], 'rb').read()
    msgs = read(wad)
    out = sys.stdout.buffer
    if argv[1] == 'list':
        pat = re.compile(argv[3]) if len(argv) > 3 else None
        for k, lines in msgs:
            s = f'{k}\t' + ' | '.join(lines)
            if not pat or pat.search(s):
                out.write((s + '\n').encode('utf-8'))
    elif argv[1] == 'check':
        bad = [(k, line) for k, lines in msgs for line in lines if PS2_WORDS.search(line)
               and not re.fullmatch(r'\*44(50|51|52|53)\*', k)]
        for k, line in bad:
            out.write(f'{k}\t{line}\n'.encode('utf-8'))
        print(f'{len(bad)} lines with PS2 words ({counts(msgs)[0]} messages, {counts(msgs)[1]} lines)')
    else:
        for (k, old), (_, new) in zip(msgs, reword(msgs)):
            if old != new:
                out.write(f'{k}\n  USA:    {" | ".join(old)}\n  Switch: {" | ".join(new)}\n'.encode('utf-8'))


if __name__ == '__main__':
    main(sys.argv)
