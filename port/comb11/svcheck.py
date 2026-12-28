"""perf-comb11: save / load x3 check of a console_hw_walk.sh "1b 2 1b 2 1b 2" run dir.

For each cycle k: the last data01.bin write fnv in run1b[_k] must equal the first data01.bin read fnv in run2[_k],
run2[_k] must reach game state 9 -> 11 (LOADCHK), and the save must have passed state 20 (save done).
usage: python -I svcheck.py <run dir>; prints one row per cycle and SVCHECK ok / SVCHECK FAIL.
"""
import re
import sys
from pathlib import Path

WRITE_RE = re.compile(r"write '/BASCUS-97481GOWII/data01\.bin' .*fnv=([0-9a-f]{16})")
READ_RE = re.compile(r"read '/BASCUS-97481GOWII/data01\.bin' .*fnv=([0-9a-f]{16})")
STATE_RE = re.compile(r"game state (\d+) -> (\d+)")
TEMP_RE = re.compile(r"soc ([0-9.]+) C pcb ([0-9.]+) C")
CYCLES = 3


def log_text(run_dir: Path) -> str:
    path = run_dir / "log.txt"
    if not path.is_file():
        return ""
    return path.read_text(encoding="latin-1", errors="replace")


def cycle_dir(root: Path, name: str, k: int) -> Path:
    return root / (name if k == 1 else f"{name}_{k}")


def max_temps(text: str) -> tuple:
    pairs = [(float(a), float(b)) for a, b in TEMP_RE.findall(text)]
    if not pairs:
        return (None, None)
    return (max(p[0] for p in pairs), max(p[1] for p in pairs))


def check_cycle(root: Path, k: int, save_name: str) -> bool:
    save_log = log_text(cycle_dir(root, save_name, k))
    load_log = log_text(cycle_dir(root, "run2", k))
    writes = WRITE_RE.findall(save_log)
    reads = READ_RE.findall(load_log)
    states = [b for _, b in STATE_RE.findall(save_log)]
    saved = "20" in states
    loaded = "game state 9 -> 11" in load_log
    written = writes[-1] if writes else "none"
    read = reads[0] if reads else "none"
    temps = [max_temps(save_log), max_temps(load_log)]
    ok = saved and loaded and written != "none" and written == read
    print(f"cycle {k}: saved(state 20)={saved} write={written} load 9->11={loaded} read={read} "
          f"max soc/pcb save={temps[0]} load={temps[1]} -> {'ok' if ok else 'FAIL'}")
    return ok


def main() -> int:
    if len(sys.argv) not in (2, 3):
        print("usage: svcheck.py <run dir> [save phase dir, default run1b]")
        return 2
    root = Path(sys.argv[1])
    save_name = sys.argv[2] if len(sys.argv) == 3 else "run1b"
    results = [check_cycle(root, k, save_name) for k in range(1, CYCLES + 1)]
    print("SVCHECK ok" if all(results) else "SVCHECK FAIL")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
