# gow2-gpu12: wait (<= N s) until a file contains a regex, or (lock mode) until a file is gone. usage: waitfor.py <file> <regex|-gone> [N=560]
import sys, time, re, os
f, rx = sys.argv[1], sys.argv[2]; n = float(sys.argv[3]) if len(sys.argv) > 3 else 560
t0 = time.time()
while time.time() - t0 < n:
    if rx == '-gone':
        if not os.path.exists(f): print('GONE'); sys.exit(0)
    elif os.path.exists(f) and re.search(rx, open(f, errors='replace').read()): print('MATCH'); sys.exit(0)
    time.sleep(10)
print('TIMEOUT'); sys.exit(1)
