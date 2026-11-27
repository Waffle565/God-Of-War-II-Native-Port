# gow2-af: tracked files of <B> byte-equal to <A>'s get A's mtime (so the copied build folder sees them unchanged)
import os, subprocess, sys
a, b = sys.argv[1], sys.argv[2]
files = subprocess.run(['git', '-C', b, 'ls-files', '-z'], capture_output=True).stdout.decode().split('\0')
n = 0
for f in filter(None, files):
    pa, pb = os.path.join(a, f), os.path.join(b, f)
    try:
        sa, sb = os.stat(pa), os.stat(pb)
        if sa.st_size == sb.st_size and open(pa, 'rb').read() == open(pb, 'rb').read():
            os.utime(pb, ns=(sa.st_atime_ns, sa.st_mtime_ns)); n += 1
    except OSError:
        pass
print('mtimes', n)
