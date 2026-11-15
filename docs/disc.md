# Disc

## Images on this PC (searched 2026-11-08: C:\Users\lovas incl. the GoW1 repo, D:, Z:)
| Image | Where | Size | Notes |
|---|---|---|---|
| God of War II (USA).iso | `D:\Claude Archive\GoW-Archive\gamedata\ref\gow2\` (+ `files\SCUS_974.81`) | 8,533,671,936 | **used**; copied to `iso/` here |
| God of War II (USA).zip | `D:\Claude Archive\GoW-Archive\gamedata\` | 6.8 GB | the user's original archive of the same ISO |
| God of War II - The Colossus Battle (USA) (Demo).iso | `D:\...\gamedata\ref\gow2demo\` (+ `files\SCUS_974.82`) | 1,917,648,896 | demo, not copied |

| God of War II (Europe, Australia) (En,Fr,De,Es,It,Ru).iso | `iso/` here (from the user's zip, 2026-11-13) | 8,383,463,424 | **European disc**, texts only (docs/texts.md "European languages"); files in `disc_eu/` |
| God of War II (Europe Australia) (EnFrDeEsItRu).zip | `D:\Claude Archive\GoW-Archive\gamedata\gow2-regions\` | 6.5 GB | the user's archive of that ISO |

The European image came from the user on 2026-11-13 (until then only the USA disc was on this PC). No Japanese image.
The D: copies stay where they are (archive); `iso/` is a copy, verified by size and SHA1
(`port/iso_sha1.txt`; local SHA1 1dcb9adde645d06bb2b4747070664bfdd51bb287).

## SCES-54206 (Europe, Australia; En Fr De Es It Ru)
Extracted 2026-11-13 from the zip: the ISO's CRC32 e685fce4 matches the zip entry, size 8,383,463,424, SHA1
26d7bdfb655420cda13a74a6138e3201c7cac536. `python -I tools/iso_extract.py "iso/God of War II (Europe, Australia)
(En,Fr,De,Es,It,Ru).iso" disc_eu --layout` (gitignored): 16 files, 4,093,488 sectors, layer 1 at 2,080,896.
`SYSTEM.CNF`: `BOOT2 = cdrom0:\SCES_542.06;1`, `VER = 1.00`, `VMODE = PAL`.

Only its data is used (the USA executable stays the game): GODOFWAR.TOC (same format, 1744 files instead of 913) has
- per language: R_PLOC<L>.WAD (message table + its own HUD and font), R_SHELL<L>.WAD (menu shell, own font), with
  L = U (UK English), F, G, I, S, R; R_PERME.WAD = the language-free part of the USA R_PERMA; R_LANGSELECT.WAD (the
  boot language menu);
- voices: every USA `<name>.VAG` plus `<name>.VA1` .. `.VA5` (dubbed speech, five languages) and other PSS / PSW
  movie files (six sound tracks per speaking PSS; details and how the port uses them: [lang-audio.md](lang-audio.md));
  the level WADs differ in size from the USA ones (a later build), not used.

## SCUS-97481 (USA)
`SYSTEM.CNF`: `BOOT2 = cdrom0:\SCUS_974.81;1`, `VER = 1.01`, `VMODE = NTSC`.
Dual-layer DVD like GoW1: 4,166,832 sectors, layer 1 extents relative to **2,083,872**.

| LSN | Size (bytes) | File |
|---|---|---|
| 281 | 57 | SYSTEM.CNF |
| 282 | 2,125,688 | SCUS_974.81 (main ELF, docs/elf.md) |
| 1320 | 278,305 | IOPRP300.IMG |
| 1456–1628 | | SIO2MAN, SMPD, 989NOMID, DBCMAN, DS1O_S1, DS2U_D, LIBSD, MC2_D, MC2_S1, SIO2D .IRX |
| 1634 | 39,000 | GODOFWAR.TOC |
| 1654 | 4,264,382,464 | PART1.PAK (layer 0) |
| 2,084,139 | 4,265,340,928 | PART2.PAK (layer 1) |

## IRX modules vs GoW1 USA (`disc-usa/` of the GoW1 repo), byte compare
- **Identical**: IOPRP300.IMG, SIO2MAN, SIO2D, DBCMAN, DS1O_S1, DS2U_D, MC2_D, MC2_S1.
- **Different**: 989NOMID.IRX (178,984 vs 178,884), LIBSD.IRX (30,085 vs 28,573), SMPD.IRX (52,140; GoW1
  SMPD_IOP.IRX 47,948). The GoW1 native IOP code generated from these three (`ps2xIOP/src/native/iopn_*`) cannot be
  reused as is; the HLE / native LIBSD boundary and the SMPD protocol must be rechecked.

## GODOFWAR.TOC (format changed from GoW1; first look, **unverified** beyond the checks below)
- u32 count (913), then 913 records of 36 bytes: `name[24]`, u32 size, u32 copies, u32 first index; then a u32
  table of 1532 words (sum of all `copies`, indices check out exactly: last record index 1531 + 1 = 1532).
- Files are stored up to 18 times (copies: 677 × 1, 99 × 2, 74 × 4, ...), each copy one table word. The table
  word's unit is not settled: values reach 10,476,687, more than the sectors of one PAK; 512-byte units over
  PART1 + PART2 would fit. Check against the SMPD reads at run time.
- Extensions: 343 VPK, 293 WAD, 194 VAG, 43 PSS, 39 PSW, 1 TXT. (GoW1: 24-byte records, name[12].)
- So GoW1's TOC/WAD tools (`gow_*.py`, `levels.py`, `movies.py`) need adapting before use.

## Extraction
`python -I tools/iso_extract.py "iso/God of War II (USA).iso" disc --layout` (the GoW1 tool, unchanged) extracts all
16 files and writes `disc/.disc_layout` (sectors 4166832, layer1 2083872) and `disc/.disc_meta` (88 sectors). The
runtime's `DiscSource` serves these at their original LSNs (see GoW1 docs/disc.md). The extracted ELF is
byte-identical to the archived `files/SCUS_974.81`.
