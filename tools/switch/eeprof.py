#!/usr/bin/env python3
"""GoW II Switch PC-sample profile per thread (agent gow2-prof1, docs/profile.md).

usage: python -I eeprof.py <pcs_<thread>.txt[.gz]> <syms.txt[.gz]> <first_ms> <last_ms> [--frames N] [--top 50]
       [--csv out.csv]

syms = `aarch64-none-elf-nm -C --defined-only -n <elf>` of the build that wrote the samples (port/prof1/syms_*.txt.gz).
Sums the sampler windows ("w <ms> ...") whose end lies in [first_ms, last_ms]; classifies every sample:
  wait     stopped in a system call (svc samples, by svc number from the 'c' lines)
  ee       recompiled EE function (sub_XXXXXXXX_...) = guest game / SDK code incl. what the compiler inlined into it
  ovr      hand-written override of an EE function (port/overrides/gow2_overrides.cpp, anonymous gow2*)
  other    everything else, grouped by a name rule (runtime helpers, IOP, VU1, GS, libc ...)
--frames N: frames rendered in the same time span, to print ms per frame (window ms x share / N).
"""
import bisect, collections, gzip, re, sys

def opn(p):
    return gzip.open(p, 'rt', errors='replace') if p.endswith('.gz') else open(p, errors='replace')

GROUPS = [  # first match wins; order matters
    ('WAIT: in a system call (svc*)', r'^svc[A-Z]'),
    ('vu1 native/packet', r'vu1nat|vu1pkt|Vu1Pkt|VU1Native|^vu1|ps2_vu1|VU1Interp|vu1::|Vu1|VU1'),
    ('vif / dma chain', r'[Vv]if|VIF|DmaChain|sendDmaChain|appendGuestBytes|ChainCopier|chain'),
    ('gs frontend / backend', r'^gs|Gs[A-Z]|GS[A-Z]|gs_|GSStage|GsHw|GsThreaded|deko|dk[A-Z]|^dk|Dk'),
    ('iop (native IRX, sound, imports)', r'[Ii]op|IOP|SoundEngine|snd989|Spu|SPU|smpd|Smpd|sce[A-Z].*Irx|Sif|SIF|Mc2|mc2'),
    ('dispatch / scheduler', r'dispatchGuestBranch|EeScheduler|lookupFunction|processDueDeadlines|checkpoint|Scheduler|dispatch'),
    ('ee syscalls / kernel hle', r'[Ss]yscall|ps2_syscalls|Kernel|kernel|Thread|Sema|Intc|Dmac|interrupt|Interrupt'),
    ('guest memory helpers', r'PS2Memory|Ps2Memory|ps2Memory|readMem|writeMem|Memory::|memory|Tlb|tlb|ps2_mem|guestPtr|getMemPtr'),
    ('libc memcpy/memmove/memset', r'^(memcpy|memmove|memset|__memcpy|__memmove|__memset)'),
    ('malloc / free / containers', r'malloc|free|_Rb_tree|operator new|operator delete|unordered|hashtable|_M_'),
    ('locks / libnx sync', r'mutex|Mutex|condvar|CondVar|rwlock|__nx|nx_|svc[A-Z]|armGetSystemTick|_lock'),
]
SVC = {0x0b: 'SleepThread', 0x1a: 'ArbitrateLock (mutex)', 0x1c: 'WaitProcessWideKeyAtomic (condvar)',
       0x18: 'WaitSynchronization', 0x1b: 'ArbitrateUnlock', 0x1d: 'SignalProcessWideKey', 0x34: 'WaitForAddress',
       0x35: 'SignalToAddress', 0x07: 'ExitProcess'}

def main():
    a = sys.argv[1:]
    top = 50; frames = None; csvp = None
    if '--top' in a: i = a.index('--top'); top = int(a[i + 1]); del a[i:i + 2]
    if '--frames' in a: i = a.index('--frames'); frames = float(a[i + 1]); del a[i:i + 2]
    if '--csv' in a: i = a.index('--csv'); csvp = a[i + 1]; del a[i:i + 2]
    pcs, symf, lo, hi = a[0], a[1], int(a[2]), int(a[3])
    hist = collections.Counter(); svcs = collections.Counter(); svcc = collections.Counter()
    windows = samples = 0; t_first = t_last = None; use = False; prev_t = None; span_ms = 0
    for line in opn(pcs):
        p = line.split()
        if not p: continue
        if p[0] == 'w':
            t = int(p[1]); use = lo <= t <= hi
            if use:
                windows += 1; samples += int(p[2])
                span_ms += (t - prev_t) if prev_t is not None else 5000
            prev_t = t
            continue
        if not use: continue
        if p[0] == 'c':
            svcs[int(p[1], 16)] += int(p[4]); svcc[(int(p[1], 16), int(p[2], 16), int(p[3], 16))] += int(p[4])
        else:
            hist[int(p[0], 16)] += int(p[1])
    syms = []
    for l in opn(symf):
        q = l.rstrip('\n').split(' ', 2)
        if len(q) == 3 and q[1] in 'tTwW': syms.append((int(q[0], 16), q[2]))
    addrs = [s[0] for s in syms]
    def sym(o):
        i = bisect.bisect_right(addrs, o) - 1
        return syms[i][1] if i >= 0 else '?'
    tot = sum(hist.values()) or 1
    wait = sum(v for k, v in svcs.items() if k != 0x7f)
    by_fn = collections.Counter(); by_grp = collections.Counter(); ee = collections.Counter()
    for o, n in hist.items():
        s = sym(o); by_fn[s] += n
        short = s.split('(')[0]
        if re.match(r'^sub_[0-9A-Fa-f]{8}', short): g = 'ee recompiled code'; ee[short] += n
        elif re.search(r'\bgow2[A-Z]', short): g = 'ee overrides (gow2*)'; ee[short + ' [ovr]'] += n
        else:
            g = 'other'
            for name, rx in GROUPS:
                if re.search(rx, short): g = name; break
        by_grp[g] += n
    ms = lambda n: (span_ms * n / tot / frames) if frames else None
    print(f'# {pcs}: windows={windows} span={span_ms/1000:.1f}s samples={samples} counted={tot} '
          f'in_svc={wait} ({100*wait/tot:.1f} %)' + (f' frames={frames:.0f}' if frames else ''))
    print('## groups (share of all samples)')
    for g, n in by_grp.most_common():
        print(f'{100*n/tot:6.2f}%' + (f' {ms(n):6.2f} ms/f' if frames else '') + f'  {g}')
    print('## system calls (waits) by svc')
    for k, n in svcs.most_common(8):
        print(f'{100*n/tot:6.2f}%' + (f' {ms(n):6.2f} ms/f' if frames else '') + f'  svc {k:#04x} {SVC.get(k, "")}')
    print('## svc samples by svc and the first two callers on the stack')
    for (k, r1, r2), n in svcc.most_common(12):
        print(f'{100*n/tot:6.2f}%  {k:#04x}  {sym(r1).split("(")[0][:60]}  <-  {sym(r2).split("(")[0][:60]}')
    busy = tot - wait
    eetot = sum(ee.values())
    print(f'## top {top} EE functions (self time; % of all samples / % of non-wait samples / % of EE code)'
          f'  EE code total {100*eetot/tot:.2f} % of samples')
    rows = []
    for k, (f, n) in enumerate(ee.most_common(top), 1):
        rows.append((k, f, n))
        print(f'{k:3d} {100*n/tot:6.2f}% {100*n/busy:6.2f}% {100*n/eetot:6.2f}%' +
              (f' {ms(n):6.3f} ms/f' if frames else '') + f'  {f}')
    cum = sum(n for _, _, n in rows)
    print(f'   top {top} together: {100*cum/tot:.2f} % of samples, {100*cum/max(1,eetot):.1f} % of EE code')
    print('## top 40 symbols overall')
    for s, n in by_fn.most_common(40):
        print(f'{100*n/tot:6.2f}%' + (f' {ms(n):6.3f} ms/f' if frames else '') + f'  {s[:130]}')
    if csvp:
        with open(csvp, 'w') as f:
            f.write('rank,function,samples,pct_all,pct_busy,pct_ee,ms_per_frame\n')
            for k, fn, n in rows:
                f.write(f'{k},{fn},{n},{100*n/tot:.3f},{100*n/busy:.3f},{100*n/eetot:.3f},{ms(n) if frames else ""}\n')

if __name__ == '__main__':
    main()
