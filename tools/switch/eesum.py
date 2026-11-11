# EE thread per frame in GoW II Switch fight windows (agent gow2-ee): ee_ms, iop_ms, guest_wait_ms of [gow-perf] per
# frame, for the windows whose GSWorker job_ms >= 95 % (the fightsum.py rule). usage: python -I eesum.py <log.txt>...
import re,sys
for path in sys.argv[1:]:
    rows=[]; fight=False; fps=None
    for l in open(path,encoding='utf-8',errors='replace'):
        if l.startswith('[gsw-split]'):
            f=dict(re.findall(r'(\w+)=([\d.]+)',l)); fight=float(f['job_ms'])>=0.95*float(f['window'])*1000
        elif l.startswith('[gow-perf]') and fight:
            f=dict(re.findall(r'(\w+)=([\d.]+)',l)); rows.append([float(f['ee_ms']),float(f['iop_ms']),float(f['guest_wait_ms']),None])
        elif l.startswith('[gs-hw-present]') and rows and rows[-1][3] is None and fight:
            rows[-1][3]=int(re.search(r'full=(\d+)',l).group(1))
    rows=[r for r in rows if r[3]]
    if not rows: print(path,'no fight windows'); continue
    fr=sum(r[3] for r in rows); n=len(rows)
    ee=sum(r[0] for r in rows); io=sum(r[1] for r in rows); gw=sum(r[2] for r in rows)
    print(f'# {path}: {n} fight windows, fps {fr/(5*n):.1f}; per frame: ee {ee/fr:.2f} ms, iop {io/fr:.2f}, ee+iop {(ee+io)/fr:.2f}, guest_wait {gw/fr:.2f}')
