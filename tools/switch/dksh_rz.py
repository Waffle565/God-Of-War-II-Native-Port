"""gow2-rz (docs/optimize-plan.md section 6): native round-toward-zero float arithmetic in a deko3d (uam) vertex stage.

The GPU mesh vertex stages compute the VU's arithmetic, which the CPU side runs in round toward zero + flush-to-zero.
GLSL has no rounding control, so the emulated stages round every operation toward zero by hand (gs_hw_backend.cpp
mz / az / rcpZ: ~10-20 instructions per float operation). Maxwell's FADD / FMUL / FFMA carry the rounding mode in the
instruction (RN / RM / RP / RZ) and uam (nouveau codegen) already sets .FTZ on every fp32 operation, so the native
form of a stage (`#define MESH_NATIVE_RZ 1`: plain `precise` operations) gets RZ by patching the compiled code:

- every FADD / FMUL / FFMA (register, constant-buffer and 19-bit immediate forms) is set to .RZ, except
- the operations that must stay round-to-nearest (the GS conversion's nearest mode, the Z quotient, the clip
  transform): the source writes each with one operand through the tag product `x * uRnOne` (rnT() in kVsMeshHead,
  uRnOne = 1.0, exact in any mode). A tag is an FMUL with the constant-buffer operand c[GSU][uRnOne]; its reader is the
  first float operation after it that reads the tag's destination register before any instruction writes that
  register again. Tags and readers stay RN. Every tag must have exactly one reader (else: error).
- The 32-bit-immediate forms (FADD32I / FMUL32I / FFMA32I) have no rounding field: one outside the tag / reader set is
  an error (the source must avoid such constants in RZ operations).

Maxwell encoding (64-bit words, every 4th a scheduling word; nouveau nv50_ir_emit_gm107.cpp, checked with nvdisasm):
FADD 0x5c58 / 0x4c58 / 0x3858, FMUL 0x5c68 / 0x4c68 / 0x3868 (rounding bits 39-40), FFMA 0x5980 / 0x4980 (c[] as B)
/ 0x5180 (c[] as C) / 0x3280 (rounding bits 51-52); RZ = 3. Registers: d 0-7, a 8-15, b 20-27 (register forms of
FADD / FMUL / FFMA), FFMA's register c (or b in the c[]-as-C form) 39-46; c[] operand: bank 34-38, word offset 20-33;
guard predicate 16-18 (7 = PT), negated 19.

usage: python -I tools/switch/dksh_rz.py <in.dksh> <out.dksh> <uRnOne byte offset in GSU> [--bank N] [--nvdisasm EXE]
As a module: patch(dksh_bytes, tag_offset, bank=2) -> (patched bytes, report dict); raises ValueError on a bad stage.
"""
import struct
import subprocess
import sys
import tempfile
import os

RZ = 3


def code_range(dksh):
    """(start, end) byte offsets of the instruction words in a DKSH (as dk_shaders.py pret_check)"""
    _, _, control, code_sz, prog_off, _ = struct.unpack_from('<6I', dksh, 0)
    ptype, entry = struct.unpack_from('<2I', dksh, prog_off)
    return control + (0x80 if ptype != 5 else entry), control + code_sz


def classify(w):
    """(op, form) of an fp32 FADD / FMUL / FFMA word, else None. form: r (register), c (c[] as B), cc (FFMA c[] as
    C), i (19-bit immediate), i32 (32-bit immediate: no rounding field)"""
    h = w >> 48
    if h & 0xfff8 == 0x5c58: return 'FADD', 'r'
    if h & 0xfff8 == 0x4c58: return 'FADD', 'c'
    if h & 0xfef8 == 0x3858: return 'FADD', 'i'
    if h & 0xfff8 == 0x5c68: return 'FMUL', 'r'
    if h & 0xfff8 == 0x4c68: return 'FMUL', 'c'
    if h & 0xfef8 == 0x3868: return 'FMUL', 'i'
    if h & 0xff80 == 0x5980: return 'FFMA', 'r'
    if h & 0xff80 == 0x4980: return 'FFMA', 'c'
    if h & 0xff80 == 0x5180: return 'FFMA', 'cc'
    if h & 0xfe80 == 0x3280: return 'FFMA', 'i'
    t = w >> 58
    if t == 0x2: return 'FADD', 'i32'      # FADD32I 0x08..
    if t == 0x3: return 'FFMA', 'i32'      # FFMA32I 0x0c..
    if (w >> 57) == 0xf: return 'FMUL', 'i32'  # FMUL32I 0x1e..
    return None


def reads(w, op, form):
    """registers an fp32 op reads"""
    regs = [(w >> 8) & 0xff]
    if form == 'r':
        regs.append((w >> 20) & 0xff)
    if op == 'FFMA' and form != 'i32':
        regs.append((w >> 39) & 0xff)
    return {r for r in regs if r != 0xff}


def guard(w):
    return (w >> 16) & 7, (w >> 19) & 1


def cbuf(w):
    return (w >> 34) & 0x1f, ((w >> 20) & 0x3fff) * 4


def patch(dksh, tag_offset, bank=2):
    start, end = code_range(dksh)
    n = (end - start) // 8
    words = list(struct.unpack_from(f'<{n}Q', dksh, start))
    ops = {i: classify(w) for i, w in enumerate(words) if i % 4}
    ops = {i: c for i, c in ops.items() if c}
    keep = set()  # tags and their readers (RN)
    tags = [i for i, (op, form) in ops.items() if op == 'FMUL' and form == 'c' and cbuf(words[i]) == (bank, tag_offset)]
    errors = []
    for t in tags:
        keep.add(t)
        reg, g = words[t] & 0xff, guard(words[t])
        reader = None
        for j in range(t + 1, n):
            if j % 4 == 0:
                continue
            w = words[j]
            c = ops.get(j)
            if c and reg in reads(w, *c):
                gj = guard(w)
                if g[0] != 7 and gj[0] == g[0] and gj[1] != g[1]:
                    continue  # the complementary side of a predicated select: reads the register's older value
                if gj != g:
                    errors.append(f'tag at 0x{t * 8:x}: reader 0x{j * 8:x} under another predicate')
                reader = j
                break
            if (w & 0xff) == reg:
                break  # written again (or an unknown instruction with that destination field): no reader
        if reader is None:
            errors.append(f'tag at 0x{t * 8:x} (R{reg}) has no reader')
        else:
            keep.add(reader)
    patched = rn32 = 0
    for i, (op, form) in ops.items():
        if i in keep:
            continue
        if form == 'i32':
            errors.append(f'{op}32I at 0x{i * 8:x}: no rounding field (avoid 32-bit constants in RZ operations)')
            continue
        shift = 51 if op == 'FFMA' else 39
        words[i] = (words[i] & ~(3 << shift)) | (RZ << shift)
        patched += 1
    if errors:
        raise ValueError('; '.join(errors[:8]) + (f' (+{len(errors) - 8} more)' if len(errors) > 8 else ''))
    out = bytearray(dksh)
    struct.pack_into(f'<{n}Q', out, start, *words)
    counts = {}
    for op, form in ops.values():
        counts[op] = counts.get(op, 0) + 1
    return bytes(out), {'instructions': n - (n + 3) // 4, 'float_ops': len(ops), 'rz': patched, 'tags': len(tags),
                        'rn': len(keep), 'by_op': counts}


def verify(before, after, nvdisasm):
    """nvdisasm both codes: every changed instruction = the same text with .RZ added after the opcode, nothing else"""
    texts = []
    with tempfile.TemporaryDirectory() as d:
        for k, blob in enumerate((before, after)):
            s, e = code_range(blob)
            p = os.path.join(d, f'{k}.bin')
            open(p, 'wb').write(blob[s:e])
            texts.append(subprocess.run([nvdisasm, '-b', 'SM53', p], capture_output=True, text=True, check=True).stdout)
    a = [ln.split(';')[0].strip() for ln in texts[0].splitlines() if '/*' in ln and ';' in ln]
    b = [ln.split(';')[0].strip() for ln in texts[1].splitlines() if '/*' in ln and ';' in ln]
    if len(a) != len(b):
        return f'instruction count differs ({len(a)} / {len(b)})'
    changed = 0
    for x, y in zip(a, b):
        if x == y:
            continue
        xs, ys = x.split(), y.split()
        k = next(i for i, t in enumerate(xs) if t.startswith('F'))
        if ys[:k] + ys[k + 1:] != xs[:k] + xs[k + 1:] or ys[k].replace('.RZ', '') != xs[k] or '.RZ' not in ys[k]:
            return f'unexpected change: {x} -> {y}'
        changed += 1
    return f'ok ({changed} instructions .RZ, the rest identical)'


def main(argv):
    if len(argv) < 4:
        sys.exit(__doc__)
    src, dst, off = argv[1], argv[2], int(argv[3], 0)
    bank = int(argv[argv.index('--bank') + 1]) if '--bank' in argv else 2
    data = open(src, 'rb').read()
    out, rep = patch(data, off, bank)
    open(dst, 'wb').write(out)
    print(f'{dst}: {rep}')
    if '--nvdisasm' in argv:
        print('verify:', verify(data, out, argv[argv.index('--nvdisasm') + 1]))


if __name__ == '__main__':
    main(sys.argv)
