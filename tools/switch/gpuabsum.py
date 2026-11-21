# GPU-path A/B summary (agent gow2-gpu3, docs/history/gpu-vu1.md "Step 3"): a GOW_GPU_VU1_AB=1 log split by the [gpuvu1-ab]
# tag of each 5 s window (ab=1: that window used the GPU path). Fight windows: GSWorker job_ms >= 95 % of the window.
# Per side: fps ([gs-hw-present] full / 5), worker ms per frame (gsw-split job_ms / frames), GPU busy ms per frame
# ([gs-dk-gpu] busy_ms / frames, GOW_DK_GPU_TIME=1) and GS-thread draw ms per frame when logged. The other lines are
# taken from the last value seen before the window's [gpuvu1-ab] line (they come every ~5 s, not aligned).
# usage: python -I tools/switch/gpuabsum.py <log.txt>...
import re
import sys

for path in sys.argv[1:]:
    fps = job = gpu = win = None
    side = {0: [], 1: []}
    for line in open(path, encoding='utf-8', errors='replace'):
        if line.startswith('[gs-hw-present]'):
            m = re.search(r'full=(\d+)', line)
            fps = int(m.group(1)) / 5.0 if m else fps
        elif line.startswith('[gsw-split]'):
            f = dict(re.findall(r'(\w+)=([\d.]+)', line))
            win, job = float(f['window']) * 1000.0, float(f['job_ms'])
        elif line.startswith('[gs-dk-gpu]'):
            m = re.search(r'busy_ms=([\d.]+)', line)
            gpu = float(m.group(1)) if m else gpu
        elif line.startswith('[gpuvu1-ab]'):
            ab = int(line.split('=')[1])
            if fps and job is not None and win and job >= 0.95 * win:
                side[ab].append((fps, job, gpu))
    print(path)
    for ab in (0, 1):
        rows = side[ab]
        if not rows:
            print(f'  ab{ab}: no fight windows')
            continue
        frames = sum(r[0] * 5.0 for r in rows)
        g = [r for r in rows if r[2] is not None]
        gms = sum(r[2] for r in g) / max(1.0, sum(r[0] * 5.0 for r in g))
        print(f'  ab{ab} ({"GPU" if ab else "CPU"}): {len(rows)} windows, fps {frames / (5.0 * len(rows)):.1f}, worker '
              f'{sum(r[1] for r in rows) / frames:.2f} ms/frame, GPU busy {gms:.2f} ms/frame')
