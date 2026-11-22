"""gpu-sh: console run summary (one or more run dirs): gameplay / fight fps from [gs-hw-present] full= per 5 s window
(gameplay = windows 7-11, fight = windows 20 to the end, the pad-script phases' layout), GSThread ms/f ([gs-gl] busy_ms /
frames), GSWorker ms/f (5000 - [gsw-idle] idle_ms) / frames, TextureBarriers / frame ([gs-dk-binds] barriers), SSBO copies,
GPU busy / categories ([gs-dk-gpu]) and the top vertex stages ([gs-dk-gpu-vs]) per fight frame, mesh direct writes.
usage: python sum.py <run dir> [...]"""
import re
import sys


def nums(lines, key, rx):
    out = []
    for ln in lines:
        if ln.startswith(key):
            m = re.search(rx, ln)
            if m:
                out.append(float(m.group(1)))
    return out


def main():
    for d in sys.argv[1:]:
        lines = open(d + '/log.txt', encoding='utf-8', errors='replace').read().splitlines()
        full = nums(lines, '[gs-hw-present]', r'full=(\d+)')
        busy = nums(lines, '[gs-gl]', r'busy_ms=([\d.]+)')
        idle = nums(lines, '[gsw-idle]', r'idle_ms=([\d.]+)')
        bar = nums(lines, '[gs-dk-binds]', r'barriers=(\d+)')
        F = slice(19, None)
        G = slice(6, 11)
        fr = sum(full[F]) or 1.0
        fps = lambda s: sum(full[s]) / (5.0 * max(1, len(full[s])))
        print(f'== {d}')
        print(f'  gameplay {fps(G):.1f} fps, fight {fps(F):.1f} fps ({len(full)} windows)')
        print(f'  fight GSThread {sum(busy[F]) / fr:.1f} ms/f, GSWorker {sum(5000.0 - x for x in idle[F]) / fr:.1f} ms/f, barriers {sum(bar[F]) / fr:.0f} /f'
              f' (gameplay {sum(bar[G]) / (sum(full[G]) or 1):.0f} /f)')
        gpu = [ln for ln in lines if ln.startswith('[gs-dk-gpu]')]
        if gpu:
            # windows of the fight: the same 5 s cadence as [gs-hw-present]; take the last 20
            tail = gpu[-20:]
            frames = sum(full[-20:]) or 1.0
            acc = {}
            for ln in tail:
                for k, v in re.findall(r'(\w+)=([\d.]+)', ln):
                    acc[k] = acc.get(k, 0.0) + float(v)
            print('  GPU ms/f: ' + ' '.join(f'{k} {v / frames:.2f}' for k, v in acc.items()))
            vs = {}
            for ln in [ln for ln in lines if ln.startswith('[gs-dk-gpu-vs]')][-20:]:
                for k, v in re.findall(r'([0-9a-f]{8})=([\d.]+)/', ln):
                    vs[k] = vs.get(k, 0.0) + float(v)
            top = sorted(vs.items(), key=lambda kv: -kv[1])[:12]
            print('  vertex stages ms/f: ' + ' '.join(f'{k} {v / frames:.2f}' for k, v in top))
        ss = [ln for ln in lines if ln.startswith('[gs-dk-ssbo]')]
        if ss:
            print('  ' + ss[-1])
        dw = [ln for ln in lines if 'direct writes' in ln]
        if dw:
            print('  ' + dw[-1])
        st = [ln for ln in lines if 'mesh storage writes' in ln]
        if st:
            print('  ' + st[0])


if __name__ == '__main__':
    main()
