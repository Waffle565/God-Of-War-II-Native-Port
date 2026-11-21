import re
p = 'port/hw/console_hw.sh'
s = open(p, newline='').read()
old = [l for l in s.split('\n') if l.startswith('def_now() {')]
assert len(old) == 1
new = ('def_now() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/^CURRENT_DEFAULT: *//; s/ .*//"; }'
       '  # only the CURRENT_DEFAULT line (coordinator rule)\n'
       'def_md5() { grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1 | sed "s/.*main_md5=//; s/ .*//"; }')
s = s.replace(old[0], new)
open(p, 'w', newline='').write(s)
print('ok')
