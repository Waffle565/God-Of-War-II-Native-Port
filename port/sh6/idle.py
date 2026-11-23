"""gpu-sh6: fight windows (20+) of a console run: fps, worker idle ms/f ([gsw-idle]), GS queue wait ms/f (gsq_wait_ms), waits/f"""
import re, sys
for d in sys.argv[1:]:
    L = open(d + '/log.txt', errors='replace').read().splitlines()
    g = lambda k, rx: [float(re.search(rx, l).group(1)) for l in L if l.startswith(k) and re.search(rx, l)]
    full = g('[gs-hw-present]', r'full=(\d+)'); idle = g('[gsw-idle]', r'idle_ms=([\d.]+)'); w = g('[gsw-idle]', r'waits=(\d+)')
    q = g('[gow-perf]', r'gsq_wait_ms=([\d.]+)')
    F = slice(19, None); fr = sum(full[F]) or 1
    print(f"{d}: fight {fr/5/len(full[F]):.1f} fps, worker idle {sum(idle[F])/fr:.2f} ms/f ({sum(w[F])/fr:.2f} waits/f), gsq_wait {sum(q[F])/fr:.2f} ms/f")
