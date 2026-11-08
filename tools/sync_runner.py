"""Same as tools/sync_runner.sh, in one process (the shell version spends minutes on 6500 cmp calls on Windows).
Copies changed port/output/*.cpp + port/overrides/*.cpp into the runner and port/output/*.h into ps2xRuntime/include,
then deletes runner .cpp files that are in neither (generated files of functions that no longer exist).
usage: python -I tools/sync_runner.py"""
import filecmp, glob, os, shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RUNNER = os.path.join(ROOT, 'ext', 'PS2Recomp', 'ps2xRuntime', 'src', 'runner')
INCLUDE = os.path.join(ROOT, 'ext', 'PS2Recomp', 'ps2xRuntime', 'include')
keep, copied = set(), 0
for src in glob.glob(os.path.join(ROOT, 'port', 'output', '*.cpp')) + glob.glob(os.path.join(ROOT, 'port', 'overrides', '*.cpp')):
    name = os.path.basename(src)
    keep.add(name)
    dst = os.path.join(RUNNER, name)
    if not os.path.exists(dst) or not filecmp.cmp(src, dst, shallow=False):
        shutil.copyfile(src, dst)
        copied += 1
for src in glob.glob(os.path.join(ROOT, 'port', 'output', '*.h')):
    dst = os.path.join(INCLUDE, os.path.basename(src))
    if not os.path.exists(dst) or not filecmp.cmp(src, dst, shallow=False):
        shutil.copyfile(src, dst)
        copied += 1
removed = 0
for path in glob.glob(os.path.join(RUNNER, '*.cpp')):
    if os.path.basename(path) not in keep:
        os.remove(path)
        removed += 1
print(f'runner: {len(os.listdir(RUNNER))} sources, {copied} copied, {removed} removed')
