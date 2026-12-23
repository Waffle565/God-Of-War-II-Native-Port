"""gow2-fullcheck: test every level, boss fight and movie of GoW II on the PC build, compare with PCSX2, write a report.
docs/fullcheck.md has the method; inventory.py the item lists and where they come from.

usage: python port/fullcheck/fullcheck.py run [--quick] [--only <regex>] [--kinds level,boss,movie,tee] [--no-pcsx2]
                                              [--redo] [--max N]
       python port/fullcheck/fullcheck.py report           (report.md + index.html from state.json, no runs)
       python port/fullcheck/fullcheck.py list [--quick]   (the items and their status)
  run is resumable: an item with a result in state.json is skipped (--redo runs it again). --quick = the regression
  subset QUICK below. Every game run takes port/hw/pc_lock.sh (one game instance machine-wide) per item.
Env: FCBIN (runner dir, default port/fullcheck/bin), FC_MAD (DIFF threshold on the best-frame mad, default 9),
FC_OUT (gow2-comb10: folder for state.json, runs/, shots/, report.md, index.html instead of port/fullcheck, so a second
queue can run beside another one's suite; cards and the PCSX2 references stay shared), FC_P2REUSE=1 (gow2-fc10: reuse
the PCSX2 frames of port/pcsx2cmp/runs/FC_<run> when present instead of a new PCSX2 run).
Outputs (gitignored except report.md / index.html / state.json): runs/<item>/ (port: run.log, exit.txt, shots as jpg),
port/pcsx2cmp/runs/FC_<item>/ (PCSX2 shots), shots/<item>.jpg (PCSX2 | port | diff x4 montage), cards/st_<Level>.ps2."""
import glob, json, os, re, shutil, subprocess, sys, time
import numpy as np

H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'port', 'pcsx2cmp'))
sys.path.insert(0, H)
import imgcmp as ic  # noqa: E402
import inventory  # noqa: E402

OUT = os.path.abspath(os.environ['FC_OUT']) if os.environ.get('FC_OUT') else H
STATE = os.path.join(OUT, 'state.json')
RUNS = os.path.join(OUT, 'runs')
SHOTS = os.path.join(OUT, 'shots')
CARDS = os.path.join(H, 'cards')
P2RUNS = os.path.join(ROOT, 'port', 'pcsx2cmp', 'runs')
BASECARD = os.path.join(ROOT, 'port', 'pcsx2cmp', 'cards', 'rhodes.ps2')
BASH = r'C:\Program Files\Git\bin\bash.exe' if os.path.exists(r'C:\Program Files\Git\bin\bash.exe') else 'bash'
MADMAX = float(os.environ.get('FC_MAD', '9'))
QUICK = ['level:RHOD10', 'level:ISLE10', 'level:BOG30', 'level:PEGA50', 'level:PAL17', 'level:SPIR20',
         'level:ATLAS230', 'level:ZEUS10', 'level:PEGA10', 'level:CMBT11', 'boss:Colossus_of_Rhodes',
         'boss:Kraken', 'movie:COLOSSUSEYE', 'movie:DEATHKRAKEN', 'tee:RHOD10', 'tee:SPIR40',
         'level:RHOD50', 'boss:Zeus_Blade_of_Olympus']  # gow2-comb4: the RHOD50 / Zeus hang site (c9f467b)
TEE_LEVELS = ['RHOD10', 'ISLE20', 'BOG245', 'PEGA50', 'PAL17', 'SPIR40', 'ATLAS230', 'ZEUS10']

# pad scripts (wall-clock s from the first pad read; the load flow of docs/pcsx2-compare.md: title -> Load -> slot -> X)
LOAD = '48:ldown,50:x,54:x'
IDLE_CAPS = [62, 64, 66, 68, 70, 72, 74, 76]
PLAY = ('78:lup*3,82:square*0.2,83:square*0.2,84:square*0.2,85:triangle*0.4,87:lleft*2,90:square*0.2,91:square*0.2,'
        '92:triangle*0.4,94:x*0.2,95:lright*2,98:square*0.2,99:square*0.2,100:triangle*0.4')
PLAY_CAPS = [81, 86, 93, 99, 104]
FIGHT = ','.join('%d:%s' % (t, b) for t, b in
                 [(t, ('square*0.2' if (t // 2) % 4 else 'triangle*0.4') if t % 2 == 0 else ('lup*0.8' if t % 6 == 1 else 'square*0.2'))
                  for t in range(78, 176)])
FIGHT_CAPS = list(range(80, 180, 10))
MOVIE_CAPS = [64, 70, 76, 82, 88, 94, 100, 110]
P2STEPS = 'st=3:120;w=4.5;k=ldown;k=x;st=5:40;w=2.5;k=x;st=6:40;k=x;st=b/f/10:120;w=4;b=g:6:2'
# log line patterns
CRASH = re.compile(r'(?i)unhandled exception|access violation|segmentation|\babort|assert(ion)? fail|'
                   r'guest-branch:missing-target|fatal|\[crash\]|stack overflow|terminate called')
SUSPECT = re.compile(r'(?i)error|fail|unknown|unhandled|missing|invalid|overflow|underrun|refused|declin|timeout|'
                     r'not found|unsupported|bad |mismatch|corrupt|cpu fallback|fallback')
NUM = re.compile(r'0x[0-9a-fA-F]+|\d+(\.\d+)?')


def load_state():
    return json.load(open(STATE)) if os.path.exists(STATE) else {}


def save_state(st):
    tmp = STATE + '.tmp'
    json.dump(st, open(tmp, 'w'), indent=1, sort_keys=True)
    os.replace(tmp, STATE)


def slug(s):
    return re.sub(r'[^A-Za-z0-9]+', '_', s).strip('_')


def items():
    inv = inventory.load()
    out = []
    for l in inv['levels']:
        out.append({'id': 'level:' + l['id'], 'kind': 'level', 'level': l['id'], 'start': l['start'], 'area': l['area']})
    lv = {l['id']: l for l in inv['levels']}
    for b in inv['bosses']:
        if not b['levels'] or 'scene' in b['name']:
            continue
        L = b['levels'][-1] if b['id'] == 'R_ICARUS' else b['levels'][0]
        out.append({'id': 'boss:' + slug(b['name']), 'kind': 'boss', 'level': L, 'start': lv[L]['start'],
                    'name': b['name'], 'res': b['id']})
    for m in inv['movies']:
        out.append({'id': 'movie:' + m['id'], 'kind': 'movie', 'movie': m['id'], 'levels': m['levels']})
    for L in TEE_LEVELS:
        out.append({'id': 'tee:' + L, 'kind': 'tee', 'level': L, 'start': lv[L]['start']})
    return out


def sh(cmd, timeout=None):
    p = subprocess.run([BASH, '-c', cmd], cwd=ROOT, capture_output=True, text=True, timeout=timeout)
    return p.returncode, (p.stdout + p.stderr)


def locked(cmd, who, timeout=None):
    """cmd under the machine-wide PC run lock (taken per item, so other agents' runs can go in between)."""
    full = ('source port/hw/pc_lock.sh; pc_lock_wait "gow2-fullcheck (%s)" 14400 || exit 9; '
            'trap pc_lock_release EXIT INT TERM; %s' % (who, cmd))
    return sh(full, timeout)


def level_name(L):
    return L[0] + L[1:].lower()


# boss arenas: the level ESC_go<entity> whose translation is put into the start matrix (names from the level WADs)
BOSS_SPOT = {'R_BARBARIAN': 'warpstartdrag', 'R_PERSEUS': 'perseuscdfight', 'R_CERBUS20': 'arenastart'}


def card_for(L, matrix=None, entity=None):
    os.makedirs(CARDS, exist_ok=True)
    out = os.path.join(CARDS, 'st_%s%s%s.ps2' % (L, 'w' if matrix else '', ('_' + entity) if entity else ''))
    if os.path.exists(out):
        return out
    cmd = [sys.executable, '-I', os.path.join(ROOT, 'port', 'cmp2', 'cardlevel.py'), BASECARD, out, level_name(L)]
    cmd += ['--matrix', ','.join('%.4f' % v for v in matrix)] if matrix else ['--start']
    cmd += ['--entity', entity] if entity else []
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode or not os.path.exists(out):
        raise RuntimeError('cardlevel failed: ' + (r.stdout + r.stderr)[-300:])
    return out


def ppm_to_jpg(paths):
    from PIL import Image
    out = []
    for p in paths:
        j = os.path.splitext(p)[0] + '.jpg'
        try:
            Image.open(p).convert('RGB').save(j, quality=88)
            os.remove(p)
            out.append(j)
        except Exception:
            pass
    return out


def read_img(p):
    from PIL import Image
    return np.asarray(Image.open(p).convert('RGB'), dtype=np.float32)


def port_run(run, secs, guion, caps, env=(), card=None, timeout=None):
    d = os.path.join(RUNS, run)
    envs = ' '.join("'%s'" % e for e in env)
    cmd = '%sbash port/fullcheck/run_port.sh "%s" %d "%s" "%s" %s' % (
        ('CARD_FROM="%s" ' % card.replace('\\', '/')) if card else '', d.replace('\\', '/'), secs, guion,
        ','.join(str(c) for c in caps), envs)
    for attempt in range(8):  # run_port.sh exit 4 = free RAM < 6 GB (another agent's job): wait and retry
        rc, out = locked(cmd, run, timeout or secs + 4 * 3600)
        if rc != 4:
            break
        print('[fullcheck] %s: %s, waiting 5 min' % (run, out.strip()[-80:]), flush=True)
        time.sleep(300)
    shots = sorted(glob.glob(os.path.join(d, 'gow_pad_test_*.ppm')), key=lambda s: int(re.findall(r'_(\d+)\.ppm', s)[0]))
    ppm_to_jpg(shots)
    return rc, out, d


def parse_log(d, secs):
    """metrics + problems of one port run (run.log, exit.txt)."""
    m = {'notes': []}
    log = os.path.join(d, 'run.log')
    text = open(log, encoding='utf-8', errors='replace').read() if os.path.exists(log) else ''
    ex = open(os.path.join(d, 'exit.txt')).read().strip() if os.path.exists(os.path.join(d, 'exit.txt')) else '?'
    m['exit'] = ex
    em = re.match(r'exit (-?\d+) at (\d+)', ex)
    m['early_exit'] = bool(em) and int(em.group(2)) < secs - 4
    m['crash_lines'] = [l[:200] for l in text.splitlines() if CRASH.search(l)][:5]
    states = [int(x) for x in re.findall(r'game state \d+ -> (\d+)', text)]
    m['states'] = states[-12:]
    m['gameplay'] = 11 in states
    fps = [(float(t), float(f)) for t, f in re.findall(r'\[gow2-fps\] t=([\d.]+) fps=([\d.]+)', text)]
    m['fps_n'] = len(fps)
    late = [f for t, f in fps if t > 60]
    m['fps_min'] = min(late) if late else None
    m['fps_mean'] = round(sum(late) / len(late), 1) if late else None
    m['fps_last_t'] = fps[-1][0] if fps else None
    gm = [l for l in text.splitlines() if l.startswith('[gs-hw-mesh] gpu batches')]
    m['mesh'] = gm[-1][:160] if gm else ''
    cpu = re.findall(r'cpu batches (\d+)', gm[-1]) if gm else []
    m['cpu_batches'] = int(cpu[0]) if cpu else None
    m['warp'] = [l[:160] for l in text.splitlines() if l.startswith(('[gow2-warp]', '[gow2-movie]'))][-4:]
    hero = [l for l in text.splitlines() if l.startswith('[gow2-hero]') and ' before ' not in l]
    m['hero'] = [float(x) for x in hero[-1].split('matrix')[1].split()] if hero else None
    kinds = {}
    for l in text.splitlines():
        if SUSPECT.search(l):
            k = NUM.sub('N', l)[:120]
            kinds[k] = kinds.get(k, 0) + 1
    m['suspect'] = kinds
    m['mpeg'] = len(re.findall(r'(?i)\[mpeg', text))
    m['movie_iters'] = len(re.findall(r'\[gow2-movie\] iter/s=', text))
    # gow2-comb4: IOP IRX code that ran (PS2X_IOP_NATIVE_STATS=1 windows "compiled <module>=<n>", batches handed to IRX).
    # The Switch build has no IRX code: such a call hangs there (update_comb3's Load from the menu, docs/runtime-ram.md)
    irx = {}
    for grp in re.findall(r'\| compiled ((?:[\w.]+=\d+ ?)+)', text):
        for k, v in re.findall(r'([\w.]+)=(\d+)', grp):
            irx[k] = irx.get(k, 0) + int(v)
    m['irx'] = {k: v for k, v in irx.items() if v}
    m['irx_stops'] = sorted(set(re.findall(r'\[snd989-batch\] stops: ([^\n]*)', text)))[-2:]
    # gow2-vu1vis: VU1 runs the packet path declined = batches not drawn (docs/native-inventory.md item 3). [vu1-decl]
    # (every ~5 s: the count so far by kind.reason); the [vu1pkt] run declined lines (the first 32 + the first of every
    # kind.reason) also cover the last seconds after it and builds before it. -1: the build has no [vu1-decl] line.
    by = {}
    dl = re.findall(r'\[vu1-decl\] runs \d+ declined (\d+) window \d+ \|([^\n]*)', text)
    if dl:
        by = {k: int(v) for k, v in re.findall(r'(k-?\d+\.r\d+):(\d+)', dl[-1][1])}
    rd = re.findall(r'\[vu1pkt\] run declined #(\d+): kind (-?\d+) reason (\d+)([^\n]*)', text)
    for _, k, r, _ in rd:
        key = 'k%s.r%s' % (k, r)
        by[key] = max(by.get(key, 0), sum(1 for _, k2, r2, _ in rd if (k2, r2) == (k, r)))
    m['vu1decl'] = max(int(dl[-1][0]) if dl else 0, max((int(n) for n, _, _, _ in rd), default=0)) if (dl or rd) else -1
    m['vu1decl_by'] = by
    first = {}
    for _, k, r, rest in rd:
        first.setdefault((k, r), ('kind %s reason %s' % (k, r) + rest.split(' (skipped')[0].split(' (old')[0])[:140])
    m['vu1decl_first'] = list(first.values())[:3]
    return m


def compare(item, p2dir, portshots):
    """best port frame per PCSX2 frame (lowest mad after the +-3 px shift); montage of the worst of the best pairs."""
    refs = sorted(glob.glob(os.path.join(p2dir, 'g_*.png')))
    if not refs or not portshots:
        return None
    cands = [(p, ic.norm(read_img(p))) for p in portshots]
    res = []
    for r in refs:
        a = ic.norm(read_img(r))
        best = None
        for p, b in cands:
            s, _ = ic.scores(a, b)
            if best is None or s['mad'] < best[0]['mad']:
                best = (s, p, b, a)
        res.append(best)
    # the best pair decides (gameplay is timing-bound: enemies / animation phase differ between the two runs)
    res.sort(key=lambda x: x[0]['mad'])
    s, p, b, a = res[0]
    os.makedirs(SHOTS, exist_ok=True)
    png = os.path.join(SHOTS, slug(item) + '.png')
    dd = ic.d_full(a, b, s['shift'])
    ic.montage(a, b, dd, png)
    # largest local difference: mean |diff| of the worst 64x64 block (inside a 8 px margin) -> ranks items for review
    dm = dd.mean(axis=2)[8:-8, 8:-8]
    hh, ww = dm.shape[0] // 64 * 64, dm.shape[1] // 64 * 64
    blk = dm[:hh, :ww].reshape(hh // 64, 64, ww // 64, 64).mean(axis=(1, 3))
    ppm_to_jpg([png])
    return {'mad': s['mad'], 'blockmax': round(float(blk.max()), 1), 'psnr': s['psnr'], 'p95': s['p95'], 'lum_hi': s['lum_hi'], 'mad_all': [x[0]['mad'] for x in res],
            'port': os.path.relpath(p, OUT).replace('\\', '/'), 'montage': 'shots/' + slug(item) + '.jpg'}


def frozen(shots):
    """True when every capture after the first is the same picture (no animation at all: a hang that still presents)."""
    if len(shots) < 3:
        return False
    imgs = [ic.norm(read_img(p)) for p in shots[1:]]
    return all(float(np.abs(imgs[0] - x).mean()) < 0.3 for x in imgs[1:])


def black(shots):
    return [os.path.basename(p) for p in shots if float(read_img(p).mean()) < 4.0]


def pcsx2_run(name, card, steps):
    d = os.path.join(P2RUNS, name)
    rc, out = locked('timeout 600 python -I port/pcsx2cmp/pcsx2seq.py "%s" "%s" "%s" | tail -3' % (
        name, card.replace('\\', '/'), steps), name)
    return d, out


def judge(it, m, cmp_, shots, p2dir=None):
    """status + notes from the metrics."""
    notes = []
    if m['early_exit'] or m['crash_lines']:
        return 'CRASH', ['%s; %s' % (m['exit'], '; '.join(m['crash_lines'][:2]))]
    stopped = m['fps_last_t'] is None or m['fps_last_t'] < m['secs'] - 25
    if stopped and not shots:
        return 'HANG', ['game loop stopped at %s s (no pad reads / captures after it; last states %s)' % (m['fps_last_t'], m['states'][-3:])]
    if m.get('irx'):  # gow2-comb4: a Load / level path the Switch cannot run (no IRX code there: it hangs)
        return 'IRXCODE', ['IOP IRX code ran: %s; 989snd batch stops %s (the Switch hangs here)' % (m['irx'], m['irx_stops'])]
    if m.get('vu1decl', 0) > 0:  # gow2-vu1vis: VU1 batches the Switch does not draw (no VU1 interpreter there)
        return 'VU1DECL', ['VU1 runs declined (batches not drawn): %d, by kind.reason %s; first: %s' % (
            m['vu1decl'], m.get('vu1decl_by'), ' / '.join(m.get('vu1decl_first', [])))]
    if not m['gameplay'] and it['kind'] != 'movie':
        return 'UNREACHED', ['gameplay state 0xB never reached (states %s)' % m['states']]
    if it['kind'] == 'movie' and not m['movie_iters']:
        return 'UNREACHED', ['movie never reached its play loop (%s)' % m['warp']]
    if it.get('reach') == 'warp' and not any('arrived' in w for w in m['warp']):
        return 'UNREACHED', ['warp did not arrive: %s' % m['warp']]
    if m['fps_last_t'] is None or m['fps_last_t'] < m['secs'] - 25:
        # the fps log pauses while a movie / scene owns the frame loop: a hang only when the pictures stopped too
        if len(shots) < 3 or frozen(shots[-4:]):
            return 'HANG', ['fps log stopped at %s s of %d, last captures identical' % (m['fps_last_t'], m['secs'])]
        notes.append('fps log paused from %s s (captures still change: movie / scene)' % m['fps_last_t'])
    if m['fps_min'] is not None and m['fps_min'] < 1.0:
        notes.append('fps dropped to %.1f' % m['fps_min'])
        # gow2-ram: the first fps line after a movie averages over the movie's span (game frames stop while the movie
        # loop owns the frame), so a movie that ends inside the run always logs fps < 1: only a hang when the pictures
        # stopped too (DEATHICARUS / MIRRORPROTECT / SUMMONLAVAGEYSER / ITEMEARTHQUAKE were false HANGs, docs/fullcheck.md)
        if it['kind'] != 'movie' or len(shots) < 3 or frozen(shots[-4:]):
            return 'HANG', notes
    if frozen(shots):
        p2 = sorted(glob.glob(os.path.join(p2dir, 'g_*.png'))) if p2dir else []
        if len(p2) >= 3 and frozen([p2[0]] + p2):
            notes.append('static picture through the scripted input; the PCSX2 idle frames are static too (its input not compared)')
        else:
            return 'HANG', ['all captures identical (picture frozen)']
    if 14 in m.get('states', []):
        notes.append('Kratos died (game state 0xE, the death screen)')
    b = black(shots)
    if b and len(b) >= len(shots) - 1:
        notes.append('black captures: %d / %d' % (len(b), len(shots)))
    if cmp_ is not None and cmp_['mad'] > MADMAX:
        return 'DIFF', notes + ['PCSX2 best-pair mad %.1f (of %d refs), PSNR %.1f' % (cmp_['mad'], len(cmp_['mad_all']), cmp_['psnr'])]
    if it['kind'] == 'tee' and m.get('tee_nonzero'):
        return 'DIFF', notes + ['tee: %s' % m['tee']]
    return 'PASS', notes


def run_item(it, st, use_p2):
    iid = it['id']
    rec = {'id': iid, 'kind': it['kind'], 't': time.strftime('%Y-%m-%d %H:%M')}
    run = slug(iid)
    env, card, secs, guion, caps = ['PS2X_IOP_NATIVE_STATS=1'], None, 108, LOAD + ',' + PLAY, IDLE_CAPS + PLAY_CAPS  # (IRX check)
    if it['kind'] in ('level', 'boss', 'tee'):
        L = it['level']
        if it['start']:
            it['reach'] = 'card'
            card = card_for(L, entity=BOSS_SPOT.get(it.get('res')))
        else:
            it['reach'] = 'warp'
            card = BASECARD
            env.append('GOW_WARP=' + L)
            caps = IDLE_CAPS + PLAY_CAPS + [112, 118]
            secs, guion = 124, LOAD + ',' + PLAY.replace('78:', '100:').replace('82:', '104:')
        if it['kind'] == 'boss':
            secs, guion, caps = 182, LOAD + ',' + FIGHT, IDLE_CAPS + FIGHT_CAPS
    elif it['kind'] == 'movie':
        card = BASECARD
        env += ['GOW_MOVIE=' + it['movie'], 'GOW_MOVIE_NOW=1', 'GOW_MOVIE_DIAG=1']
        secs, guion, caps = 116, LOAD, MOVIE_CAPS
    if it['kind'] == 'tee':
        tees = {}
        for raw in ('0', '1'):
            r2 = run + '_raw' + raw
            port_run(r2, 108, LOAD + ',' + PLAY, [], env + ['GOW_GPU_MESH_TEE=1', 'GOW_GS_HW_RAWCPU=' + raw,
                                                          'GOW_GPU_MESH_TEE_SHOTS=' + ','.join(str(x) for x in range(3400, 6001, 200))], card)
            d2 = os.path.join(RUNS, r2)
            rc, out = sh('python port/gpu13/teediff.py "%s" "%s" > "%s/teediff.txt" 2>&1; rm -f "%s"/*.ppm' % (
                d2.replace('\\', '/'), os.path.join(SHOTS, 'tee_' + r2).replace('\\', '/'), d2.replace('\\', '/'), d2.replace('\\', '/')))
            tf = os.path.join(d2, 'teediff.txt')
            lines = open(tf, errors='replace').read().splitlines() if os.path.exists(tf) else []
            shots_ = [l for l in lines if 'max' in l]
            nz = [l for l in shots_ if len(l.split()) > 4 and l.split()[4] != '0.0000']
            tees['raw' + raw] = '%d shots, %d differ%s' % (len(shots_), len(nz), (': ' + nz[0][:80]) if nz else '')
            for f in glob.glob(os.path.join(SHOTS, 'tee_' + r2, '*.png')):
                if not any(os.path.basename(f).startswith(l.split()[0] + '_') for l in nz[:3] if l.split()):
                    os.remove(f)
        m = parse_log(os.path.join(RUNS, run + '_raw1'), 108)
        m['secs'] = 108
        m['tee'] = tees
        m['tee_nonzero'] = any(' 0 differ' not in v for v in tees.values())
        m['tee_none'] = all(v.startswith('0 shots') for v in tees.values())
        status, notes = judge(it, m, None, [])
        if status == 'PASS' and m['tee_none']:
            status, notes = 'UNREACHED', ['tee wrote no shots']
        rec.update(status=status, notes=notes, metrics=m, reach=it.get('reach'))
        return rec
    rc, out, d = port_run(run, secs, guion, caps, env, card)
    if rc in (3, 4):
        raise SystemExit('stop: ' + out.strip()[-200:])
    if not os.path.exists(os.path.join(d, 'run.log')):  # the shell / launcher died: no run at all (2026-11-28: 134 bogus HANGs)
        raise SystemExit('stop: port run left no run.log (rc %s): %s' % (rc, out.strip()[-200:]))
    m = parse_log(d, secs)
    m['secs'] = secs
    shots = sorted(glob.glob(os.path.join(d, 'gow_pad_test_*.jpg')), key=lambda s: int(re.findall(r'_(\d+)\.jpg', s)[0]))
    rec['reach'] = it.get('reach')
    cmp_ = None
    if use_p2 and it['kind'] in ('level', 'boss'):
        pcard = card
        if it.get('reach') == 'warp':
            pcard = None
            # [gow2-hero] reads the save's copy of the hero record (0x3357E0), not the live object: it still holds the
            # pre-warp matrix after a warp, so no card can be derived yet (FC_WARPCARD=1 tries anyway)
            if os.environ.get('FC_WARPCARD') and m['hero'] and any('arrived' in w for w in m['warp']):
                pcard = card_for(it['level'], m['hero'])
                # second port run from the derived card, so both sides start the same way
                rc, out, d = port_run(run + '_card', 108, LOAD + ',' + PLAY, IDLE_CAPS + PLAY_CAPS, [], pcard)
                m2 = parse_log(d, 108)
                rec['card_run'] = {'gameplay': m2['gameplay'], 'exit': m2['exit'], 'fps_mean': m2['fps_mean']}
                shots2 = sorted(glob.glob(os.path.join(d, 'gow_pad_test_*.jpg')), key=lambda s: int(re.findall(r'_(\d+)\.jpg', s)[0]))
                if m2['gameplay']:
                    shots_cmp = shots2[:len(IDLE_CAPS)]
                else:
                    pcard = None
        if pcard:
            sc = shots_cmp if it.get('reach') == 'warp' else shots[:len(IDLE_CAPS)]
            for attempt in range(2):  # PCSX2's F8 shots fail now and then (seq.log "shot FAILED"): one retry
                # gow2-fc10: FC_P2REUSE=1 takes the PCSX2 frames already in port/pcsx2cmp/runs/FC_<run> (same card, same
                # steps: PCSX2 does not change between port builds) instead of a new PCSX2 run; none there -> a run
                p2d = os.path.join(P2RUNS, 'FC_' + run)
                if attempt == 0 and os.environ.get('FC_P2REUSE') == '1' and len(glob.glob(os.path.join(p2d, 'g_*.png'))) >= 6:
                    p2out = 'reused'
                    rec['pcsx2_reused'] = True
                else:
                    p2d, p2out = pcsx2_run('FC_' + run, pcard, P2STEPS)
                rec['pcsx2'] = os.path.relpath(p2d, ROOT).replace('\\', '/')
                cmp_ = compare(iid, p2d, sc)
                if cmp_ is not None:
                    break
            if cmp_ is None:
                rec['pcsx2_note'] = 'no PCSX2 frames: ' + p2out.strip()[-160:]
    status, notes = judge(it, m, cmp_, shots, os.path.join(ROOT, rec['pcsx2']) if rec.get('pcsx2') else None)
    rec.update(status=status, notes=notes, metrics=m, cmp=cmp_,
               shots=[os.path.relpath(p, OUT).replace('\\', '/') for p in shots])
    return rec


def baseline_kinds(st):
    b = st.get('level:RHOD10', {}).get('metrics', {}).get('suspect', {})
    return set(b)


def report(st, its):
    order = {i['id']: n for n, i in enumerate(its)}
    base = baseline_kinds(st)
    rows, counts = [], {}
    for iid in sorted(st, key=lambda k: order.get(k, 1e9)):
        r = st[iid]
        counts.setdefault(r['kind'], {}).setdefault(r['status'], 0)
        counts[r['kind']][r['status']] += 1
        m = r.get('metrics', {})
        new = [k for k in m.get('suspect', {}) if k not in base]
        notes = list(r.get('notes', []))
        if r.get('review'):
            notes.append('review: ' + r['review'])
        if new:
            notes.append('new log kinds: ' + ' | '.join(new[:3]).replace('|', '/'))
        c = r.get('cmp') or {}
        rows.append('| %s | %s | %s | %s | %s | %s | %s | %s |' % (
            iid, r['status'], r.get('reach') or '', m.get('fps_mean', ''), m.get('cpu_batches', ''),
            ('%s / %s' % (c['mad'], c.get('blockmax'))) if c else '', ('[m](%s)' % c['montage']) if c.get('montage') else '', '; '.join(notes).replace('|', '/')[:400]))
    inv = inventory.load()
    total = {'level': len(inv['levels']), 'boss': len([i for i in its if i['kind'] == 'boss']), 'movie': len(inv['movies']),
             'tee': len(TEE_LEVELS)}
    out = ['# GoW II full check report', '',
           'Generated by `port/fullcheck/fullcheck.py report` (%s); method in docs/fullcheck.md.' % time.strftime('%Y-%m-%d %H:%M'), '',
           '## Coverage', '', '| kind | items | run | PASS | DIFF | CRASH | HANG | UNREACHED | IRXCODE | VU1DECL |', '|---|---|---|---|---|---|---|---|---|---|']
    for k in ('level', 'boss', 'movie', 'tee'):
        c = counts.get(k, {})
        out.append('| %s | %d | %d | %s |' % (k, total[k], sum(c.values()),
                                              ' | '.join(str(c.get(s, 0)) for s in ('PASS', 'DIFF', 'CRASH', 'HANG', 'UNREACHED', 'IRXCODE', 'VU1DECL'))))
    reached = {st[i]['metrics'].get('level_id', i.split(':')[1]) for i in st if i.startswith('level:') and st[i]['status'] not in ('UNREACHED',)}
    sc = inv['scenes']
    out += ['', 'In-engine scenes: %d cut-scene cameras in %d levels (inventory.json `scenes`); not triggered one by one: '
            '%d of them are in levels the run reached (their level ran, the scene itself only if it plays at the level start).'
            % (len(sc), len({s['level'] for s in sc}), sum(1 for s in sc if s['level'] in reached)), '',
            '## Items', '', '| item | status | reach | fps | cpu batches | mad / worst 64px block | montage | notes |', '|---|---|---|---|---|---|---|---|']
    out += rows
    open(os.path.join(OUT, 'report.md'), 'w', encoding='utf-8').write('\n'.join(out) + '\n')
    html = ['<!doctype html><meta charset="utf-8"><title>GoW II full check</title><style>body{font:13px sans-serif;background:#111;color:#ddd}'
            'img{width:100%;max-width:1540px}.DIFF{color:#fc4}.CRASH,.HANG,.IRXCODE,.VU1DECL{color:#f55}.UNREACHED{color:#999}.PASS{color:#6d6}</style>',
            '<h1>GoW II full check: PCSX2 | port | diff x4</h1>']
    for iid in sorted(st, key=lambda k: order.get(k, 1e9)):
        r = st[iid]
        c = r.get('cmp') or {}
        html.append('<h3 class="%s">%s %s %s</h3><p>%s</p>' % (r['status'], iid, r['status'], ('mad %s' % c['mad']) if c else '',
                                                              '; '.join(r.get('notes', []))))
        if c.get('montage'):
            html.append('<img loading="lazy" src="%s">' % c['montage'])
        elif r.get('shots'):
            html.append(''.join('<img loading="lazy" style="width:24%%" src="%s">' % s for s in r['shots'][-4:]))
    open(os.path.join(OUT, 'index.html'), 'w', encoding='utf-8').write('\n'.join(html))
    print('\n'.join(out[:14]))


def main():
    a = sys.argv[1:]
    cmd = a[0] if a else 'list'
    its = items()
    if '--quick' in a:
        its = [i for i in its if i['id'] in QUICK]
    if '--only' in a:
        rx = re.compile(a[a.index('--only') + 1])
        its = [i for i in its if rx.search(i['id'])]
    if '--kinds' in a:
        ks = a[a.index('--kinds') + 1].split(',')
        its = [i for i in its if i['kind'] in ks]
    st = load_state()
    if cmd == 'list':
        for i in its:
            print(i['id'], st.get(i['id'], {}).get('status', '-'))
        return
    if cmd == 'report':
        report(st, items())
        return
    if cmd == 'rejudge':  # compare + judge again from the kept shots (no game runs)
        byid = {i['id']: i for i in items()}
        for iid, r in st.items():
            it = byid.get(iid)
            if not it or 'metrics' not in r or it['kind'] == 'tee':
                continue
            it['reach'] = r.get('reach')
            shots = [os.path.join(OUT, x) for x in r.get('shots', [])]
            cmp_ = None
            if r.get('pcsx2') and it.get('reach') != 'warp':
                cmp_ = compare(iid, os.path.join(ROOT, r['pcsx2']), shots[:len(IDLE_CAPS)])
            r['status'], r['notes'] = judge(it, r['metrics'], cmp_, shots, os.path.join(ROOT, r['pcsx2']) if r.get('pcsx2') else None)
            r['cmp'] = cmp_
        save_state(st)
        report(st, items())
        return
    mx = int(a[a.index('--max') + 1]) if '--max' in a else 1 << 30
    n = 0
    for it in its:
        if it['id'] in st and '--redo' not in a:
            continue
        if n >= mx:
            break
        free = shutil.disk_usage('C:\\').free / 2 ** 30
        if free < 10:
            print('C: free %.1f GB < 10, stop' % free)
            break
        t0 = time.time()
        try:
            rec = run_item(it, st, '--no-pcsx2' not in a)
        except (RuntimeError, OSError, ValueError, KeyError, IndexError) as e:
            if not str(e).split(':')[-1].strip():  # empty tool output: the shell died (launcher crash), not a result
                print('[fullcheck] %s: harness %s without output, not recorded' % (it['id'], type(e).__name__), flush=True)
                continue
            rec = {'id': it['id'], 'kind': it['kind'], 'status': 'UNREACHED', 'notes': ['harness: %s: %s' % (type(e).__name__, str(e)[:200])]}
        rec['secs'] = round(time.time() - t0)
        st = load_state()
        st[it['id']] = rec
        save_state(st)
        n += 1
        print('[fullcheck] %s %s %s' % (it['id'], rec['status'], '; '.join(rec.get('notes', []))[:200]), flush=True)
    report(load_state(), items())


if __name__ == '__main__':
    main()
