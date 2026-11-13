"""God of War II: the European disc's languages on the USA executable (docs/texts.md "European languages").

The European disc (SCES-54206, docs/disc.md) keeps every language's message table in R_PLOC<L>.WAD (L = U UK English,
F French, G German, I Italian, S Spanish, R Russian), next to its own HUD (MDL_HUD<L>_0, FLP_HUD<L>, font atlas) and
R_SHELL<L>.WAD. Its WADs are a later build than the USA ones (other texture names, other FLP layouts), so they are not
loaded as they are: the overlay keeps the USA R_PERMA / R_SHELLA and changes only

- the message table (MSGS_TXT, MSGS_COUNT, MSGS_LINES): the USA message list (ids, order, the T/H suffixes), every
  message with the European lines of the same id (the USA-only 36-45 stay English), then the Switch wording of this
  file (save data instead of memory card, the + / - Buttons, no analog / DUALSHOCK 2), as tools/texts/gow2_texts.py
  does for English;
- Russian only: the font. The USA font (FLP_HUDA / FLP_ShellA: ASCII + Latin-1, a 256-entry byte map) has no
  Cyrillic. The Russian font is a 127-glyph code point list; Russian text writes the letters that look like Latin ones
  (а в е м н о р с т х and capitals) as Latin letters, and the Russian font draws b h m t as в н м т. `ru_font()`
  copies the Russian font record, its glyph meshes (into the USA glyph mesh slots) and its atlas
  (GFX_GodOfWarRussian into GFX_GodOfWarEurope, same size) and re-points the FLP's static labels to the new glyphs.

usage: python -I tools/texts/gow2_langs.py check <disc_eu> <lang>    PS2 words / missing glyphs left (lang fr de it es ru)
       python -I tools/texts/gow2_langs.py list <R_PERMA.WAD> [regex] (as gow2_texts.py list, any table)
"""
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), 'pad_icons'))
import gow2_texts  # noqa: E402
import flp2  # noqa: E402

U16, U32 = flp2.U16, flp2.U32
LETTER = {'fr': 'F', 'de': 'G', 'it': 'I', 'es': 'S', 'ru': 'R'}
GAME = 'God of War II'  # the European tables write the name without a mark

# ---- Russian: the font's Latin stand-ins --------------------------------------------------------------------------
RU_LATIN = str.maketrans('АВЕМНОРСТХавемнорстх', 'ABEMHOPCTXabemhopctx')


def ru(s):
    """Russian text as the European table writes it (Latin stand-ins for the letters the font has no Cyrillic for)"""
    return s.translate(RU_LATIN)


# ---- Switch wording (each list has the line count of the European message; checked in reword) -------------------
WORDING = {
    'fr': {
        '4455': ['Veuillez connecter', 'une manette.'],
        '4456': ['Veuillez connecter une manette', 'pour continuer.', ' '],
        '4457': ['La manette', 'a été déconnectée.'],
        '4500': ['Données de sauvegarde', ' '],
        '4501': ['Données de sauvegarde', ' '],
        '4502': ['Sélectionnez les données à charger.', ' '],
        '4503': ['Sélectionnez un emplacement de sauvegarde.', ' '],
        '4504': ['Sauvegarde des données', f'de {GAME}', 'en cours.'],
        '4505': ['Ne quittez pas le jeu', "et n'éteignez pas", 'la console.'],
        '4506': ['Créer de nouvelles', 'données de sauvegarde', f'de {GAME} ?'],
        '4507': ['Écraser ces', 'données de sauvegarde', f'de {GAME} ?'],
        '4508': ['Aucune donnée de sauvegarde', f'de {GAME}', "n'a été trouvée."],
        '4509': ['Erreur lors du chargement', 'des données de sauvegarde', f'de {GAME}.'],
        '4510': ['Erreur lors de la sauvegarde', 'des données', f'de {GAME}.'],
        '4511': ['Erreur lors de la création', 'des données de sauvegarde', f'de {GAME}.'],
        '4512': ['Erreur lors de la lecture', 'des données de sauvegarde', f'de {GAME}.'],
        '4513': ['Chargement des données', f'de {GAME}', 'en cours.'],
        '4514': ['Charger ces', 'données de sauvegarde', f'de {GAME} ?'],
        '4515': ['Espace libre insuffisant', 'pour créer', 'de nouvelles données', 'de sauvegarde.'],
        '4516': ['Création des données', f'de {GAME}', 'en cours.'],
        '4517': [f'Aucune donnée de {GAME}', "n'a encore été créée."],
        '4518': ['Les données de sauvegarde', 'ne sont pas disponibles.'],
        '4519': ['Données de sauvegarde', 'trouvées.'],
        '4520': ['Espace libre insuffisant', 'pour créer de nouvelles', 'données de sauvegarde.'],
        '4522': ['Espace libre insuffisant', 'pour créer', 'de nouvelles données', 'de sauvegarde.'],
        '4523': ['Les données de sauvegarde contiennent', 'des Trésors débloqués', 'mais aucune partie sauvegardée.'],
        '4526': ['Données de sauvegarde créées.'],
        '4527': ['Créer des données de sauvegarde ?'],
        '4533': ['Les données de sauvegarde', 'ne sont pas disponibles.'],
    },
    'de': {
        '4455': ['Bitte schließen Sie', 'einen Controller an.'],
        '4456': ['Bitte schließen Sie einen Controller an,', 'um fortzufahren.', ' '],
        '4457': ['Der Controller', 'wurde getrennt.'],
        '4500': ['Speicherdaten', ' '],
        '4501': ['Speicherdaten', ' '],
        '4502': ['Wählen Sie die Speicherdaten zum Laden.', ' '],
        '4503': ['Wählen Sie, wo gespeichert werden soll.', ' '],
        '4504': ['Speicherdaten von', GAME, 'werden gespeichert.'],
        '4505': ['Beenden Sie das Spiel nicht', 'und schalten Sie', 'die Konsole nicht aus.'],
        '4506': ['Neue Speicherdaten', f'von {GAME}', 'erstellen?'],
        '4507': ['Diese Speicherdaten', f'von {GAME}', 'überschreiben?'],
        '4508': ['Es wurden keine', f'Speicherdaten von {GAME}', 'gefunden.'],
        '4509': ['Fehler beim Laden', 'der Speicherdaten', f'von {GAME}.'],
        '4510': ['Fehler beim Speichern', 'der Speicherdaten', f'von {GAME}.'],
        '4511': ['Fehler beim Erstellen', 'der Speicherdaten', f'von {GAME}.'],
        '4512': ['Fehler beim Lesen', 'der Speicherdaten', f'von {GAME}.'],
        '4513': ['Speicherdaten von', GAME, 'werden geladen.'],
        '4514': ['Diese Speicherdaten', f'von {GAME}', 'laden?'],
        '4515': ['Nicht genügend', 'freier Speicher,', 'um neue Speicherdaten', 'zu erstellen.'],
        '4516': ['Speicherdaten von', GAME, 'werden erstellt.'],
        '4517': ['Es wurden noch keine Speicherdaten', f'von {GAME} erstellt.'],
        '4518': ['Speicherdaten', 'sind nicht verfügbar.'],
        '4519': ['Speicherdaten', 'gefunden.'],
        '4520': ['Nicht genügend freier Speicher,', 'um neue Speicherdaten', 'zu erstellen.'],
        '4522': ['Nicht genügend', 'freier Speicher,', 'um neue Speicherdaten', 'zu erstellen.'],
        '4523': ['Die Speicherdaten enthalten', 'freigeschaltete Schätze,', 'aber keine gespeicherten Spiele.'],
        '4526': ['Speicherdaten erstellt.'],
        '4527': ['Möchten Sie Speicherdaten erstellen?'],
        '4533': ['Speicherdaten', 'sind nicht verfügbar.'],
    },
    'it': {
        '4455': ['Collega', 'un controller.'],
        '4456': ['Collega un controller', 'per continuare.', ' '],
        '4457': ['Il controller', 'è stato scollegato.'],
        '4500': ['Dati di salvataggio', ' '],
        '4501': ['Dati di salvataggio', ' '],
        '4502': ['Seleziona i dati da caricare.', ' '],
        '4503': ['Seleziona dove salvare la partita.', ' '],
        '4504': ['Salvataggio dei dati', f'di {GAME}', 'in corso.'],
        '4505': ['Non chiudere il gioco', 'e non spegnere', 'la console.'],
        '4506': ['Creare nuovi', 'dati di salvataggio', f'di {GAME}?'],
        '4507': ['Sovrascrivere questi', 'dati di salvataggio', f'di {GAME}?'],
        '4508': ['Nessun dato di salvataggio', f'di {GAME}', 'trovato.'],
        '4509': ['Errore durante il caricamento', 'dei dati di salvataggio', f'di {GAME}.'],
        '4510': ['Errore durante il salvataggio', 'dei dati', f'di {GAME}.'],
        '4511': ['Errore durante la creazione', 'dei dati di salvataggio', f'di {GAME}.'],
        '4512': ['Errore durante la lettura', 'dei dati di salvataggio', f'di {GAME}.'],
        '4513': ['Caricamento dei dati', f'di {GAME}', 'in corso.'],
        '4514': ['Caricare questi', 'dati di salvataggio', f'di {GAME}?'],
        '4515': ['Spazio libero', 'insufficiente', 'per creare nuovi', 'dati di salvataggio.'],
        '4516': ['Creazione dei dati', f'di {GAME}', 'in corso.'],
        '4517': ['Non sono ancora stati creati', f'dati di salvataggio di {GAME}.'],
        '4518': ['I dati di salvataggio', 'non sono disponibili.'],
        '4519': ['Dati di salvataggio', 'trovati.'],
        '4520': ['Spazio libero insufficiente', 'per creare nuovi', 'dati di salvataggio.'],
        '4522': ['Spazio libero', 'insufficiente', 'per creare nuovi', 'dati di salvataggio.'],
        '4523': ['I dati di salvataggio contengono', 'tesori sbloccati', 'ma nessun salvataggio.'],
        '4526': ['Dati di salvataggio creati.'],
        '4527': ['Vuoi creare i dati di salvataggio?'],
        '4533': ['I dati di salvataggio', 'non sono disponibili.'],
    },
    'es': {
        '4455': ['Conecta', 'un mando.'],
        '4456': ['Conecta un mando', 'para continuar.', ' '],
        '4457': ['El mando', 'se ha desconectado.'],
        '4500': ['Datos de guardado', ' '],
        '4501': ['Datos de guardado', ' '],
        '4502': ['Selecciona los datos que quieres cargar.', ' '],
        '4503': ['Selecciona dónde quieres guardar.', ' '],
        '4504': ['Guardando', 'los datos de guardado', f'de {GAME}.'],
        '4505': ['No cierres el juego', 'ni apagues', 'la consola.'],
        '4506': ['¿Crear nuevos', 'datos de guardado', f'de {GAME}?'],
        '4507': ['¿Sobrescribir estos', 'datos de guardado', f'de {GAME}?'],
        '4508': ['No se han encontrado', 'datos de guardado', f'de {GAME}.'],
        '4509': ['Error al cargar', 'los datos de guardado', f'de {GAME}.'],
        '4510': ['Error al guardar', 'los datos de guardado', f'de {GAME}.'],
        '4511': ['Error al crear', 'los datos de guardado', f'de {GAME}.'],
        '4512': ['Error al leer', 'los datos de guardado', f'de {GAME}.'],
        '4513': ['Cargando', 'los datos de guardado', f'de {GAME}.'],
        '4514': ['¿Cargar estos', 'datos de guardado', f'de {GAME}?'],
        '4515': ['No hay suficiente', 'espacio libre', 'para crear nuevos', 'datos de guardado.'],
        '4516': ['Creando', 'los datos de guardado', f'de {GAME}.'],
        '4517': ['Todavía no se han creado', f'datos de guardado de {GAME}.'],
        '4518': ['Los datos de guardado', 'no están disponibles.'],
        '4519': ['Se han encontrado', 'datos de guardado.'],
        '4520': ['No hay suficiente espacio libre', 'para crear nuevos', 'datos de guardado.'],
        '4522': ['No hay suficiente', 'espacio libre', 'para crear nuevos', 'datos de guardado.'],
        '4523': ['Los datos de guardado contienen', 'tesoros desbloqueados', 'pero no partidas guardadas.'],
        '4526': ['Datos de guardado creados.'],
        '4527': ['¿Quieres crear datos de guardado?'],
        '4533': ['Los datos de guardado', 'no están disponibles.'],
    },
    'ru': {k: [ru(x) for x in v] for k, v in {
        '4455': ['Подключите', 'контроллер.'],
        '4456': ['Подключите контроллер,', 'чтобы продолжить.', ' '],
        '4457': ['Контроллер', 'отключен.'],
        '4500': ['Данные сохранения', ' '],
        '4501': ['Данные сохранения', ' '],
        '4502': ['Выберите данные для загрузки.', ' '],
        '4503': ['Выберите место для сохранения.', ' '],
        '4504': ['Идет сохранение', 'данных', f'{GAME}.'],
        '4505': ['Не закрывайте игру', 'и не выключайте', 'консоль.'],
        '4506': ['Создать новые', 'данные сохранения', f'{GAME}?'],
        '4507': ['Перезаписать эти', 'данные сохранения', f'{GAME}?'],
        '4508': ['Данные сохранения', GAME, 'не найдены.'],
        '4509': ['Ошибка загрузки', 'данных сохранения', f'{GAME}.'],
        '4510': ['Ошибка сохранения', 'данных', f'{GAME}.'],
        '4511': ['Ошибка создания', 'данных сохранения', f'{GAME}.'],
        '4512': ['Ошибка чтения', 'данных сохранения', f'{GAME}.'],
        '4513': ['Идет загрузка', 'данных', f'{GAME}.'],
        '4514': ['Загрузить эти', 'данные сохранения', f'{GAME}?'],
        '4515': ['Недостаточно', 'свободного места', 'для создания новых', 'данных сохранения.'],
        '4516': ['Идет создание', 'данных', f'{GAME}.'],
        '4517': [f'Данные сохранения {GAME}', 'еще не созданы.'],
        '4518': ['Данные сохранения', 'недоступны.'],
        '4519': ['Данные сохранения', 'найдены.'],
        '4520': ['Недостаточно свободного места', 'для создания новых', 'данных сохранения.'],
        '4522': ['Недостаточно', 'свободного места', 'для создания новых', 'данных сохранения.'],
        '4523': ['Данные сохранения', 'содержат только', 'данные о сокровищах.'],
        '4526': ['Данные сохранения созданы.'],
        '4527': ['Создать данные сохранения?'],
        '4533': ['Данные сохранения', 'недоступны.'],
    }.items()},
}

# single-line rewording (regex -> text) on every line except the disc messages 4450-4453 (cannot show on the Switch)
SUBS = {
    'fr': [(r'la [Tt]ouche SELECT', 'le bouton -'), (r'la [Tt]ouche START', 'le bouton +'),
           (r'le joystick analogique droit', 'le stick droit')],
    'de': [(r'die SELECT-Taste', 'den Minus-Knopf'), (r'der SELECT-Taste', 'dem Minus-Knopf'),
           (r'die START-Taste', 'den Plus-Knopf'), (r'START-Taste', 'Plus-Knopf'), (r'Analog-Stick', 'Stick')],
    'it': [(r'il tasto SELECT', 'il pulsante -'), (r'il tasto START', 'il pulsante +'),
           (r'la levetta analogica destra', 'la levetta destra')],
    'es': [(r'el botón SELECT', 'el botón -'), (r'el botón START', 'el botón +'),
           (r'el joystick analógico derecho', 'el joystick derecho')],
    'ru': [(ru('кнопку Select'), ru('кнопку -')), (ru('кнопку Start'), ru('кнопку +'))],
}

PS2_WORDS = re.compile(r'(?i)memory card|\(PS2|dualshock|playstation|magicgate|PS2_MemoryCard_CardSlot|'
                       r'(?-i:\bSTART\b|\bSELECT\b)|'
                       r'analog|аналог|' + re.escape(ru('аналог')) + '|' + re.escape(ru('кнопку')) + r' (Start|Select)')
DISC_MSGS = re.compile(r'\*44(50|51|52|53)\*')


def fix_chars(line, lang):
    """the European tables write the trade mark as U+0099 (the USA font has the registered mark instead) and Spanish
    opening question marks as U+FFFD (the table was converted with a broken code page)"""
    line = line.replace('\x99', '®') if lang != 'ru' else line.replace('\x99', '™')
    return line.replace('�', '¿').replace('–', '-')  # en dash: no glyph in the font


def merge(usa, pal, lang):
    """the USA message list with every message's European lines (same id); the USA-only ones stay English"""
    by_num = {gow2_texts.key_id(k).rstrip('TH'): lines for k, lines in pal}
    out = []
    for k, lines in usa:
        new = by_num.get(gow2_texts.key_id(k).rstrip('TH'))
        out.append((k, [fix_chars(x, lang) for x in new] if new is not None else list(lines)))
    return out


def reword(msgs, lang):
    by_num = {gow2_texts.key_id(k).rstrip('TH'): i for i, (k, _) in enumerate(msgs)}
    out = [(k, list(lines)) for k, lines in msgs]
    for mid, new in WORDING[lang].items():
        i = by_num[mid]
        if len(new) != len(out[i][1]):
            raise ValueError(f'{lang} {mid}: {len(new)} lines, the table has {len(out[i][1])}')
        out[i] = (out[i][0], list(new))
    # 4534, the save count label of the Load / Save screen: the European executable prints "<word>: [/:mcSave]/10"
    # from the table, the USA one only "<word>:" and draws the count and "/10" itself (FLP_ShellA's static label)
    subs = [(re.compile(r'\s*\[/:mcSave\]/10'), '')]
    subs += [(re.compile(a), b) for a, b in SUBS[lang]]
    for k, lines in out:
        if DISC_MSGS.fullmatch(k):
            continue
        for n, line in enumerate(lines):
            for a, b in subs:
                line = a.sub(b, line)
            lines[n] = line
    return out


def table(usa_wad, pal_wad, lang):
    return reword(merge(gow2_texts.read(usa_wad), gow2_texts.read(pal_wad), lang), lang)


def put_table(wad, msgs):
    """the WAD with this message table (MSGS_TXT grows when needed; MSGS_COUNT / MSGS_LINES follow the table)"""
    data = gow2_texts.build(msgs)
    count, lines = gow2_texts.counts(msgs)
    out = b''
    for p, tag, fl, size, name in flp2.wad_chunks(wad):
        end = p + 32 + ((0 if tag == 0 else size) + 15 & ~15)
        rec = wad[p:end]
        if name == 'MSGS_COUNT' and tag == 0:
            rec = struct.pack('<HHI', tag, fl, count) + wad[p + 8:p + 32]
        elif name == 'MSGS_LINES' and tag == 0:
            rec = struct.pack('<HHI', tag, fl, lines) + wad[p + 8:p + 32]
        elif name == 'MSGS_TXT':
            n = max(size, len(data))
            rec = flp2.chunk(tag, fl, name, data + b'\0' * (n - len(data)))
        out += rec
    out += wad[len(out):]  # the walk's tail (none in these WADs)
    flp2.wad_chunks(out)
    return out


# ---- fonts --------------------------------------------------------------------------------------------------------
def _find(wad, name, nonempty=True):
    for p, tag, fl, size, n in flp2.wad_chunks(wad):
        if n == name and (size > 0 or not nonempty) and tag == 1:
            return p, fl, size
    raise KeyError(name)


def _font(d):
    """FLP body -> (font record start, font end, header pos, chars, flags, [(meshref pos, part)], adv pos, map pos, n)"""
    f = flp2.FLP(d)
    q = flp2.FLP.__new__(flp2.FLP)
    q.d, q.p = d, 0x5c + 4 * f.counts[0]
    q._meshrefs(f.counts[1])
    if f.counts[2] != 1:
        raise ValueError('expected one font')
    start = q.p
    r = q._take(0x24)
    chars, flags = U32(d, r + 0x10), U16(d, r + 0x20)
    refs = q._meshrefs(chars) if flags & 6 else []
    adv = q._take(2 * chars)
    q._pad()
    nmap = 0x100 if flags & 1 else chars
    mp = q._take(2 * nmap)
    q._pad()
    return f, start, q.p, r, chars, flags, [(x, U16(d, x + 4)) for x, _ in refs], adv, mp, nmap


def charset(d):
    """the code points a font can draw (byte map: index = code point < 256; list: the code points)"""
    f, s, e, r, chars, flags, refs, adv, mp, nmap = _font(d)
    vals = [U16(d, mp + 2 * i) for i in range(nmap)]
    if flags & 1:
        return {i: v for i, v in enumerate(vals) if v != 0xffff}
    return {v: i for i, v in enumerate(vals)}


def missing(msgs, cs):
    """characters of the table the font cannot draw (tags [..] and spaces left out)"""
    bad = {}
    for k, lines in msgs:
        for line in lines:
            for c in re.sub(r'\[[^\]]*\]', '', line):
                if c not in ' \t' and ord(c) not in cs:
                    bad.setdefault(c, k)
    return bad


def _labels(d, f):
    """static label glyph positions: [(pos of u16 glyph index)] (render commands: flags byte, bit0 font u16 + size
    u16, bit2 colour u32, bit3 / bit1 u16 offsets, bit7 count byte + count x (u16 glyph, u16 x))"""
    out = []
    for r, c in f.labels:
        n = U32(d, r + 0x18)
        q = c
        while q < c + n:
            b = d[q]
            q += 1
            if b & 1:
                q += 4
            if b & 4:
                q += 4
            if b & 8:
                q += 2
            if b & 2:
                q += 2
            if b & 0x80:
                cnt = d[q]
                q += 1
                out += [q + 4 * i for i in range(cnt)]
                q += 4 * cnt
            if b & 0x70:
                raise ValueError(f'label command {b:#x} not understood')
        if q != c + n:
            raise ValueError('label walk')
    return out


def _mesh_with(usa_m, pal_m, slots, glyph_parts):
    """the USA mesh with the European glyph parts in the USA glyph slots (unused slots: a copy of the last glyph);
    the part header's +8 is the part number + 1"""
    u, p = flp2.Mesh(usa_m), flp2.Mesh(pal_m)
    n = len(u.parts) - 1
    body = [usa_m[u.parts[i]:u.parts[i + 1]] for i in range(n)]
    for j, s in enumerate(slots):
        k = glyph_parts[min(j, len(glyph_parts) - 1)]
        body[s] = pal_m[p.parts[k]:p.parts[k + 1]]
    head = bytearray(usa_m[:0x18 + 4 * n])
    off = 0x18 + 4 * n
    assert off == u.parts[0]
    out = bytearray()
    for i, b in enumerate(body):
        struct.pack_into('<I', head, 0x18 + 4 * i, off + len(out))
        b = bytearray(b)
        struct.pack_into('<I', b, 8, i + 1)
        out += b
    struct.pack_into('<I', head, 4, off + len(out))
    return bytes(head + out + usa_m[u.parts[-1]:])


def ru_font(usa_wad, pal_wad, flp_usa, flp_pal, atlas_usa='GodOfWarEurope', atlas_pal='GodOfWarRussian'):
    """the USA WAD (R_PERMA or R_SHELLA) drawing with the European Russian font"""
    wad = bytearray(usa_wad)
    fp, ffl, fsize = _find(usa_wad, flp_usa)
    d = usa_wad[fp + 32:fp + 32 + fsize]
    pp, _, psize = _find(pal_wad, flp_pal)
    e = pal_wad[pp + 32:pp + 32 + psize]
    fu, us, ue, ur, uc, ufl, urefs, uadv, ump, _ = _font(d)
    fe, es, ee, er, ec, efl, erefs, eadv, emp, _ = _font(e)
    uparts = [x for _, x in urefs]
    eparts = [x for _, x in erefs]
    assert uparts == list(range(uparts[0], uparts[0] + len(uparts))) and len(eparts) <= len(uparts)
    assert eparts == list(range(eparts[0], eparts[0] + len(eparts)))
    # meshes: the last MDL_<x>_0 before each FLP
    def mesh_of(w, flp_pos):
        best = None
        for p, tag, fl, size, n in flp2.wad_chunks(w):
            if p >= flp_pos:
                break
            if tag == 1 and size > 4 and U32(w, p + 32) == 0x1000f:
                best = (p, fl, size, n)
        return best
    mu, me = mesh_of(usa_wad, fp), mesh_of(pal_wad, pp)
    new_mesh = _mesh_with(usa_wad[mu[0] + 32:mu[0] + 32 + mu[2]], pal_wad[me[0] + 32:me[0] + 32 + me[2]],
                          uparts, eparts)
    # font record: the USA header (chars, flags from the Russian one), the Russian glyph refs / advances / map,
    # glyph parts moved to the USA slots
    font = bytearray(e[es:ee])
    hdr = bytearray(d[ur:ur + 0x24])
    struct.pack_into('<I', hdr, 0x10, ec)
    struct.pack_into('<H', hdr, 0x20, efl)
    font[er - es:er - es + 0x24] = hdr
    for x, part in erefs:
        struct.pack_into('<H', font, x - es + 4, uparts[0] + part - eparts[0])
    # static labels: same characters, Russian glyph numbers (lower case Latin -> capitals: the Russian font draws
    # b h m t as Cyrillic)
    ucs = {v: k for k, v in charset(d).items()}  # glyph -> code point (USA)
    ecs = charset(e)  # code point -> glyph (Russian)
    body = bytearray(d)
    for q in _labels(d, fu):
        cp = ucs[U16(d, q)]
        ch = chr(cp).upper() if chr(cp).isascii() else chr(cp)
        struct.pack_into('<H', body, q, ecs[ord(ch)])
    body = bytes(body[:us]) + bytes(font) + bytes(body[ue:])
    flp2.FLP(body)
    # atlas: same size GFX / PAL bodies
    for kind in ('GFX_', 'PAL_'):
        a, _, asz = _find(usa_wad, kind + atlas_usa)
        b, _, bsz = _find(pal_wad, kind + atlas_pal)
        if asz != bsz:
            raise ValueError(f'{kind}{atlas_usa}: {asz} != {bsz}')
        wad[a + 32:a + 32 + asz] = pal_wad[b + 32:b + 32 + bsz]
    wad = bytes(wad)
    # rebuild: the mesh and the FLP records (sizes change; the WAD is walked again)
    out = b''
    for p, tag, fl, size, n in flp2.wad_chunks(wad):
        end = p + 32 + ((0 if tag == 0 else size) + 15 & ~15)
        if p == mu[0]:
            out += flp2.chunk(tag, fl, n, new_mesh)
        elif p == fp:
            out += flp2.chunk(tag, fl, n, body)
        else:
            out += wad[p:end]
    flp2.wad_chunks(out)
    return out


def check(eu, lang, usa_perm, pal_ploc):
    msgs = table(usa_perm, pal_ploc, lang)
    bad = [(k, line) for k, lines in msgs for line in lines if PS2_WORDS.search(line) and not DISC_MSGS.fullmatch(k)]
    return msgs, bad


def main(argv):
    if len(argv) >= 3 and argv[1] == 'list':
        return gow2_texts.main(argv)
    if len(argv) != 4 or argv[1] != 'check':
        sys.exit(__doc__)
    sys.stdout.reconfigure(encoding='utf-8')
    eu, lang = argv[2], argv[3]
    sys.path.insert(0, os.path.join(os.path.dirname(HERE), 'pad_icons'))
    import make_overlay
    usa = make_overlay.disc_file('disc', 'R_PERMA.WAD')
    pal = make_overlay.disc_file(eu, f'R_PLOC{LETTER[lang]}.WAD')
    msgs, bad = check(eu, lang, usa, pal)
    for k, line in bad:
        print(f'{k}\t{line}')
    _, fl, sz = _find(usa, 'FLP_HUDA')
    cs = charset(usa[_find(usa, 'FLP_HUDA')[0] + 32:][:sz]) if lang != 'ru' else \
        charset(pal[_find(pal, 'FLP_HUDR')[0] + 32:][:_find(pal, 'FLP_HUDR')[2]])
    miss = missing(msgs, cs)
    print(f'{lang}: {len(bad)} lines with PS2 words, glyphs missing: {miss}, {gow2_texts.counts(msgs)}')


if __name__ == '__main__':
    main(sys.argv)
