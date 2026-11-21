p='docs/status.md'
s=open(p,encoding='utf-8',newline='').read()
a=s.index('## Native save store + direct hardware calls (agent gow2-hw1')
b=s.find('\n## ',a+10)
new=open('port/hw/status_sec.md',encoding='utf-8').read()
s=s[:a]+new+(s[b:] if b!=-1 else '')
open(p,'w',encoding='utf-8',newline='').write(s)
