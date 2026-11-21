import sys
# usage: rep31.py <file> <spec.py>  spec defines R = [(old, new), ...] with \n line ends; applied in the file's line ending
p=sys.argv[1]; b=open(p,'rb').read().decode()
crlf = b.count('\r\n') > b.count('\n')//2
ns={}; exec(open(sys.argv[2]).read(), ns)
for old,new in ns['R']:
    if crlf: old=old.replace('\n','\r\n'); new=new.replace('\n','\r\n')
    c=b.count(old)
    if c!=1: print('MATCH',c,repr(old[:80])); sys.exit(1)
    b=b.replace(old,new)
open(p,'wb').write(b.encode()); print('ok', len(ns['R']))
