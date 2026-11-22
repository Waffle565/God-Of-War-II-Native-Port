# gpu-wk: GSWorker ms/f from linesamp time files (time_g / time_f / samp) and the run's [gow2-fps] lines
import re, sys, os
d = sys.argv[1]
log = open(os.path.join(d, 'run.log'), errors='replace').read()
fps = [(float(t), float(f)) for t, f in re.findall(r'\[gow2-fps\] t=([\d.]+) fps=([\d.]+)', log)]
# linesamp starts its window <delay> s after the exe (run.log t counts from the exe start too, ~same origin)
for name, a, b in (('time_g.txt', 165, 185), ('time_f.txt', 197, 317), ('samp.txt', 195, 305)):
    p = os.path.join(d, name)
    if not os.path.exists(p): continue
    m = re.match(r'window ([\d.]+) s cpu ([\d.]+) s', open(p).readline())
    if not m: print(name, 'no data'); continue
    w, c = float(m.group(1)), float(m.group(2))
    fr = [f for t, f in fps if a + 5 <= t <= b + 2.5]
    fp = sum(fr) / max(1, len(fr))
    print('%s: window %.1f s fps %.1f GSWorker cpu %.1f %% = %.2f ms/f' % (name, w, fp, 100 * c / w, 1000 * c / (w * fp)))
