"""icnet.py <icount.sh output>: the warm-pass a57_cost without the replay harness's own work (functions the game does
not run per VU1 run: silentNativeHash's result hashing, the per-record classification of GOW_VU1N_REPLAY_FAMS with
code generation 0: memcmp / FNV / codeInfoFor). Needs TOP large enough (e.g. TOP=80) to list them. Prints
"net=<M> total=<M>" in millions."""
import re
import sys

HARNESS = ('silentNativeHash', '__memcmpeq', 'memcmp', 'codeInfoFor', 'fnv', 'isProgram', 'replayRun', 'fixedHash',
           'kindOf', 'RangeMemo', 'replay(')
t = open(sys.argv[1]).read().split('\n')
tot = float(re.search(r'a57_cost=([0-9.]+)M', t[0]).group(1)) if 'a57_cost' in t[0] else None
for line in t:
    if 'a57_cost=' in line:
        tot = float(re.search(r'a57_cost=([0-9.]+)M', line).group(1))
over = 0.0
for line in t:
    m = re.match(r'\s+([0-9.]+)M\s+[0-9.]+%\s+(.*)$', line)
    if m and any(h in m.group(2) for h in HARNESS):
        over += float(m.group(1))
print(f"net={tot - over:.2f}M total={tot:.2f}M")
