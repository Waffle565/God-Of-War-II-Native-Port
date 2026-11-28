"""fullcheck inventory (docs/fullcheck.md): every level, boss fight and cutscene of GoW II (USA), from the game data.
Sources (all through GODOFWAR.TOC, port/cmp2/toc.py):
  levels   = every TOC WAD that is not a resource WAD (R_*): area prefix + number (RHOD10 .. ZEUS10, CMBT* / FREE* = the
             Challenge of the Titans / arena modes of the bonus menu)
  start    = the level WAD holds an `ESC_gostart` entity (cardlevel.py --start can start it from a card)
  res      = the R_* resource WAD names the level WAD refers to (the level WAD's creature names `CRT_<X>`)
  movies   = every *.PSS in the TOC; `levels` = the level WADs whose script strings name the movie (`8:<Name>`, case-insensitive)
  bosses   = resource WADs of boss characters (BOSS_RES below: the R_ name -> boss), placed in the levels that refer to them
  scenes   = in-engine scripted scenes: the cut-scene camera entities `CAM_CC*` / `CAM_CamCC*` of each level WAD (the
             game's naming: CCHandReveal, CamCCLavaRoomIntro, CamCCCerbusIntro, ...; one scene can use several cameras)
usage: python -I inventory.py [--refresh]   -> port/fullcheck/inventory.json (cached) + a summary"""
import json, os, re, struct, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, '..', 'cmp2'))
import toc  # noqa: E402

# boss characters by resource WAD (names from the WAD strings / the boss movies; R_ names are the game's)
BOSS_RES = {
    'R_COLSUS00': 'Colossus of Rhodes', 'R_RIDER00': 'Dark Rider', 'R_RIDER10': 'Dark Rider (Griffin)',
    'R_THESEUS': 'Theseus', 'R_BARBARIAN': 'Barbarian King', 'R_MEDUSA20': 'Euryale', 'R_PERSEUS': 'Perseus',
    'R_ICARUS': 'Icarus', 'R_KRAKEN': 'Kraken', 'R_KRAKEN10': 'Kraken (2)', 'R_SISTER01': 'Lakhesis',
    'R_SISTER02': 'Atropos', 'R_SISTER3A': 'Sisters of Fate', 'R_ZEUS': 'Zeus', 'R_ZEUSBIG': 'Zeus (giant)',
    'R_ZEUSSWD': 'Zeus (Blade of Olympus)', 'R_CERBUS20': 'Cerberus Breeder', 'R_PROME00': 'Prometheus (scene)',
}
SCENE = re.compile(r'^CAM_(Cam)?CC')
OUT = os.path.join(H, 'inventory.json')


def build():
    names = sorted(toc.recs)
    lv = [n[:-4] for n in names if n.endswith('.WAD') and not n.startswith('R_')]
    movies = [n[:-4] for n in names if n.endswith('.PSS')]
    res = [n[:-4] for n in names if n.startswith('R_') and n.endswith('.WAD')]
    inv = {'levels': [], 'movies': [], 'bosses': [], 'scenes': []}
    mref = {m: [] for m in movies}
    for L in lv:
        w = toc.read(L + '.WAD')
        ss = set(m.group().decode() for m in re.finditer(rb'[\x20-\x7e]{4,}(?=\0)', w))
        up = set(s.upper() for s in ss) | set(s.split(':')[-1].upper() for s in ss)
        r = sorted(x for x in res if x in up or ('CRT_' + x[2:]) in up)
        inv['levels'].append({'id': L, 'area': re.match(r'[A-Z]+', L).group(), 'size': len(w),
                              'start': b'ESC_gostart\0' in w, 'res': r})
        for m in movies:
            if m in up:
                mref[m].append(L)
        for s in sorted(ss):
            if SCENE.match(s):
                inv['scenes'].append({'id': L + ':' + s, 'level': L, 'camera': s})
    for m in movies:
        inv['movies'].append({'id': m, 'size': toc.recs[m + '.PSS'][0], 'levels': mref[m]})
    for k, b in BOSS_RES.items():
        ls = [l['id'] for l in inv['levels'] if k in l['res'] and not l['area'] in ('CMBT', 'FREE')]
        inv['bosses'].append({'id': k, 'name': b, 'levels': ls, 'exists': k + '.WAD' in toc.recs})
    return inv


def load(refresh=False):
    if refresh or not os.path.exists(OUT):
        json.dump(build(), open(OUT, 'w'), indent=1)
    return json.load(open(OUT))


if __name__ == '__main__':
    inv = load('--refresh' in sys.argv)
    from collections import Counter
    print('levels', len(inv['levels']), dict(Counter(l['area'] for l in inv['levels'])),
          'with ESC_gostart', sum(l['start'] for l in inv['levels']))
    print('movies', len(inv['movies']), 'without a level ref', [m['id'] for m in inv['movies'] if not m['levels']])
    for b in inv['bosses']:
        print('boss', b['id'], b['name'], b['levels'])
    print('scenes', len(inv['scenes']))
