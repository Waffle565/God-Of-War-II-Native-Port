"""gow2-comb4: PC check of the native 989snd grain 37 (ext gow2-comb4 6d5635c, runner FCBIN e.g. port/fullcheck/bin_fix2):
the fullcheck PEGA10 warp (base card, GOW_WARP=PEGA10, 124 s) with PS2X_IOP_NATIVE_STATS=1 (no IRX code, no stop), then
with the 989snd shadow (GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1: IRX code runs, every 0x4c / 0x68 call predicted
natively and compared). usage: python -u port/comb4/g37chk.py <tag> [ENV=VALUE ...]; runs in port/comb4/runs/<tag>."""
import os, sys
H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'port', 'fullcheck'))
import fullcheck as fc  # noqa: E402
fc.RUNS = os.path.join(H, 'runs')
os.chdir(ROOT)
tag, env = sys.argv[1], sys.argv[2:]
fc.port_run(tag, 124, fc.LOAD + ',' + fc.PLAY.replace('78:', '100:').replace('82:', '104:'), [112, 118],
            ['PS2X_IOP_NATIVE_STATS=1', 'GOW_WARP=PEGA10'] + env, fc.BASECARD)
print(tag, 'done', flush=True)
