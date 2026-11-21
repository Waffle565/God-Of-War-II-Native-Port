# gow2-iopn31: CURRENT_DEFAULT -> update_iopn31c (line 4 of docs/status.md only)
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8', newline='').read()
lines = s.split('\n')
i = next(k for k, l in enumerate(lines) if l.startswith('CURRENT_DEFAULT:'))
assert 'update_nat29i' in lines[i], lines[i][:80]
lines[i] = ('CURRENT_DEFAULT: update_iopn31c main_md5=530252bfe912c5a95cd60330a327269e source=gow2-switch 05cfcef (= update_nat29i\'s '
            '129c64e + gow2-iop iopn31 20a88f9 .. 10c0b49: request thread lock waits, tick / loader thread stubs, exact fill / VPK / '
            '0x3b cycles, fn 0b handle 0, grain 44, looping stream restart; gow2-iopn31 full handheld check r2 `M M 1 2 3 1b Pb Pb 1b`: '
            'ACCEPT ok, 0 989 ERROR / OUT OF DATA, movie 3758 / ended=1 x2, missing_audible 0, save / load / migrated card -> gameplay, '
            'IRX windows save 0 / fight 1 (Pb 15-16))')
open(p, 'w', encoding='utf-8', newline='').write('\n'.join(lines))
print('ok')
