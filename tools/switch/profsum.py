#!/usr/bin/env python3
"""Per-thread time per frame of a GoW II Switch log (agent gow2-prof1, docs/profile.md), for two phases of the
port/prof1/prof.sh scenario: gameplay (log t in [35, 60] s, before the debug save) and fight (t in [105, 330] s).
Lines used (GOW_PERF_DIAG=1; the per-5 s lines that follow one [gow-perf] line belong to its window):
  [gow-perf] ee_ms iop_ms guest_wait_ms gs_ms gsq_wait_ms    GameThread (core 1): EE + inline IOP
  [gsw-split] job_ms vu_ms vif_ms / [gsw-idle] idle_ms          GSWorker (core 2): VIF1 + VU1
  [gs-gl] busy_ms                                               GSThread (core 0): deko3d backend
  [gs-stage-run] queue_ms                                       GSStage (core 3)
  [gs-dk-gpu] busy_ms ... (GOW_DK_GPU_TIME=1)                   GPU
  [gs-hw-present] full                                          frames
  [vu1pkt] ... ktime k n ns ... (GOW_VU1PKT_KTIME=1)            per-kernel calls / ns
usage: python -I profsum.py <log.txt[.gz]> [gameplay lo-hi] [fight lo-hi]"""
import collections, gzip, re, sys

def opn(p):
    return gzip.open(p, 'rt', errors='replace') if p.endswith('.gz') else open(p, errors='replace')

def kv(l):
    return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', l)}

def main():
    path = sys.argv[1]
    ph = {'gameplay': (35, 60), 'fight': (105, 330)}
    for i, name in ((2, 'gameplay'), (3, 'fight')):
        if len(sys.argv) > i:
            a, b = sys.argv[i].split('-'); ph[name] = (float(a), float(b))
    wins = []; cur = {}; kt = collections.defaultdict(lambda: [0, 0.0]); ktwin = []
    clocks = ''
    for l in opn(path):
        if 'clocks (Hz' in l and not clocks: clocks = l.strip()
        tag = l.split(' ', 1)[0]
        if tag == '[gs-hw-present]': cur['frames'] = kv(l).get('full', 0)
        elif tag == '[gsw-split]': f = kv(l); cur.update(job=f['job_ms'], vu=f['vu_ms'], vif=f['vif_ms'], runs=f['runs'], swait=f.get('stream_wait_ms', 0))
        elif tag == '[gsw-idle]': cur['wk_idle'] = kv(l)['idle_ms']
        elif tag == '[gs-gl]': cur['gl'] = kv(l)['busy_ms']
        elif tag == '[gs-stage-run]': cur['stage_q'] = kv(l).get('queue_ms', 0)
        elif tag == '[gs-dk-gpu]': cur['gpu'] = kv(l).get('busy_ms'); cur['gpuline'] = l.strip()
        elif tag == '[gow-perf]':
            f = kv(l)
            cur.update(t=f['t'], ee=f['ee_ms'], iop=f['iop_ms'], gw=f['guest_wait_ms'], gs=f['gs_ms'], gsq=f.get('gsq_wait_ms', 0))
            wins.append(cur); cur = {}
        if '[vu1pkt]' in l and ' ktime ' in l:
            toks = l.split(' ktime ', 1)[1].split()
            d = {}
            for i in range(0, len(toks) - 2, 3):
                try: d[toks[i]] = (int(toks[i + 1]), float(toks[i + 2]))
                except ValueError: break
            ktwin.append((wins[-1]['t'] if wins else 0, d))
    print(f'# {path}\n# {clocks}')
    for name, (lo, hi) in ph.items():
        W = [w for w in wins if lo <= w.get('t', -1) <= hi and w.get('frames')]
        if not W: print(f'## {name}: no windows'); continue
        fr = sum(w['frames'] for w in W); n = len(W); T = 5000.0 * n
        fps = [w['frames'] / 5 for w in W]
        s = lambda k: sum(w.get(k) or 0 for w in W)
        print(f'## {name} t={lo:.0f}-{hi:.0f}s: {n} windows, fps avg {fr/(5*n):.1f} (min {min(fps):.1f} max {max(fps):.1f}), '
              f'frame {T/fr:.2f} ms')
        print(f'  GameThread core1: ee {s("ee")/fr:.2f} + iop {s("iop")/fr:.2f} = {(s("ee")+s("iop"))/fr:.2f} ms/f busy '
              f'({100*(s("ee")+s("iop"))/T:.0f} %), guest_wait {s("gw")/fr:.2f} ms/f, gs_ms {s("gs")/fr:.2f}, gsq_wait {s("gsq")/fr:.2f}')
        print(f'  GSWorker  core2: job {s("job")/fr:.2f} ms/f ({100*s("job")/T:.0f} %) = vu {s("vu")/fr:.2f} + vif {s("vif")/fr:.2f}; '
              f'idle {s("wk_idle")/fr:.2f}; runs/f {s("runs")/fr:.0f}; stream_wait {s("swait")/fr:.2f} (in vif)')
        print(f'  GSThread  core0: busy {s("gl")/fr:.2f} ms/f ({100*s("gl")/T:.0f} %)   GSStage core3 queue {s("stage_q")/fr:.2f} ms/f')
        R = s('runs')
        if R:  # gow2-nat26: content-normalised cost (us per VU1 run): fights differ in content, these compare builds
            print(f'  per VU1 run (us): GameThread ee+iop {1000*(s("ee")+s("iop"))/R:.2f}, GSWorker job {1000*s("job")/R:.2f} '
                  f'(vu {1000*s("vu")/R:.2f} vif {1000*s("vif")/R:.2f}), GSThread {1000*s("gl")/R:.2f}, GSStage queue {1000*s("stage_q")/R:.2f}; '
                  f'frame {1000*T/R:.2f}')
        g = [w for w in W if w.get('gpu') is not None]
        if g:
            gf = sum(w['frames'] for w in g)
            print(f'  GPU: busy {sum(w["gpu"] for w in g)/gf:.2f} ms/f ({100*sum(w["gpu"] for w in g)/(5000*len(g)):.0f} %)  last: {g[-1]["gpuline"][:220]}')
        K = collections.defaultdict(lambda: [0, 0.0])
        for t, d in ktwin:
            if lo <= t <= hi:
                for k, (c, ns) in d.items(): K[k][0] += c; K[k][1] += c * ns
        if K:
            tot = sum(v[1] for v in K.values())
            print(f'  VU1 kernels (KTIME): total {tot/1e6/fr:.2f} ms/f; top: ' + '; '.join(
                f'{k} {v[1]/1e6/fr:.2f} ms/f ({v[0]/fr:.0f} calls x {v[1]/max(1,v[0]):.0f} ns)'
                for k, v in sorted(K.items(), key=lambda x: -x[1][1])[:20]))

if __name__ == '__main__':
    main()
