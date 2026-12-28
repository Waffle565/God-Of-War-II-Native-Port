"""perf-gpunext: print one census frame's GL draw sequence (class, key, masks, frags, barriers, target) for a seq range.
usage: python -I port/gpunext/seq.py <run dir> <frame> [lo hi]"""
import csv, os, sys
KIND = {0: 'draw', 1: 'shuf', 2: 'clut', 3: 'clear', 4: 'pres'}
d, fr = sys.argv[1], int(sys.argv[2])
lo, hi = (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else (0, 1 << 30)
for r in csv.DictReader(open(os.path.join(d, 'gpu_census.csv'))):
    if int(r['frame']) != fr or not lo <= int(r['seq']) < hi:
        continue
    k = int(r['kind'], 16)
    c = KIND.get((k >> 16) & 7, '?') if k != 0xFFFFFFFF else 'nosp'
    print('%4s %-5s k%08x key%8s p%-3s fbo%-3s col%-4s dep%-4s %4sx%-4s cm%s dm%s dt%s/%s bl%s %s/%s st%s tex%s tb%s fc%s fr%7s sm%7s dc%7s dz%7s gst%s gsa%s fbm%s scis%s %s,%s %sx%s' % (
        r['seq'], c, k & 0xFFFFFFFF, r['key'], r['prog'], r['fbo'], r['color'], r['depth'], r['w'], r['h'], r['cmask'],
        r['dmask'], r['dtest'], r['dfunc'], r['blend'], r['bsrc'], r['bdst'], r['stest'], r['tex'], r['tbar'], r['fbochg'],
        r['frags'], r['samples'], r['dcol'], r['dz'], r['gstest'], r['gsalpha'], r['gsfbmsk'], r['scis'], r['sx'], r['sy'], r['sw'], r['sh']))
