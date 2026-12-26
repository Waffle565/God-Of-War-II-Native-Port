"""fair-stick (2026-12-26): does a held left stick make Kratos walk on the console? Separates the game from the bot.
Mode 'hold' keeps ONE usb-botbase connection open for the whole hold (setStick, shots during the hold through the same
connection, release); mode 'split' sends setStick on its own connection and closes it (as port/cpu2ab/drive.sh does:
one switch_bot.py process per command), then takes the shots on new connections and releases at the end.
Every step's wall time is printed (python time, not the shell's sleep). Refuses to press anything unless the running
title is GoW II (0100D0D0600C0000). SIDE=RIGHT in the environment: the right stick. Run through port/hw/redact_run.py from the GoW1 repo root.
usage: python -I stickprobe.py <out dir> <hold|split> <x> <y> <secs> [shots during the hold, default 3]"""
import importlib.util
import os
import sys
import time

G1_TOOLS = r'C:\Users\lovas\Claude\God Of War\tools'
spec = importlib.util.spec_from_file_location('switch_bot', os.path.join(G1_TOOLS, 'switch_bot.py'))
sb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sb)
TID = '0100D0D0600C0000'


def bot():
    return sb.Bot(sb.address([]))


def hx(v):
    v = max(-1.0, min(1.0, float(v)))
    n = int(v * 0x7FFF)
    return ('-0x%X' % -n) if n < 0 else ('0x%X' % n)


def main(argv):
    if len(argv) < 6:
        sys.exit(__doc__)
    out, mode, x, y, secs = argv[1], argv[2], argv[3], argv[4], float(argv[5])
    nshots = int(argv[6]) if len(argv) > 6 else 3
    os.makedirs(out, exist_ok=True)
    k = len([f for f in os.listdir(out) if f.startswith('p') and f.endswith('.jpg')])
    t0 = time.time()
    b = bot()
    if b.send('getTitleID') != TID:
        sys.exit('GoW II not running: nothing pressed')
    tag = '%s%s_%s_%s_%s' % (os.environ.get('SIDE', 'LEFT')[0], mode, x, y, argv[5])
    b.shot(os.path.join(out, 'p%02d_%s_before.jpg' % (k, tag)))
    side = os.environ.get('SIDE', 'LEFT')
    cmd = 'setStick %s %s %s' % (side, hx(x), hx(y))
    ts = time.time()
    b.send(cmd)
    print('%.2f set %s (%s)' % (ts - t0, cmd, mode), flush=True)
    if mode == 'split':
        b.sock.close()
        b = None
    step = secs / (nshots + 1)
    for i in range(nshots):
        time.sleep(max(0.0, ts + step * (i + 1) - time.time()))
        c = b or bot()
        c.shot(os.path.join(out, 'p%02d_%s_during%d.jpg' % (k, tag, i + 1)))
        print('%.2f shot during %d' % (time.time() - t0, i + 1), flush=True)
        if b is None:
            c.sock.close()
    time.sleep(max(0.0, ts + secs - time.time()))
    c = b or bot()
    c.send('setStick %s 0x0 0x0' % side)
    print('%.2f released (held %.2f s)' % (time.time() - t0, time.time() - ts), flush=True)
    time.sleep(0.5)
    c.shot(os.path.join(out, 'p%02d_%s_after.jpg' % (k, tag)))
    print('%.2f done' % (time.time() - t0), flush=True)


if __name__ == '__main__':
    main(sys.argv)
