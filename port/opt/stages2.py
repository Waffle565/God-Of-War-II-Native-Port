#!/usr/bin/env python3
"""gow2-opt: console sampler samples (GOW_PC_SAMPLE) of one thread grouped by kind of work (port/gpu12/stages.py
extended with the GPU-mesh worker side and the GS thread's groups).
usage: stages2.py <worker|gsthread|stage|ee> <pcs.gz> <syms.gz (nm -C --defined-only -n)> <lo_ms> <hi_ms> <frames>
       [--sym N]
frames: frames in the window (fps * seconds); prints ms/f and % per group, then the top symbols of each group."""
import sys, gzip, bisect, collections, re

WAIT = ('wait', r'^(svcWaitProcessWideKeyAtomic|svcArbitrateLock|svcArbitrateUnlock|svcSignalProcessWideKey|'
        r'svcWaitSynchronization|svcSleepThread)|vu1AsyncWait|condition_variable|^__gthread|pthread_cond|cnd_wait|'
        r'condvarWait|mutexLock|mutexUnlock|rmutex|waitConsumed')
GROUPS = {
    'worker': [
        WAIT,
        ('vif walk / parse', r'vu1pktGameWalk|processVIF1Data|vif1RecFlush|vu1pkt::walk|VIF1Interpreter|vif1Chain|'
                             r'chainSeg|processVIF1|Vif1|runVif1Seg|GsChainStream'),
        ('unpack', r'unpackFastT|unpackInto|pktVec|unpackLinear|unpackSlow'),
        ('gpu-mesh worker side (keys, lookups, constants, packing)',
         r'meshu::|vu1pkt::tv::mesh::|meshg::|meshw::|meshp::|meshs::|meshsa::|meshx|KeyTab|PackSse|packAll|stripPos|tagDefer|'
         r'lazyTag|gsmesh::|meshLx|meshTex|meshStrip|meshPart|meshGen|meshWind|aesKey|keyOf|rawKey'),
        ('CPU kernels (clip path, particles, strip clip, rest)',
         r'tv::tagT<|clipTagsT|tpart::|d3::vertices|tclip::|windTag|unlit11Tag|outTag|tagX<|maddExact|divv|nlit::|'
         r'Skin28::|loopA<|rcpv|vu1n::|polyClip|cull::'),
        ('output (kick copy, GIF / GS stage push)', r'^(memmove|memcpy)$|kickHeader|ps2_gs_stage::|nrun::kick|gifDirect|'
                                                   r'submitGifPacket|_M_range_insert|_M_default_append|^memset$|'
                                                   r'PS2Memory::gif|prepareAppend|ps2_zva'),
        ('classify / per-run glue', r'vu1pktGameRun|runKind|canonicalGen|codeInfoFor|isProgram|loopKind|classify|'
                                    r'kindOf|carryBeginRun|carryEndRun|VtxView::bind|callbackLoop|runFamily|'
                                    r'runPartTyped|nrun::Undo|trackGen|RangeMemo|KindMemo|nrun::tls|n30Switches|hdrIndex'),
        ('set-up (per run / per tag)', r'tset::tagT$|tset::pathA|tset::pro|proChecked|p1120CheckedA|OnA<.*>::setup|'
                                       r'tagCheckedA|pathAChecked|namedCheckedA|::setup$|proA|tset::|setupRows'),
        ('runUnlit<K> bodies (inlined set-up / loops / kick)', r'runUnlit<'),
    ],
    'gsthread': [
        WAIT,
        ('memcpy / memmove / memset', r'^(memmove|memcpy|memset)$'),
        ('CPU vertex conversion (kicks / runs / sprites)',
         r'submitKicks|submitRun|submitPlain|addVertex|addSprite|spriteVerts|lineVerts|convertVertex|pushVerts|'
         r'submitDepthWrite|::submit$|centreToHost|coverNative'),
        ('GPU-mesh commands (submit, CPU mesh model)', r'submitMesh|SubmitMesh|cpuMesh|ExpandMesh|MeshPrims|gsmesh::|'
                                                       r'expandMeshRz'),
        ('draw (state, variants, batch flush)', r'Impl::draw|drawVariant|drawStencil|flushBatch|bindTexture|'
                                                r'setState|ensureTarget|Impl::flush'),
        ('textures / CLUT', r'GSTextureStore|BeginTransfer|UploadAligned|Clut|CLUT|texRecord|Impl::Load|readRect|'
                            r'ReadRect|decodeTex|swizzle'),
        ('deko3d / driver', r'^dk|Dk|nvMap|nvGpu|nvioctl|^nv|cmdBuf|CmdBuf|barrier'),
        ('present / frame', r'Present|present|swap|VSync|vsync|Flip'),
        ('GS stream / queue (threaded backend)', r'GSThreadedBackend|Enqueue|ringIdle|streamWait|Queue'),
    ],
    'stage': [
        WAIT,
        ('GIF packets / registers', r'processGIFPacket|writeRegister|drawState|vertexKick|GifArbiter|gifTag'),
        ('mesh submit', r'SubmitMesh|gsmesh'),
        ('copies', r'^(memmove|memcpy|memset)$'),
        ('stage loop', r'ps2_gs_stage|stageLoop|steady_clock'),
    ],
    'ee': [
        WAIT,
        ('recompiled EE code', r'^sub_|^ps2_ee_native|gow2_ee_native|^ee2plain|^ee1::native|gow2Spr|gow2[A-Z]'),
        ('copies', r'^(memmove|memcpy|memset)$'),
        ('dispatch / scheduler', r'dispatchGuestBranch|dispatchResolvedCall|dispatchDirectCall|EeScheduler|cachedFunctionForCall|eeCheckpoint|advanceQuiet'),
        ('VIF / DMA chain', r'sendDmaChain|appendGuestBytes|GsChainStream|chain'),
        ('IOP', r'Iop|iop|SoundEngine|Engine::|Smpd|989|Spu|audio'),
        ('allocator', r'malloc|free|_memalign_r|operator new|operator delete'),
    ],
}


def main(a):
    kind, pcs, sp, lo, hi, fr = a[1], a[2], a[3], int(a[4]), int(a[5]), float(a[6])
    nsym = int(a[a.index('--sym') + 1]) if '--sym' in a else 8
    rx = [(n, re.compile(r)) for n, r in GROUPS[kind]]

    def group(name):
        head = name.split('(', 1)[0]
        while True:  # template arguments out (tset::SetA in every kernel's arguments), '<>' kept as a marker
            h2 = re.sub(r'<[^<>]*>', '#', head)
            if h2 == head:
                break
            head = h2
        head = head.replace('#', '<>')
        for n, r in rx:
            if r.search(head):
                return n
        return 'other'
    s = []
    for l in gzip.open(sp, 'rt', errors='replace'):
        q = l.rstrip('\n').split(' ', 2)
        if len(q) == 3 and q[1] in 'tTwW':
            s.append((int(q[0], 16), q[2]))
    s.sort()
    ad = [x[0] for x in s]

    def sym(addr):
        i = bisect.bisect_right(ad, addr) - 1
        return s[i][1] if i >= 0 else '?'
    h = collections.Counter(); svc = collections.Counter()
    use = False; win = 0; tot = 0
    for l in gzip.open(pcs, 'rt'):
        p = l.split()
        if not p:
            continue
        if p[0] == 'w':
            use = lo <= int(p[1]) <= hi; win += use; continue
        if not use:
            continue
        if p[0] == 'c':
            n = int(p[4]) if len(p) > 4 else 1
            if p[1] != '7f':
                svc[(p[1], sym(int(p[2], 16)), sym(int(p[3], 16)))] += n
            continue
        n = int(p[1]); h[sym(int(p[0], 16))] += n; tot += n
    ms = win * 5000.0 / tot / fr
    st = collections.Counter(); per = collections.defaultdict(collections.Counter)
    for k, v in h.items():
        g = group(k); st[g] += v; per[g][k] += v
    busy = tot - st['wait']
    print('samples %d windows %d (%.0f s) frames %.0f: %.2f ms/f sampled, busy %.2f ms/f' % (
        tot, win, win * 5, fr, tot * ms, busy * ms))
    print('| group | ms/f | % of thread | % of busy |')
    print('|---|---|---|---|')
    for g, v in st.most_common():
        print('| %s | %.2f | %.1f | %s |' % (g, v * ms, 100.0 * v / tot, '-' if g == 'wait' else '%.1f' % (100.0 * v / busy)))
    for g, _ in st.most_common():
        print('\n## %s' % g)
        for k, v in per[g].most_common(nsym):
            print('  %6.3f ms/f %5.2f%% %s' % (v * ms, 100.0 * v / tot, k[:120]))
    if svc:
        t = sum(svc.values())
        print('\n## system calls by caller (svc, ra0, ra1): %d records' % t)
        for (c, x, y), v in svc.most_common(8):
            print('  %5.1f%% svc %s %s  <-  %s' % (100.0 * v / t, c, x[:60], y[:60]))


if __name__ == '__main__':
    main(sys.argv)
