# gpu-spr2: write the mesh stage texts of family <fam> (plain and MESH_STORE) for ext revision <rev> ('' = worktree)
import subprocess, sys, os
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', '..', 'tools', 'switch'))
import dk_shaders as d
ext, rev, fam, out = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
def src(rel):
    if not rev:
        return open(os.path.join(ext, rel), encoding='utf-8', newline='').read()
    return subprocess.run(['git', '-C', ext, 'show', f'{rev}:{rel}'], capture_output=True, check=True).stdout.decode()
import tempfile
k = {}
for rel in ('ps2xRuntime/src/lib/gs/gpu/gs_hw_backend.cpp', 'ps2xRuntime/src/lib/gs/gs_mesh_kinds.cpp'):
    with tempfile.NamedTemporaryFile('w', delete=False, suffix='.cpp', encoding='utf-8', newline='') as f:
        f.write(src(rel)); n = f.name
    k.update(d.raw_strings(n)); os.unlink(n)
t = k['kVsMeshHead'] + k['kVsMeshKindsSource'] + k['kVsMeshMain']
for name, x in (('plain', d.mesh_family_text(t, fam)), ('store', d.mesh_store_text(t, fam))):
    x = x[x.index('\n') + 1:]  # drop #version for cpp
    open(f'{out}_{name}.glsl', 'w', newline='\n').write(x.replace('\r\n', '\n'))
