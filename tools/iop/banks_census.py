#!/usr/bin/env python3
"""Static census of every 989snd sound bank on the disc (docs/native-inventory.md #1, docs/iop-native.md
"Bank census").

Finds every 'SBlk' / 'SBv2' bank in the given files (the PAKs hold the level / sound WADs uncompressed; a bank is
recognised by 989snd's file header in front of it: {version 1 / 3, +4 < 3, +8 = 0x18 header offset, +0xc header size,
+0x10 data offset, +0x14 data size}), dedups them by their header bytes and lists:
  - every grain type used (all grains of every sound, i.e. what 0x6378's jump table 0x1e49c can reach);
  - for grain 7 (plugin message, 0x5b50) every (plugin id, function index) and the SMPD function offset it calls
    through SMPD's descriptor (SMPD.IRX .data 0x8bcc: 'SMPD', count, +0x10 the table);
  - for grains 5 / 6 / 8 (child sound start / stop, branch) the named targets;
  - the record shapes of grains 10 / 11.
Then crosses the grain types / SMPD offsets with what the native 989snd Engine serves (the switch in
`Engine::grain`, `Engine::grainPlugin` / `smpdFn` of ps2xIOP/src/native/iop_native_snd989_set.cpp, read from the
source) and prints every reachable path that is not native.

SBlk layout (989snd, as 0x9e28 relocates it): +0x16 s16 sound count, +0x18 s16 grain count, +0x1c sounds (12 bytes:
+4 s8 grain count, +8 first grain = byte offset into the grain table), +0x20 grains (8 bytes: byte 3 type, the low
24 bits the offset of the grain's record in the grain data +0x34, word 1 the delay).
SBv2 (MIDI) banks have no grains; they are counted only.

EE side (--ee port/output): every SMPD plugin call the recompiled EE code makes (lui 0x534D / ori 0x5044 = 'SMPD',
$a1 = the function index, the wrapper it calls: 0x2a8a00 / 0x2a8a40 / 0x2a8a88 = 989snd cmd 0x4c (words), 0x2a8ad8 /
0x2a8b10 / 0x2a8b50 = cmd 0x68 (an argument block)), crossed with the SMPD offsets the native 0x4c / 0x68 paths serve.

usage: banks_census.py [--src DIR] [--ee DIR] [--json OUT] FILE... (e.g. disc/PART1.PAK disc/PART2.PAK disc_eu/PART*.PAK)
"""
import argparse
import hashlib
import json
import mmap
import os
import re
import struct
import sys
from collections import Counter, defaultdict

GRAIN_NAMES = {
    0: 'null', 1: 'tone', 2: 'xref id', 3: 'xref num', 4: 'lfo', 5: 'start child', 6: 'stop child', 7: 'plugin',
    8: 'branch', 9: 'tone2', 10: '0x61d0 (#? 0x1cbac)', 11: '0x6250 (0xdd5c)', 20: 'control null', 21: 'loop start',
    22: 'loop end', 23: 'loop continue', 24: 'stop', 25: 'rand play', 26: 'rand delay', 27: 'rand pb', 28: 'pb',
    29: 'add pb', 30: 'set reg', 31: 'set reg rand', 32: 'inc reg', 33: 'dec reg', 34: 'test reg', 35: 'marker',
    36: 'goto marker', 37: 'goto rand marker', 38: 'wait voices', 39: 'play cycle', 40: 'add reg', 41: 'key off',
    42: 'kill voices', 43: 'on stop marker', 44: 'copy reg'}
for t in range(12, 20):
    GRAIN_NAMES[t] = 'error 0x5f (0x6348)'


def irx_image(path):
    m = open(path, 'rb').read()
    shoff = struct.unpack_from('<I', m, 32)[0]
    shnum = struct.unpack_from('<H', m, 48)[0]
    img = bytearray(0x40000)
    for i in range(shnum):
        n, t, f, a, o, s = struct.unpack_from('<6I', m, shoff + i * 40)
        if t == 1 and s:
            img[a:a + s] = m[o:o + s]
    return img


def smpd_table(path):
    img = irx_image(path)
    for p in range(0, len(img) - 16, 4):
        if struct.unpack_from('<I', img, p)[0] == 0x534d5044:  # 'SMPD' as the plugin id word
            n = struct.unpack_from('<I', img, p + 4)[0]
            if 0 < n < 0x40:
                return [struct.unpack_from('<I', img, p + 0x10 + 4 * i)[0] for i in range(n)]
    return []


def grain_table(path):
    img = irx_image(path)
    return [struct.unpack_from('<I', img, 0x1e49c + 4 * i)[0] for i in range(0x2d)]


def native_served(src):
    """Grain types with a case in Engine::grain, and SMPD offsets Engine::smpdFn / grainPlugin serve."""
    text = open(os.path.join(src, 'iop_native_snd989_set.cpp'), encoding='utf-8', errors='replace').read()
    gs = text.index('int32_t grain(uint32_t snd)')
    ge = text.index('failAt(100000u + type)', gs)
    types = set()
    for m in re.finditer(r'case (\d+)u:', text[gs:ge]):
        types.add(int(m.group(1)))
    fs = text.index('bool smpdFn(uint32_t smpd, uint32_t off')
    fe = text.index('\n            }\n', text.index('default:\n                    return false;', fs))
    offs = set(int(m.group(1), 16) for m in re.finditer(r'\n                case 0x([0-9a-f]+)u:', text[fs:fe]))
    offs |= {0x2b58, 0x2d6c}  # grainPlugin: fn 00 / fn 20 (in the tick)
    return types, offs


WRAPPERS = {'func_2A8A00': 0x4c, 'func_2A8A40': 0x4c, 'func_2A8A88': 0x4c,
            'func_2A8AD8': 0x68, 'func_2A8B10': 0x68, 'func_2A8B50': 0x68}
# served besides Engine::smpdFn's cases: cmd 0x4c iopNativeSmpdResult (fn 13 / 02 / 1a); cmd 0x68 iopNativeSmpdArgsResult
# (fn 0a / 0f / 0d / 0b); fn 01 (0x3050, SMPD's boot) by its override
EXTRA = {0x4c: {0x27fc, 0x3534, 0x3518, 0x3050}, 0x68: {0x2ea0, 0x70d8, 0x48e4, 0x33ec, 0x3050}}


def ee_census(out_dir, stab, served_offs):
    import glob
    rx = re.compile(r'// 0x([0-9a-f]+): 0x[0-9a-f]+\s+(\S+)\s*([^\n(]*)')
    calls = defaultdict(list)
    for f in glob.glob(os.path.join(out_dir, 'sub_*.cpp')):
        t = open(f, errors='replace').read()
        if '0x534D' not in t:
            continue
        ins = sorted(set((int(m.group(1), 16), m.group(2), m.group(3).strip()) for m in rx.finditer(t)))
        for k, (a, mn, op) in enumerate(ins):
            if not (mn == 'lui' and op.startswith('$a0') and op.endswith('0x534D')):
                continue
            fn = None
            call = None
            for a2, mn2, op2 in ins[k + 1:k + 24]:  # up to the first jal (+ its delay slot)
                if op2.startswith('$a1,') and mn2 in ('addiu', 'ori') and '$zero' in op2:
                    fn = int(op2.split(',')[-1].strip(), 16)
                elif op2.startswith('$a1,') and op2.count('$zero') == 2:
                    fn = 0
                if call is not None:
                    break
                if mn2 == 'jal':
                    call = op2
            if call in WRAPPERS and fn is not None:
                calls[(WRAPPERS[call], fn)].append(a)
    print('\nEE SMPD plugin calls (cmd, fn) -> SMPD offset')
    miss = []
    for (cmd, fn), sites in sorted(calls.items()):
        off = stab[fn] if fn < len(stab) else None
        nat = off is not None and (off in EXTRA[cmd] or (cmd == 0x4c and off in served_offs))
        print('  cmd %02x fn %02x -> %s  sites %d (%s)  %s' % (cmd, fn, ('0x%04x' % off) if off is not None else '?',
              len(sites), ' '.join('%x' % x for x in sites[:4]), 'native' if nat else 'NOT NATIVE'))
        if not nat:
            miss.append('EE cmd %02x SMPD fn %02x (%s) at %s' % (cmd, fn, ('0x%04x' % off) if off is not None else '?',
                        ' '.join('%x' % x for x in sites)))
    return miss


def banks_in(path):
    with open(path, 'rb') as f:
        m = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
        for magic in (b'SBlk', b'SBv2'):
            p = m.find(magic, 0x18)
            while p >= 0:
                if p >= 0x18:
                    ver, x, ho, hs, do, ds = struct.unpack_from('<6I', m, p - 0x18)
                    if ver in (1, 3) and x < 3 and ho == 0x18 and 0x40 <= hs < 0x400000 and ds < 0x4000000:
                        yield p, magic.decode(), bytes(m[p:p + hs])
                p = m.find(magic, p + 4)
        m.close()


def parse_sblk(h):
    u16 = lambda o: struct.unpack_from('<h', h, o)[0]
    u32 = lambda o: struct.unpack_from('<I', h, o)[0]
    nsnd, ngr = u16(0x16), u16(0x18)
    snd_at, gr_at, gdata = u32(0x1c), u32(0x20), u32(0x34)
    grains = []
    for i in range(max(ngr, 0)):
        o = gr_at + 8 * i
        if o + 8 > len(h):
            break
        w0, w1 = struct.unpack_from('<II', h, o)
        grains.append((w0 >> 24, w0 & 0xffffff, w1))
    reach = set()
    ctx = {}  # grain index -> 'start' (runs inside the start, 0x3f94), 'release' (inside a stop, 0x4804)
    for s in range(max(nsnd, 0)):
        o = snd_at + 12 * s
        if o + 12 > len(h):
            break
        cnt = struct.unpack_from('<b', h, o + 4)[0]
        first = u32(o + 8) // 8
        idx = list(range(first, first + max(cnt, 0)))
        reach.update(idx)
        # the grains the start runs at once: from grain 0 while each one's delay is 0 (approximation: a grain's own
        # result is taken as 0); the release: the grains after the last-but-one type-43 grain, the same way
        for k in idx:
            if k < len(grains):
                ctx.setdefault(k, 'start')
                if grains[k][2] != 0:
                    break
        rel = [k for k in idx[:-1] if k < len(grains) and grains[k][0] == 43]
        if rel:
            for k in idx[idx.index(rel[0]) + 1:]:
                if k < len(grains):
                    ctx[k] = 'release'
                    if grains[k][2] != 0:
                        break
    return grains, reach, gdata, ctx


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('files', nargs='+')
    here = os.path.dirname(os.path.abspath(__file__))
    ap.add_argument('--src', default=os.path.join(here, '..', '..', 'ext', 'PS2Recomp-switch', 'ps2xIOP', 'src', 'native'))
    ap.add_argument('--disc', default=None, help='disc dir with 989NOMID.IRX / SMPD.IRX (default: dir of the first file)')
    ap.add_argument('--json')
    ap.add_argument('--ee', help='port/output: also list the EE-side SMPD plugin calls')
    a = ap.parse_args()
    disc = a.disc or os.path.dirname(os.path.abspath(a.files[0]))
    gtab = grain_table(os.path.join(disc, '989NOMID.IRX'))
    stab = smpd_table(os.path.join(disc, 'SMPD.IRX'))
    served_types, served_offs = native_served(a.src)

    seen = {}
    kinds = Counter()
    gtype = Counter()            # grain type -> grains reachable from a sound (deduped banks)
    gtype_banks = defaultdict(set)
    gtype_ctx = defaultdict(Counter)
    gtype_all = Counter()        # incl. grains no sound reaches
    plugin = Counter()           # (id, fn) -> count
    plugin_banks = defaultdict(set)
    plugin_ctx = defaultdict(Counter)  # (id, fn) -> where the grain runs: start / release / tick
    named = defaultdict(Counter)  # grain 5/6/8 -> name
    rec10 = Counter()
    rec11 = Counter()
    for path in a.files:
        n = 0
        for pos, magic, h in banks_in(path):
            key = hashlib.sha1(h).hexdigest()
            if key in seen:
                continue
            bid = h[0xc:0x10].decode('latin1')
            seen[key] = '%s@%s+%x' % (bid, os.path.basename(path), pos)
            kinds[magic] += 1
            n += 1
            if magic != 'SBlk':
                continue
            grains, reach, gdata, ctx = parse_sblk(h)
            for i, (t, off, dly) in enumerate(grains):
                gtype_all[t] += 1
                if i not in reach:
                    continue
                gtype[t] += 1
                gtype_banks[t].add(bid)
                gtype_ctx[t][ctx.get(i, 'tick')] += 1
                r = gdata + off
                if t == 7 and r + 8 <= len(h):
                    pid, fn = struct.unpack_from('<II', h, r)
                    plugin[(pid, fn)] += 1
                    plugin_banks[(pid, fn)].add(bid)
                    plugin_ctx[(pid, fn)][ctx.get(i, 'tick')] += 1
                elif t in (5, 6, 8) and r + 0x20 <= len(h):
                    name = h[r + 0x10:r + 0x20].split(b'\0')[0].decode('latin1')
                    idx = struct.unpack_from('<i', h, r + 0xc)[0]
                    named[t]['%s[%d]' % (name, idx)] += 1
                elif t == 10 and r + 0x14 <= len(h):
                    rec10[h[r:r + 0x14].hex()] += 1
                elif t == 11 and r + 0x14 <= len(h):
                    rec11[h[r:r + 0x14].hex()] += 1
        print('%s: %d new banks' % (path, n), file=sys.stderr)

    print('banks (deduped): %s' % dict(kinds))
    print('\ngrain types reachable from a sound (count, banks), served natively?')
    missing = []
    for t in sorted(set(gtype) | set(gtype_all)):
        nat = t in served_types or (t in (1, 9) and 1 in served_types)
        print('  %2d %-22s handler 0x%04x  reachable %6d  (all %6d)  banks %3d  %-10s %s' % (
            t, GRAIN_NAMES.get(t, '?'), gtab[t] if t < len(gtab) else 0, gtype[t], gtype_all[t],
            len(gtype_banks[t]), 'native' if nat else 'NOT NATIVE', dict(gtype_ctx[t])))
        if not nat and gtype[t]:
            missing.append('grain %d (%s, 0x%04x) in %d grains of %d banks' % (
                t, GRAIN_NAMES.get(t, '?'), gtab[t], gtype[t], len(gtype_banks[t])))
    print('\ngrain 7 plugin calls (plugin id, fn) -> SMPD offset')
    for (pid, fn), cnt in sorted(plugin.items()):
        tag = struct.pack('<I', pid).decode('latin1')
        disp = tag[::-1]
        off = stab[fn] if tag == 'DPMS' and fn < len(stab) else None
        nat = off in served_offs if off is not None else False
        print('  %s fn %02x -> %s  x%d  banks %d  %s  runs at: %s' % (
            disp, fn, ('0x%04x' % off) if off is not None else '?', cnt, len(plugin_banks[(pid, fn)]),
            'native' if nat else 'NOT NATIVE', dict(plugin_ctx[(pid, fn)])))
        if not nat:
            missing.append('grain 7 %s fn %02x (%s) in %d grains of %d banks' % (
                disp, fn, ('0x%04x' % off) if off is not None else '?', cnt, len(plugin_banks[(pid, fn)])))
    for t in (5, 6, 8):
        if named[t]:
            print('\ngrain %d targets: %d distinct, e.g. %s' % (t, len(named[t]), ', '.join(list(named[t])[:8])))
    for t, rc in ((10, rec10), (11, rec11)):
        if rc:
            print('\ngrain %d records: %s' % (t, dict(rc.most_common(12))))
    print('\nSMPD plugin table: %s' % ' '.join('%02x:%04x' % (i, o) for i, o in enumerate(stab)))
    print('SMPD offsets served natively for grain 7: %s' % ' '.join('%04x' % o for o in sorted(served_offs)))
    print('\nREACHABLE NOT NATIVE: %d' % len(missing))
    for x in missing:
        print('  ' + x)
    if a.ee:
        missing += ee_census(a.ee, stab, served_offs)
        print('\nREACHABLE NOT NATIVE (banks + EE): %d' % len(missing))
        for x in missing:
            print('  ' + x)
    if a.json:
        json.dump({'banks': dict(kinds), 'grain_types': {str(t): gtype[t] for t in gtype},
                   'plugin': {'%08x:%x' % k: v for k, v in plugin.items()}, 'missing': missing,
                   'bank_list': sorted(seen.values())}, open(a.json, 'w'), indent=1)


if __name__ == '__main__':
    main()
