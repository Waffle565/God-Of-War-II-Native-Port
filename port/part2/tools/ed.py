# gpu-part2: exact multi-line replacements keeping the file's line endings. usage: python ed.py <file> <spec.py>
# spec.py calls R(old, new[, count]) with '\n' line ends
import sys
p = sys.argv[1]
s = open(p, newline='').read()
crlf = '\r\n' in s
s = s.replace('\r\n', '\n')
def R(a, b, cnt=1):
    global s
    n = s.count(a)
    assert n == cnt, (a[:80], n)
    s = s.replace(a, b)
exec(open(sys.argv[2]).read())
open(p, 'w', newline='').write(s.replace('\n', '\r\n') if crlf else s)
print('ok', p)
