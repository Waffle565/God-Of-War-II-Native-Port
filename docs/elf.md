# ELF: SCUS_974.81 (God of War II, USA)

## Header and sections
- File 2,125,688 bytes. Entry 0x100008. One PT_LOAD, RWX (flags 7): vaddr 0x100000, file offset 0x1000
  (file offset = vaddr − 0xFF000), filesz 0x1FBDA8, memsz 0x27FE00 (ends 0x37FE00). 40 program headers, the
  other 39 are empty (same as GoW1).
- **No symbols** (no .symtab / .strtab).

| Section | Addr | Size | Flags |
|---|---|---|---|
| .text | 0x100000 | 0x1D7724 (1.84 MB) | AX |
| .data | 0x2D7780 | 0x11780 | **WAX** (executable, like GoW1: kernel patch blobs) |
| .rodata | 0x2E8F00 | 0x12EA8 | A |
| .sbss | 0x2FBE00 | 0 | |
| .bss | 0x2FBE00 | 0x836C8 (ends 0x37F4C8) | WA |
| .DVP.ovlytab / .DVP.ovlystrtab | – | 0x114 / 0x363 | |
| 23 × `.DVP.overlay.*` | – | VU microcode slots | zero-filled in the file |

The `.DVP.overlay.*` sections are **all zero bytes** (checked): the VU microcode is not in them, it is uploaded at
run time (VIF MPG), as in GoW1 where it was captured into `port/vu1_micro`.

## Libraries (version strings)
PsIIlibkernl 3000, libcdvd 3000, libdma 3000, libipu 3000, PsIIShlMpeg 1230, libpad2 3000, libdbc 3000,
libmc2 3010, libscf 3000, libgraph 3000; Sony 989snd (`989snd.c` RPC strings). Identical set and versions to GoW1.
IRX names referenced: sio2man, dbcman, sio2d, ds2u_d, mc2_d, libsd, 989nomid, **smpd.irx** (GoW1: smpd_iop.irx).
New strings vs GoW1: `**** ERROR: vrBlocksUsed == %d`, `iop::InitialisePlugin returned error %i`.

## Comparison with GoW1 USA (SCUS_973.99)
| | GoW1 USA | GoW II USA |
|---|---|---|
| file size | 1,911,580 | 2,125,688 |
| .text | 0x19BBA4 | 0x1D7724 (+15 %) |
| .data / .rodata | 0x15700 / 0x15D18 | 0x11780 / 0x12EA8 |
| .bss | 0x95128 | 0x836C8 |
| DVP overlays | 24 | 23 (same ids/sizes, one family rebuilt) |
| function starts, find_functions.py from scratch | 6287 | 6436 |

Code reuse measured by masked signatures (`tools/survey/allmatch.py`: lui/addiu/ori/load/store immediates and
j/jal targets masked, a function matches when its whole body matches exactly one place):
- SDK part (GoW1 ≥ 0x262000): 525 functions unique + 111 duplicated = ~84 % of the bytes found in GoW II.
- Game part: 986 functions unique + 509 duplicated, 2736 not found = ~17 % of the bytes. Same engine lineage,
  but recompiled with changed classes/offsets: no game address carries over.
- GoW1's 406 named recompiler bindings (`port/usa/recomp.toml` stubs + entry points): 359 found uniquely →
  `port/sdk_map.csv` (name, GoW1 address, GoW II address, exact/prefix/ambiguous/missing).

## Function map
`python -I tools/find_functions.py disc/SCUS_974.81 port/output port/functions.csv` (section bounds read from the
ELF). First run without generated code: 4443 JAL targets, 1870 data-pointer candidates, 528 code-built addresses,
**6436 starts**. Same caveats as GoW1 (functions reached only indirectly are found at run time as
`[guest-branch:missing-target]`).

## Survey scripts
`tools/survey/elfinfo.py` (headers, sections, strings), `ovl.py` (DVP overlays), `sigmatch.py` (named bindings →
GoW II), `allmatch.py` (whole-map reuse statistics). All read-only, no dependencies.
