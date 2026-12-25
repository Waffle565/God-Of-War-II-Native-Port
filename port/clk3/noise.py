"""sw-clk3: run-to-run noise of the fight (phase 1b) from the same-setting repeats and ABBA pairs in
port/clk1/tab_all.txt + port/clk2/tab_all.txt (+ port/clk3/tab_all.txt if present): pooled single-run SD per metric
and SD of one pair's difference (around each comparison's mean), and the ABBA pairs needed to detect an effect
(two-sided 5 %, power 80 %: n = ((1.96 + 0.84) x sd_pair / effect)^2). usage: python -I port/clk3/noise.py"""
import os, statistics as st
M = ['fps', 'min', 'GameThread', 'worker', 'GSthread', 'GPU']
rows = {}
for f in ('port/clk1/tab_all.txt', 'port/clk2/tab_all.txt', 'port/clk3/tab_all.txt'):
    if not os.path.exists(f):
        continue
    tag = f.split('/')[1]
    for l in open(f):
        c = [x.strip() for x in l.strip().strip('|').split('|')]
        rows[tag + ':' + c[0]] = [float(x) for x in c[1:7]]
G = {  # same-setting fight repeats (same package, same session family)
    'clk2 A': ['clk2:r01_a_f1', 'clk2:r04_a_f2', 'clk2:r05_a_f3'],
    'clk2 C': ['clk2:r02_c_f1', 'clk2:r03_c_f2', 'clk2:r06_c_f3'],
    'clk1 irx A': ['clk1:r17_xa_f1', 'clk1:r20_xa_f2', 'clk1:r25_xa_f3'],
    'clk1 irx K': ['clk1:r18_xk_f1', 'clk1:r19_xk_f2', 'clk1:r26_xk_f3'],
    'clk1 c10 A': ['clk1:r01_a_max', 'clk1:r09_a2_max', 'clk1:r12_emc1600_f2', 'clk1:r16_a_f4'],
    'clk1 c10 emc': ['clk1:r10_emc1331_f1', 'clk1:r11_emc1331_f2'],
    'clk3 A': ['clk3:r01_a_f1', 'clk3:r04_a_f2', 'clk3:r06_a_f3'],
    'clk3 S': ['clk3:r02_s_f1', 'clk3:r03_s_f2', 'clk3:r05_s_f3', 'clk1:r08_d_stock'],
}
P = {  # ABBA pairs (A run, B run) per comparison
    'clk2 C-A': [('clk2:r01_a_f1', 'clk2:r02_c_f1'), ('clk2:r04_a_f2', 'clk2:r03_c_f2'), ('clk2:r05_a_f3', 'clk2:r06_c_f3')],
    'clk1 K-A': [('clk1:r17_xa_f1', 'clk1:r18_xk_f1'), ('clk1:r20_xa_f2', 'clk1:r19_xk_f2'), ('clk1:r25_xa_f3', 'clk1:r26_xk_f3')],
    'clk1 emc-A': [('clk1:r09_a2_max', 'clk1:r10_emc1331_f1'), ('clk1:r12_emc1600_f2', 'clk1:r11_emc1331_f2')],
    'clk3 S-A': [('clk3:r01_a_f1', 'clk3:r02_s_f1'), ('clk3:r04_a_f2', 'clk3:r03_s_f2'), ('clk3:r06_a_f3', 'clk3:r05_s_f3')],
}
def pooled(groups):
    out = []
    for i in range(6):
        ss = df = 0
        for g in groups.values():
            v = [rows[k][i] for k in g if k in rows]
            if len(v) >= 2:
                ss += st.variance(v) * (len(v) - 1); df += len(v) - 1
        out.append(((ss / df) ** 0.5 if df else float('nan'), df))
    return out
sd1 = pooled(G)
print('single-run SD (pooled):', ' '.join(f'{m} {s:.2f}' for m, (s, d) in zip(M, sd1)), f'(df {sd1[0][1]})')
ss = [0.0] * 6; df = 0
for name, pr in P.items():
    pr = [(a, b) for a, b in pr if a in rows and b in rows]
    if len(pr) < 2:
        continue
    d = [[rows[b][i] - rows[a][i] for a, b in pr] for i in range(6)]
    print(f'{name} ({len(pr)} pairs): ' + ' '.join(f'{m} {st.mean(x):+.2f}' for m, x in zip(M, d)))
    for i in range(6):
        ss[i] += st.variance(d[i]) * (len(pr) - 1)
    df += len(pr) - 1
sdp = [(s / df) ** 0.5 for s in ss]
print('pair-difference SD (pooled):', ' '.join(f'{m} {s:.2f}' for m, s in zip(M, sdp)), f'(df {df})')
for i, m in enumerate(M):
    for eff in (1.0,):
        n = ((1.96 + 0.84) * sdp[i] / eff) ** 2
        print(f'  {m}: pairs to detect {eff:g} = {n:.1f}; half-width of the 95 % CI of the mean difference with 4 pairs '
              f'{2.0 * sdp[i] / 2:.2f}, 6 pairs {2.0 * sdp[i] / 6 ** 0.5:.2f}')
