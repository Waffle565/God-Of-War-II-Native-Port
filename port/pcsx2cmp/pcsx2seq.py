"""Run a PCSX2 reference sequence (docs/pcsx2-compare.md).

usage: python -I pcsx2seq.py <run name> <card.ps2 or -> "<step>;<step>;..."
steps:  st=<s1>/<s2>/..:<timeout>   wait until the game state word 0x2D8EC0 is one of the (hex) states
        w=<seconds>                  sleep
        k=<button>[*hold]            pad button / stick (pcsx2drv.KEYS)
        s=<name>                     screenshot -> runs/<run>/<name>.png
        b=<name>:<n>:<interval>      n screenshots <interval> s apart -> <name>_<i>.png (for alignment by best match)
        sw                           toggle the software renderer (F9; give it ~2 s before the next shot)
        r=<HW renderer>              (only before the first step) Renderer id written to the ini: 3 D3D11, 14 Vulkan, 12 GL
        mem=<hex addr>:<hex value>   PINE write32 (not used for the pictures, test only)
        ss=<slot>                    PINE save state to that slot (pcsx2/sstates/, eeMemory.bin inside the .p2s zip)
The card is copied to pcsx2/memcards/Mcd001.ps2 first (the PCSX2 copy only reads / writes its own memcards folder).
"""
import os
import shutil
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pcsx2drv as d


def main():
    name, card, steps = sys.argv[1], sys.argv[2], [s.strip() for s in sys.argv[3].split(';') if s.strip()]
    out = os.path.join(d.HERE, 'runs', name)
    os.makedirs(out, exist_ok=True)
    logf = open(os.path.join(out, 'seq.log'), 'w')
    p = d.Pcsx2()

    def log(msg):
        line = f'[{time.time() - p.t0:7.2f}] {msg}'
        print(line, flush=True)
        logf.write(line + '\n')
        logf.flush()

    p.log = log
    mc = os.path.join(d.PCSX2, 'memcards', 'Mcd001.ps2')
    if card != '-':
        shutil.copy(card, mc)
    elif os.path.exists(mc):
        os.remove(mc)
    p.start()
    last = None
    try:
        for st in steps:
            k, _, v = st.partition('=')
            if k == 'st':
                states, _, to = v.partition(':')
                want = {int(x, 16) for x in states.split('/')}
                r = p.wait_state(want, float(to or 120))
                log(f'state {r} (wanted {sorted(want)})')
                if r is None:
                    break
            elif k == 'w':
                end = time.time() + float(v)
                while time.time() < end:
                    time.sleep(min(0.5, max(0.0, end - time.time())))
                    s = p.state()
                    if s != last:
                        log(f'state -> {s:#x}')
                        last = s
            elif k == 'k':
                b, _, hold = v.partition('*')
                p.key(b, float(hold or 0.25))
                log(f'key {b}')
            elif k == 's':
                p.shot(os.path.join(out, v + '.png'))
            elif k == 'b':
                n_, cnt, iv = v.split(':')
                for i in range(int(cnt)):
                    t = time.time()
                    p.shot(os.path.join(out, f'{n_}_{i}.png'))
                    time.sleep(max(0.0, float(iv) - (time.time() - t)))
            elif k == 'sw':
                p.key('F9', 0.1)
                log('toggle software renderer')
            elif k == 'mem':
                a, val = v.split(':')
                p.pine.write32(int(a, 16), int(val, 16))
                log(f'mem {a} = {val}')
            elif k == 'ss':
                p.pine._call(9, bytes([int(v)]))
                time.sleep(3)
                log(f'save state slot {v}')
            p.minimize()
    finally:
        log('stop')
        p.stop()


if __name__ == '__main__':
    main()
