#!/usr/bin/env python3
"""gow2-wprof: per-function profile of one sampled thread (GOW_PC_SAMPLE pcs_<thread>.txt.gz) with the inlined call
chains of every sampled PC (addr2line -i on the build's ELF in WSL, cached next to the pcs file as <pcs>.a2l.gz).
usage: wprof.py <pcs.gz ...> --syms <syms.gz> --elf <wsl elf> --lo <ms> --hi <ms> --frames <n[,n...]> [--top N]
Several pcs files (runs of the same build) are summed; frames = frames in each run's window (fps * s), comma list.
Prints: (1) top N symbols (as port/opt/stages2.py: the function the PC is in), (2) top N "inline-aware" functions:
the innermost frame that is not a compiler intrinsic wrapper (arm_neon.h, sse2neon, std::), i.e. where inlined
helpers (unpack loops, AES key rounds, quadHit, ...) really spend, (3) the stage table (STAGES below: the first rule, in
priority order, that matches any frame of the PC's inline chain; KEYLINES: the mesh key loops by source line)."""
import sys, gzip, bisect, collections, re, subprocess, os

INTRIN = re.compile(r'arm_neon\.h|sse2neon|xmmintrin|emmintrin|smmintrin|bits/|/c\+\+/|stl_|^\?')
# stage rules in priority order: the first rule matching any frame of the chain (or the symbol) wins
STAGES = [
    ('wait (condvar / mutex / svc)', r'svcWait|svcArbitrate|svcSignal|condvar|condition_variable|mutexLock|mutexUnlock|pthread_cond|__gthread|cnd_wait|waitConsumed|vu1AsyncWait|svcSleep'),
    ('particles (tpart)', r'tpart::'),
    ('clip (cull, classify, strip clip, polyClip)', r'cull::|cullc::|tclip::|clipTagsT|polyClip|sClassify|stripSkip'),
    ('mesh key: compact + hash (key rounds, packV / packAll, KeyTab)', r'meshu::quadHit|meshu::packV|packAll|PackSse|KeyTab|mesh::aabs|mesh::H4|hashVtx|mesh::fits'),
    ('UNPACK expansion', r'unpackFast|unpackInto|pktVec|unpackLinear|unpackSlow|vu1pktGameUnpack|pktPrefetch'),
    ('mesh tag rest (constants, rows, checks, finish, lookups)', r'meshu::|tv::mesh::|meshg::|meshw::|meshp::|meshs::|meshsa::|meshx|tagDefer|lazyTag|gsmesh::|meshLx|meshTex|meshStrip|meshPart|meshGen|meshWind'),
    ('VIF walk / parse', r'vu1pktGameWalk|processVIF1Data|vif1RecFlush|vu1pkt::walk|VIF1Interpreter|vif1Chain|chainSeg|processVIF1|Vif1|runVif1Seg|GsChainStream|^walk<'),
    ('GIF emit / output copies', r'^(memmove|memcpy|memset)$|kickHeader|ps2_gs_stage::|nrun::kick|gifDirect|submitGifPacket|_M_range_insert|_M_default_append|PS2Memory::gif|prepareAppend|ps2_zva|commitDirect'),
    ('packet decode / set-up per run & tag (tset, pathA, pro, OnA::setup)', r'tset::|proChecked|p1120CheckedA|OnA<|tagCheckedA|pathAChecked|namedCheckedA|::setup$|setupRows|vu1hle::bl'),
    ('CPU vertex kernels (tagT<>, d3::, nlit, vu1n, Skin28)', r'tv::tagT<|d3::|windTag|unlit11Tag|outTag|tagX<|maddExact|divv|nlit::|Skin28::|loopA<|rcpv|vu1n::'),
    ('runUnlit<K> bodies (own code)', r'runUnlit<'),
    ('classify / per-run glue', r'vu1pktGameRun|runKind|canonicalGen|codeInfoFor|isProgram|loopKind|classify|kindOf|carryBeginRun|carryEndRun|VtxView::bind|callbackLoop|runFamily|runPartTyped|nrun::|trackGen|RangeMemo|KindMemo|n30Switches|hdrIndex|gsWorkerLoop|vu1pkt|vu1nat'),
]
# key-loop lines of the mesh tag functions (the raw-input key: loads, masks, AES rounds, fit test, quad test, their
# packV), by file: (first, last) line of the comb9 sources; a sample whose outermost frame is on such a line counts as
# "mesh key" even when the chain's inner frame is only an intrinsic
KEYLINES = {'ps2_vu1_pkt_mesh_unlit.inl': [(430, 482)], 'ps2_vu1_pkt_mesh.inl': [(601, 632)]}


def load_syms(sp):
    s = []
    for l in gzip.open(sp, 'rt', errors='replace'):
        q = l.rstrip('\n').split(' ', 2)
        if len(q) == 3 and q[1] in 'tTwW':
            s.append((int(q[0], 16), q[2]))
    s.sort()
    return s


def short(n):
    head = n.split('(', 1)[0] if not n.startswith('(') else n
    while True:
        h2 = re.sub(r'<[^<>]*>', '#', head)
        if h2 == head:
            break
        head = h2
    return head.replace('#', '<>')


def a2l(pcs_path, pcl, elf):
    cache = pcs_path + '.a2l.gz'
    got = {}
    if os.path.exists(cache):
        for l in gzip.open(cache, 'rt'):
            p = l.rstrip('\n').split('\t')
            got[int(p[0], 16)] = [tuple(x.split('|', 1)) for x in p[1:]]
    need = [x for x in pcl if x not in got]
    if need:
        tmp = os.path.join(os.path.dirname(os.path.abspath(pcs_path)), '_addrs.txt')
        with open(tmp, 'w', newline='\n') as f:
            f.write(''.join('%x\n' % x for x in need))
        wtmp = subprocess.run(['wsl', '-u', 'root', '-e', 'wslpath', '-a', tmp.replace('\\', '/')],
                              capture_output=True, text=True).stdout.strip()
        out = subprocess.run(['wsl', '-u', 'root', '-e', 'sh', '-c', '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-addr2line '
                              '-a -i -f -C -e %s < "%s"' % (elf, wtmp)], capture_output=True, text=True).stdout.splitlines()
        os.remove(tmp)
        cur = None; fn = None
        for l in out:
            if l.startswith('0x') and fn is None:
                cur = int(l, 16); got[cur] = []
            elif fn is None:
                fn = l
            else:
                loc = re.sub(r' \(discriminator \d+\)', '', l).split('/')[-1]
                got[cur].append((short(fn), loc)); fn = None
        with gzip.open(cache, 'wt') as f:
            for k in sorted(got):
                f.write('%x\t%s\n' % (k, '\t'.join('%s|%s' % c for c in got[k])))
    return got


def main(a):
    files = [x for x in a[1:] if x.endswith('.gz') and not a[a.index(x) - 1].startswith('--')]
    opt = lambda k, d=None: a[a.index(k) + 1] if k in a else d
    syms = load_syms(opt('--syms')); elf = opt('--elf'); lo = int(opt('--lo')); hi = int(opt('--hi'))
    frames = [float(x) for x in opt('--frames').split(',')]; top = int(opt('--top', '30'))
    ad = [x[0] for x in syms]

    def sym(addr):
        i = bisect.bisect_right(ad, addr) - 1
        return syms[i][1] if i >= 0 else '?'
    rx = [(n, re.compile(r)) for n, r in STAGES]
    bysym = collections.Counter(); byfull = collections.Counter(); byin = collections.Counter(); bystage = collections.Counter()
    stagesym = collections.defaultdict(collections.Counter)
    msTot = 0.0; totAll = 0
    for fi, pf in enumerate(files):
        h = collections.Counter(); use = False; win = 0; tot = 0
        for l in gzip.open(pf, 'rt'):
            p = l.split()
            if not p:
                continue
            if p[0] == 'w':
                use = lo <= int(p[1]) <= hi; win += use; continue
            if not use or p[0] == 'c':
                continue
            n = int(p[1]); h[int(p[0], 16)] += n; tot += n
        ms = win * 5000.0 / tot / frames[fi]  # ms/f per sample (this run)
        w = ms / len(files)                   # averaged over the runs
        msTot += tot * ms / len(files); totAll += tot
        ch = a2l(pf, sorted(h), elf)
        print('# %s: %d samples, %d windows, %.0f frames, %.2f ms/f sampled' % (pf, tot, win, frames[fi], tot * ms))
        for pc, n in h.items():
            s = short(sym(pc)); c = ch.get(pc) or []
            bysym[s] += n * w
            full = sym(pc); byfull[re.sub(r'\)( const)?( \[clone [^]]*\])*$', ')', full).split('(')[0] if '(' in full else full] += n * w
            inn = next((f for f, loc in c if not INTRIN.search(loc) and not INTRIN.search(f)), s)
            byin[inn] += n * w
            fr_ = [f for f, _ in c] + [s]
            g = next((nm for nm, r in rx if any(r.search(f) for f in fr_)), 'other')
            if c and not g.startswith(('wait', 'particles', 'clip')):
                fl = c[-1][1].rsplit(':', 1)
                if len(fl) == 2 and fl[1].isdigit() and any(x <= int(fl[1]) <= y for x, y in KEYLINES.get(fl[0], [])):
                    g = rx[3][0]
            bystage[g] += n * w; stagesym[g][inn] += n * w
    wait = bystage['wait (condvar / mutex / svc)']
    print('\nsampled %.2f ms/f, busy %.2f ms/f (runs averaged: %d)' % (msTot, msTot - wait, len(files)))
    print('\n## stages (first rule in priority order matching any frame of the inline chain)')
    print('| stage | ms/f | % busy | top functions (ms/f) |\n|---|---|---|---|')
    for g, v in bystage.most_common():
        tops = ', '.join('%s %.2f' % (k[:48], x) for k, x in stagesym[g].most_common(5))
        print('| %s | %.2f | %s | %s |' % (g, v, '-' if g.startswith('wait') else '%.1f' % (100 * v / (msTot - wait)), tops))
    print('\n## top %d symbols (function containing the PC)' % top)
    for k, v in bysym.most_common(top):
        print('  %6.3f ms/f %5.1f%%  %s' % (v, 100 * v / msTot, k[:130]))
    print('\n## top %d symbols with template arguments' % top)
    for k, v in byfull.most_common(top):
        print('  %6.3f ms/f %5.1f%%  %s' % (v, 100 * v / msTot, k[:130]))
    print('\n## top %d inline-aware functions (innermost non-intrinsic frame)' % top)
    for k, v in byin.most_common(top):
        print('  %6.3f ms/f %5.1f%%  %s' % (v, 100 * v / msTot, k[:130]))


if __name__ == '__main__':
    main(sys.argv)
