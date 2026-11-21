# summarize [mc2] trace: collapse repeats, keep save hook lines. usage: sumtrace.py log
import sys
prev=None; n=0
def flush():
    global n
    if prev is not None:
        sys.stdout.write(prev if n==1 else prev.rstrip('\n')+f'   x{n}\n')
for l in open(sys.argv[1],encoding='latin1'):
    if not (l.startswith('[mc2]') or 'gow2-save' in l): continue
    key=l
    if prev is not None and l.startswith('[mc2] issue cmd=2') or (prev is not None and l==prev):
        pass
    if l==prev: n+=1; continue
    flush(); prev=l; n=1
flush()
