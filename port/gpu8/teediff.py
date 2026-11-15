"""gow2-gpu8: same-frame pixel check of a GOW_GPU_MESH_TEE=1 GOW_GPU_MESH=1 run: per present p, gs_shot_<p>_mesh1.ppm
(the GPU mesh path) vs gs_shot_<p>_tee.ppm (the second renderer: the same stream, mesh batches on the CPU).
usage: python -I port/gpu8/teediff.py <run dir> <out dir>
Prints per frame: max |diff|, pixels differing at all / by more than 2 / 8 / 32 (of 255, any channel); writes
<out>/<p>_side.png = GPU mesh | CPU | |diff| x8 (and <p>_diffmask.png: white where any channel differs)."""
import glob, os, re, sys
import numpy as np
from PIL import Image

run, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
for m in sorted(glob.glob(os.path.join(run, 'gs_shot_*_mesh1.ppm')), key=lambda s: int(re.findall(r'_(\d+)_', s)[-1])):
    p = int(re.findall(r'gs_shot_(\d+)_mesh1', m)[0])
    t = os.path.join(run, 'gs_shot_%d_tee.ppm' % p)
    if not os.path.exists(t):
        print(p, 'no tee shot'); continue
    a = np.asarray(Image.open(m).convert('RGB')).astype(np.int16)[::-1]
    b = np.asarray(Image.open(t).convert('RGB')).astype(np.int16)[::-1]
    if a.shape != b.shape:
        print(p, 'size', a.shape, b.shape); continue
    d = np.abs(a - b).max(axis=2)
    n = d.size
    row = [d.max(), (d > 0).sum() / n * 100, (d > 2).sum() / n * 100, (d > 8).sum() / n * 100, (d > 32).sum() / n * 100]
    print('%6d max %3d  diff %.4f %%  >2 %.4f %%  >8 %.4f %%  >32 %.4f %%' % (p, *row))
    side = np.concatenate([a, b, np.repeat(np.minimum(d * 8, 255)[:, :, None], 3, axis=2)], axis=1).astype(np.uint8)
    Image.fromarray(side).save(os.path.join(out, '%d_side.png' % p))
    Image.fromarray(((d > 0) * 255).astype(np.uint8)).save(os.path.join(out, '%d_diffmask.png' % p))
