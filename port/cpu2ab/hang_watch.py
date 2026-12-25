"""sw-cpu2ab heat hour: external picture watch during a run's stay (the log is not readable while the game runs).
Every 10 s takes the newest stay_*.jpg of <run dir>; when N (default 7, ~60 s) newest play shots in a row are the same
picture (mean abs diff of 160x90 greyscale < 1.0) the game is taken as hung: prints HANG and creates
port/cpu2ab/stop.req (reload_cycle stops at its next check, the harness closes the game and restores the default).
Ends when <session log> shows "reload_cycle end" or after <max s>. usage: python hang_watch.py <run dir> <session log> [max s=4500]"""
import glob
import os
import sys
import time
from PIL import Image, ImageChops, ImageStat

run, slog = sys.argv[1], sys.argv[2]
mx = float(sys.argv[3]) if len(sys.argv) > 3 else 4500
STOP = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'stop.req')
t0, last, same, prev = time.time(), None, 0, None
while time.time() - t0 < mx:
    try:
        if 'reload_cycle end' in open(slog, encoding='utf-8', errors='replace').read():
            break
    except OSError:
        pass
    fs = sorted(glob.glob(os.path.join(run, 'stay_*.jpg')), key=os.path.getmtime)
    if fs and fs[-1] != last:
        last = fs[-1]
        try:
            im = Image.open(last).convert('L').resize((160, 90))
        except OSError:
            time.sleep(10); continue
        if prev is not None:
            d = ImageStat.Stat(ImageChops.difference(im, prev)).mean[0]
            same = same + 1 if d < 1.0 else 0
            if same >= int(os.environ.get('HANG_N', '7')):
                print(time.strftime('%H:%M:%S'), 'HANG: same picture in', same + 1, 'shots, stop.req set', flush=True)
                open(STOP, 'w').write('hang_watch\n'); break
        prev = im
    time.sleep(10)
print(time.strftime('%H:%M:%S'), 'hang_watch end', flush=True)
