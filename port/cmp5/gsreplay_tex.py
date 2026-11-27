"""Replay a PCSX2 GS dump in the private PCSX2 copy with its per-draw dumps on (render target after every draw).
usage: python -I gsreplay.py <dump.gs> <out dir> [secs=25] [first draw=0] [count=800] [renderer=13 (SW) | 3 (D3D11)]
The ini is restored afterwards. PCSX2 is only an outside reference here (docs/pcsx2-compare.md)."""
import os, shutil, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "pcsx2cmp"))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "pcsx2cmp"))
import pcsx2drv as d

gs, out = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
secs = float(sys.argv[3]) if len(sys.argv) > 3 else 25
first = int(sys.argv[4]) if len(sys.argv) > 4 else 0
count = int(sys.argv[5]) if len(sys.argv) > 5 else 800
rend = sys.argv[6] if len(sys.argv) > 6 else '13'
os.makedirs(out, exist_ok=True)
ini = os.path.join(d.PCSX2, 'inis', 'PCSX2.ini')
bak = ini + '.replaybak'
shutil.copy(ini, bak)
try:
    s = open(ini).read()
    add = (f'DumpGSData = true\nSaveRT = true\nSaveFrame = true\nSaveTexture = true\nSaveDepth = true\nSaveAlpha = true\n'
           f'SaveInfo = true\nSaveN = {first}\nSaveL = {count}\nHWDumpDirectory = {out}\nSWDumpDirectory = {out}\n'
           f'Renderer = {rend}\nupscale_multiplier = 1\n')
    lines = [l for l in s.split('\n') if not l.split('=')[0].strip() in ('Renderer', 'upscale_multiplier')]
    s = '\n'.join(lines).replace('[EmuCore/GS]\n', '[EmuCore/GS]\n' + add, 1)
    open(ini, 'w').write(s)
    p = d.Pcsx2()
    p.start(iso=gs)
    end = time.time() + secs
    while time.time() < end:
        time.sleep(0.5)
        p.minimize()
    p.stop()
finally:
    shutil.copy(bak, ini)
    os.remove(bak)
print(len(os.listdir(out)), 'files in', out)
