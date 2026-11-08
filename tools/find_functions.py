"""Build a function-map CSV (PS2Recomp ghidra_output format) for the stripped GoW ELF.
Starts = functions already known to the recompiler (port/output file names)
       + JAL targets
       + the ELF entry point
       + port/extra_starts.txt (run-time missing targets no rule finds)
       + stack-frame prologues on a function boundary
       + J targets and data pointers (minus jump tables) that sit on a function boundary (right after `jr $ra`/`j` + delay slot,
         optionally followed by nop padding). Ends = next start (clamped to .text end).
usage: find_functions.py ELF OUTPUT_DIR CSV"""
import os, re, struct, sys

elf, outdir, csv = sys.argv[1:4]
d = open(elf, 'rb').read()
# Section bounds are read from the ELF section headers (GoW II SCUS_974.81: .text 0x100000-0x2D7724,
# .data 0x2D7780, .rodata 0x2E8F00-0x2FBDA8; GoW I SCUS_973.99 / SCES_531.33 work too).
_e = struct.unpack_from('<16sHHIIIIIHHHHHH', d, 0)
_ph = struct.unpack_from('<8I', d, _e[5])
FILE_BASE = _ph[2] - _ph[1]            # vaddr - file offset of the single PT_LOAD
_sh = [struct.unpack_from('<10I', d, _e[6] + i * 40) for i in range(_e[12])]
_so = _sh[_e[13]][4]
SEC = {d[_so + s[0]:d.index(bytes(1), _so + s[0])].decode(): s for s in _sh}
TEXT_START = SEC['.text'][3]; TEXT_END = TEXT_START + SEC['.text'][5]
DATA_RANGES = [(SEC[n][3], SEC[n][3] + SEC[n][5]) for n in ('.data', '.rodata')]
JR_RA, NOP = 0x03E00008, 0

def ends_function(w):
    return w == JR_RA or (w >> 26) == 2      # `jr $ra` or tail-call `j`

def word(addr):
    return struct.unpack_from('<I', d, addr - FILE_BASE)[0]

def dead(w):
    return w == NOP or ((w >> 16) == 0x27BD and not (w & 0x8000))  # nop / `addiu $sp, $sp, +N` left after a return

def on_boundary(addr):
    # Walk back over nop padding and dead `addiu $sp, $sp, +N` words the compiler left after a return (GoW II
    # 0x18A278 the GS interrupt handler, `jr $ra; swc1 ..; addiu $sp, 0xE0; nop`; 0x288468 a vtable `jr $ra` method
    # after two such leftovers); the word before the run, or a word in it, must be the delay slot of `jr $ra` / `j`.
    a = addr - 4
    while a >= TEXT_START and dead(word(a)) and a >= addr - 64:
        if a - 4 >= TEXT_START and ends_function(word(a - 4)):   # this word was the delay slot
            return True
        a -= 4
    return a - 4 >= TEXT_START and ends_function(word(a - 4))     # `a` is a non-nop delay slot

starts = set()
for name in (os.listdir(outdir) if os.path.isdir(outdir) else []):
    m = re.match(r'(?:sub|entry)_([0-9A-Fa-f]{8})', name)
    if m:
        starts.add(int(m.group(1), 16))
known = len(starts)

jal, jmp = set(), set()
for a in range(TEXT_START, TEXT_END, 4):
    w = word(a)
    op = w >> 26
    if op in (2, 3):
        t = ((a + 4) & 0xF0000000) | ((w & 0x03FFFFFF) << 2)
        if TEXT_START <= t < TEXT_END:
            (jal if op == 3 else jmp).add(t)
def is_text_ptr(w):
    return TEXT_START <= w < TEXT_END and w % 4 == 0

# Runs of >=3 adjacent text pointers spanning <4 KB are switch jump tables: their targets are case
# labels inside one function, not function starts.
ptrs = set()
for lo, hi in DATA_RANGES:
    run = []
    for a in range(lo, hi + 4, 4):
        w = word(a) if a < hi else 0
        if is_text_ptr(w):
            run.append(w)
            continue
        if not (len(run) >= 3 and max(run) - min(run) < 0x1000):
            ptrs.update(run)
        run = []

# Addresses materialized in code (lui rX, hi ; addiu/ori rY, rX, lo within 16 instructions), e.g. function
# pointers stored into tables at runtime.
built = set()
for a in range(TEXT_START, TEXT_END, 4):
    w = word(a)
    if w >> 26 != 0x0F:  # lui
        continue
    rt, hi = (w >> 16) & 31, (w & 0xFFFF) << 16
    # up to 16 instructions after the lui (GoW II 0x278364 / 0x27838C: a pointer-table initialiser interleaves ten
    # lui / addiu pairs, 0x28EFE0 built 10 instructions after its lui); a second lui to the same register ends the search
    for b in range(a + 4, min(a + 64, TEXT_END), 4):
        x = word(b)
        op, rs = x >> 26, (x >> 21) & 31
        if op == 0x0F and (x >> 16) & 31 == rt:
            break
        if rs == rt and op in (0x09, 0x0D):  # addiu / ori
            lo = x & 0xFFFF
            value = (hi + (lo - 0x10000 if op == 0x09 and lo & 0x8000 else lo)) & 0xFFFFFFFF
            if TEXT_START <= value < TEXT_END and value % 4 == 0:
                built.add(value)
            break

starts |= jal
starts.add(_e[4])  # the ELF entry (0x100008): the recompiler needs it as a function start for the bootstrap
def prologue(t):
    w = word(t)
    return (w >> 16) == 0x27BD and (w & 0x8000)  # addiu $sp, $sp, -N

# Every text pointer in .data/.rodata, including runs taken for switch tables above (vtables of small methods look the
# same); kept only when it points at a stack-frame prologue.
all_ptrs = set()
for lo, hi in DATA_RANGES:
    for a in range(lo, hi, 4):
        if is_text_ptr(word(a)):
            all_ptrs.add(word(a))

# J targets, data pointers and code-built addresses on a function boundary, or starting with a stack-frame prologue:
# a function whose previous one ends in a branch to a shared epilogue has no `jr $ra` right before it (GoW II
# 0x185748, called through a pointer built in code).
starts |= {t for t in jmp | ptrs | built if on_boundary(t) or prologue(t)}
starts |= {t for t in all_ptrs if prologue(t) or (word(t) == JR_RA and on_boundary(t))}
# Every stack-frame prologue right after a return is a function start, referenced or not: some are reached only through
# pointers computed at run time (GoW II 0x1C0618, 0x2A9000; a mid-function branch target never allocates a frame).
starts |= {a for a in range(TEXT_START, TEXT_END, 4) if prologue(a) and on_boundary(a)}

# GCC 2.x vtables: 8-byte entries {u16 delta, u16 index; pfn}, i.e. a small word before each text pointer. A run of 3+
# such pairs is a vtable and every pfn a function (GoW II 0x27F820, a `jr $ra; li $v0,1` method after a function
# ending in a branch to its epilogue); shorter runs only when the target looks like a function start.
def small(v):
    return v < 0x10000 or (v >> 16) == 0xFFFF

def vt_pair(a):
    return is_text_ptr(word(a)) and small(word(a - 4))

for lo, hi in DATA_RANGES:
    for a in range(lo + 4, hi, 4):
        if not vt_pair(a):
            continue
        run = 1 + sum(1 for k in (1, 2) if a - 8 * k >= lo + 4 and vt_pair(a - 8 * k)) \
                + sum(1 for k in (1, 2) if a + 8 * k < hi and vt_pair(a + 8 * k))
        t = word(a)
        if run >= 3 or on_boundary(t) or prologue(t) or word(t) == JR_RA:
            if run >= 2 or on_boundary(t):
                starts.add(t)
# Starts no rule finds, seen at run time as `[guest-branch:missing-target]` (one hex address per line, `#` comments):
# extra_starts.txt next to the CSV.
extra = os.path.join(os.path.dirname(os.path.abspath(csv)), 'extra_starts.txt')
if os.path.exists(extra):
    for line in open(extra):
        line = line.split('#')[0].strip()
        if line:
            starts.add(int(line, 16))
starts = sorted(s for s in starts if TEXT_START <= s < TEXT_END)

with open(csv, 'w') as f:
    f.write('name,start,end,size\n')
    for i, s in enumerate(starts):
        e = starts[i + 1] if i + 1 < len(starts) else TEXT_END
        f.write(f'sub_{s:08X},0x{s:08X},0x{e:08X},{e - s}\n')
print(f'known {known}, jal {len(jal)}, ptr-candidates {len(ptrs)}, code-built {len(built)}, total starts {len(starts)}')
