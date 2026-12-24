# Native rewrite of the remaining EE game functions: inventory, lots, workflow (agent gow2-inv, 2026-12-24)

Plan only: nothing here is built or measured by gow2-inv. How a native EE function is written, registered and checked
today: [ee-native.md](ee-native.md) (rules, `GOW_EE_NATIVE` 0 / 1 / 2, the dry-run check mode). Profile background:
[profile.md](profile.md) s. 15, [optimize-plan.md](optimize-plan.md) s. 1d.

## 0. Summary
- 6585 EE functions in the recompiled game; **124 already run as native host code** on the Switch default, **6461 left**
  (section 1).
- The time sits in few functions: in fights the remaining recompiled code is 9.19 ms/f on GameThread; **190 functions
  (>= ~0.01 ms/f each) hold 7.40 ms/f (80.5 %)**, 849 more sampled ones 1.79 ms/f, and 5422 were never sampled in the
  fight (section 2).
- 1 infrastructure lot (L00), 18 hot lots (L01-L18, the 190 functions), 12 tail lots (T01-T12, the other 6271),
  one integration step (INT). Every lot owns exactly one new file `port/eenat/lots/<lot>.inc`; no two lots share a
  source file (section 3).
- Checks are CPU-only offline replays of captured real inputs (no GPU, no game run per lot); one capture run and the
  in-game check of the integration need the PC GPU (pc_lock) (sections 3-4).
- First milestone M1 = L01 + L02 + L03 + L08: 3.21 ms/f of recompiled code (35 %). Expected effect: GameThread busy
  time, **not fps** in today's fights (the GS worker is the frame limit) (section 6).

## 1. Counts (how counted)
| set | functions | source |
|---|---|---|
| EE functions in the recompiled game | **6585** | `port/functions.csv` (6585 rows) = `port/output/sub_*.cpp` (6585 files) = distinct `sub_*` targets in `port/output/register_functions.cpp` (6585; table of 482 755 slots, 0x100008-0x2D7714) |
| runtime stubs (generated body = one `ps2_stubs::` call) | 75 | `port/recomp.toml` `stubs = [...]` (libmpeg / libipu / libgraph / libdma / libcdvd / SIF / kernel / tty / deci2, `memclr`, `memcmp`, `strrchr`, `__divdi3`, `write`); `entry_points` (~300) stay guest code and are not counted |
| `gow2_overrides.cpp` entry replacements (default config) | 35 | `runtime.replaceFunction` calls whose address is a function start (38 functions; minus 0x126148 / 0x14D000 / 0x14E380, wrapped only with `GOW_DL_DIAG`): pad2 / vib (9), timers / DelayThread / module load / CD dual-info (5), DMA send / mode / VIF boot set-up / GS handlers / FINISH (7), the engine's scratchpad copies (7), movie display / IPU / end test (5), the vid VSync / DMA waits 0x186D38 / 0x186E08 (2: copies of the generated code with the host-side countdown skip) |
| native libmc2 (`NativeMc2.cpp`) | 11 | `ps2_native_mc2::install` (0x2B81F0 ... 0x2B8F80), [saves.md](saves.md) |
| hand-written EE natives (`port/ee1/gow2_ee_native.cpp`) | 3 | 0x27CB48, 0x27CC00 (exact rewrites, check mode 0 mismatches on the console), 0x18ADD0 (generated code + countdown skip) |
| **native, total** | **124** | no overlaps between the four lists (checked by address) |
| **left (recompiled guest code)** | **6461** | of these 6327 run as register-locals + direct-call generated code on the Switch (`port/ee2/gen_rl3.sh`); that is still recompiled code, not counted as native |

"Verified": the stubs and overrides are the shipped default since comb8 / comb10 (fullcheck, native-audit.md oracles
`GOW_DIRECT_*=0`, `GOW_NATIVE_MC2=0`); the two exact EE natives passed `GOW_EE_NATIVE=2` (473 533 calls, 0 mismatches,
update_ee2b). The PC build has the stubs / overrides / libmc2 but **not** gow2_ee_native.cpp: `port/comb10/pcbuild.sh`
copies only gow2_overrides.cpp into the runner, and the PC runner's 6585 sub_*.cpp are the plain generated code
(no register locals, no direct calls). L00 adds the native file to the PC build.

## 2. Ranking by Switch cost
Sources, in this order; each function's tag says which one ranked it:
- **F** = console GameThread PC samples of update_comb3 (`port/opt/p1/run1x/pcs_GameThread.txt.gz`, 2026-12-22,
  handheld, EMC 1600 / GPU 460.8 / CPU 1785, fight t 105-330 s, 211 067 samples, 10 058 frames; symbols
  `D:\Claude Archive\GoW-Archive\gow2\port\mile\syms_update_comb3.txt.gz`), `tools/switch/eeprof.py ... 105000 330000
  --frames 10058`, self ms/f. The newest GameThread samples in the repo; the generated code is unchanged since
  update_ee2b (comb3 ... comb10 all build on inputs-ee2), so the ranking holds for comb10. Recompiled code 9.19 ms/f,
  1044 sampled functions.
- **P** = the same file, pre-fight window t 0-105 s (everything the run did before the fight window; sample counts, no frame count):
  141 more functions not sampled in the fight (top: 0x192D20 / 0x190A08 / 0x191C48 movie, 0x25A1F0, 0x2A9418).
- **S** = static only (never sampled): guest instruction count from the generated files' instruction comments.
- Older lists for cross-checks: `port/ee2/check_fns.csv` (300 functions, an ee1/ee2-era fight), `port/ee2/ab_s3.txt`.

Cumulative (F): top 10 = 25.4 %, top 40 = 47.6 %, top 100 = 67.3 %, top 200 = 81.5 %, top 500 = 95.6 % of the 9.19
ms/f; 184 functions >= 0.01 ms/f, 96 >= 0.02, 38 >= 0.05. Top 12 (F, ms/f): 0x170DB8 0.758, 0x1759C0 0.301, 0x112380
0.229, 0x143F28 0.188, 0x1034C8 0.180, 0x166D50 0.163, 0x179C50 0.136, 0x173B28 0.136, 0x179E08 0.131, 0x165960 0.114,
0x146818 0.107, 0x228F90 0.100 (the native 0x27CB48 / 0x27CC00 are 0.237 / 0.131 under their native names).

What a hand rewrite can win: the one exact rewrite measured, 0x27CB48, costs 0.237 ms/f (comb3) against 0.250 for the
plain generated function in update_ee2a's baseline (port/ee2/ab_s3.txt; different runs): small, because most of the
time is the game's own RAM loads (34.6 % of the samples, profile.md s. 15), which an exact rewrite keeps. Register
locals already took 15-30 %. Expect more only where the register-locals code spills (VU0-heavy functions with ~20+
live registers: 0x170DB8 has 8 239 host stack accesses) and in the functions register locals made slower (0x1034C8,
0x179C50, 0x18B010, 0x16B1D8, 0x13C010, 0x144E48, 0x103C30: `register_locals_skip`, now plain on the Switch).

## 3. Lots
Rules that make lots independent:
- each guest function belongs to exactly one lot (checked by script: no address twice, no native one);
- a lot's native code lives only in `port/eenat/lots/<lot>.inc` (lower case, e.g. `l01.inc`); its notes go in that
  file's header comment, its state in the progress table (section 5, own row only);
- a native function calls other guest functions only through the dispatcher (`dispatchGuestBranch` /
  `dispatchDirectCall`, as the generated code does), never another lot's native C++ directly; so there is no build
  dependency between lots, only the soft "calls into" list below (it matters only for the phase-2 idea in section 6);
- everything shared is written once by L00 and then only generated: the aggregator `eenat_all.inc` (from the
  directory listing, not in git), the dry environment, the harness.

### L00: infrastructure (first, one agent, everything else waits for it)
Owns: `port/eenat/` (except `lots/`), `tools/eenat/`, `port/hw/build_lock.sh`, the one edit of
`port/ee1/gow2_ee_native.cpp`, ext branch `gow2-eenat` if a runtime change is needed (expected: none, or MSVC fixes).
1. Lot file contract: per function `static void nat_<ADDR>(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)`
   following ee-native.md's rules; a registration table {entry, resume PCs (the `case 0x...: goto label_` list before
   `ctx->pc = <entry>`), native, name}; `kDefaultOn = false`. Env: `GOW_EENAT_<LOT>=1` turns the lot on (default from
   kDefaultOn), `GOW_EENAT_OFF=<addr,...>` drops single functions (bisecting), `GOW_EE_NATIVE=0` drops everything,
   `=2` checks every enabled native function on dry runs against its plain generated function (`[ee-native] <fn>
   calls= checked= mismatches= skipped=`).
2. `port/eenat/gen_all.py <out dir>`: writes `eenat_all.inc` (each `lots/*.inc` in gow2_ee_native.cpp's three sections
   REAL / DRY / GLUE, as `ee1xf_all.inc` is today, plus `eenat::applyLots(runtime)` called from `ee1::applyEe1`) and
   copies the plain generated file of every lot function from `port/output/` as `eeplain_<fn>.inc` (the oracle; on the
   Switch the runner holds the register-locals form, so the oracle cannot be the runner file).
3. Dry environment: move `ee1::DryRuntime` / overlay / records into `port/eenat/dry.h` (included by gow2_ee_native.cpp
   and the harness); add a scratchpad overlay so 0x103C30 (L07) and 0x10D2E8 (L17) stop being "skipped".
4. Capture: `GOW_EENAT_CAPTURE=<file>` (+ `_N=200` entries per function): on a fresh entry of any lot function the
   plain function runs dry once and the entry context plus every byte it read (RAM / scratchpad, address + value) is
   appended to the file. Size cap 2 GB; files in `port/eenat/cap/` (gitignored).
5. Harness `tools/eenat/replay.cpp`, one binary per lot (`port/eenat/harness.sh <lot>`): every captured entry of the
   lot's functions through plain-dry and native-dry, compared as check mode does (write sequence, call records,
   checkpoint cycles, final R5900Context); a native read of a byte outside the capture is reported as `uncovered`
   (not a pass). `--fuzz N` for leaves: random context and random RAM pages. CPU only, no window, no GPU.
6. PC exe: `port/eenat/pcbuild.sh` = port/comb10/pcbuild.sh's flags (`-O2 -Ob1 -DNDEBUG`, no /Zi /debug, -m:1) on ext
   worktree `ext/PS2Recomp-eenat` (seeded from ext/PS2Recomp-comb10's out/build like port/trim/seed.sh), appends
   `#include "gow2_ee_native.inc"` to the runner's overrides copy as port/ee2/build_sw.sh does, copies the lot files /
   aggregator / eeplain files; under build_lock. MSVC has never compiled gow2_ee_native.cpp (unverified, fix here).
7. `port/hw/build_lock.sh` (section 4.4), Switch recipe `port/eenat/build_sw.sh` (coordinator only; port/comb10/
   build_bg.sh overlays + inputs-ee2 + the lot files), and a 2-function pilot (0x2813A8 4 instr, 0x13BEF8 21 instr,
   lent from L01 and handed back) proving fuzz, capture and replay end to end.
Then **C0** (capture run, coordinator's go, one pc_lock slot, GPU): one PC run with `GOW_EENAT_CAPTURE` over the
fight route (RHOD50 arena / BOG80 / tee:SPIR40 items of port/fullcheck), menu, a movie and gameplay. Lots can write and
fuzz code before C0; replay needs it.

### Hot lots (all functions tagged F)
| lot | what | fns | F ms/f | guest instr | leaves | difficulty | calls into (soft) |
|---|---|---|---|---|---|---|---|
| L01 | most-called shared helpers (VU0 / FPU math, small utilities) | 29 | **1.044** | 2489 | 11 | medium | L03 |
| L02 | wip | eenat-L02 (branch eenat/L02, hand-off s. 6b) | 3/3 written, in table; C0 replay 0 mismatches: 0x170460 207, 0x1706E0 364 + 1612 resumes (replay-ok), 0x170DB8 311 but early exits only (body not captured: DryLog limits, needs L00 re-capture) |
| L03 | wip | eenat-L03 | 15/18 written on eenat/L03 34d4998 (unchecked, not compiled: no harness yet); next: harness fuzz l03; 0x178180 / 0x173B28 / 0x1759C0 blocked: break 0,7 needs an env member (asked L00); hand-off port/eenat/lots/L03.md |
| L08 | 0x165960-0x1680A0 group | 10 | **0.602** | 1992 | 2 | medium | L01, L04 |
| L10 | 0x144198-0x149938 group (VU0) | 12 | **0.491** | 2917 | 1 | medium | L01 |
| L07 | replay-ok | eenat-L07 | 8/8 in l07.inc (branch eenat/L07 caaeac9): C0 replay PASS, 0 mismatches / 0 uncovered (3657 entries, 140k resume runs); next: INT (in-game GOW_EE_NATIVE=2 with GOW_EENAT_L07=1) |
| L04 | collision leaves 0x179C50 / 0x179E08 + 0x176-0x17D | 9 | 0.416 | 1811 | 5 | medium | L01 |
| L18 | 0x1175F0-0x140FF8 group | 14 | 0.408 | 4112 | 1 | high | L01 |
| L16 | engine core 0x277200-0x2A81C8 + the 9-indirect-call family (0x11EF90 / 0x27EFD0 / 0x2819B8 / 0x283510) | 12 | 0.326 | 1550 | 3 | medium | L01 |
| L09 | 0x169820-0x16EDB8 group | 9 | 0.314 | 3307 | 2 | high | L01, L11 |
| L05 | 0x112380 (FPU-heavy) + its FPU callees | 3 | 0.289 | 4800 | 2 | very high | - |
| L13 | 0x228F90 + 0x21B-0x22B | 11 | 0.260 | 6001 | 0 | very high | L01, L14, L15 |
| L17 | 0x100C20-0x1113E0 group | 10 | 0.231 | 2219 | 0 | medium | L01, L18 |
| L11 | 0x153668-0x157A18 group | 6 | 0.230 | 2657 | 1 | medium | L01, L03 |
| L14 | 0x247968-0x24F6C0 group | 10 | 0.227 | 4747 | 0 | high | L01 |
| L15 | 0x1BA3B0-0x23F820 group | 12 | 0.222 | 6814 | 0 | very high | L01, L14, L17, L18 |
| L12 | 0x14F358 / 0x15F0D8-0x160CD0 group | 7 | 0.198 | 1607 | 0 | medium | L01, L04 |
| L06 | FPU routines 0x296-0x2A4 | 7 | 0.138 | 2359 | 2 | medium | L01, L05, L18 |
| | **sum** | **190** | **7.395** | 57 834 | | | |

Difficulty: very high = one function >= 2000 guest instructions or >= 5000 in the lot; high >= 1000 / >= 3000; medium
>= 1500 in the lot; resume PCs (every call site and checkpoint resume is an entry the native must accept) add to it:
0x228F90 157, 0x24E210 432 (a jump table), 0x112380 84, 0x170DB8 58. Near-identical bodies (one template each, same
lot): 0x2A4468 / 0x2A2E48 / 0x2A3D18, 0x296280 / 0x299310, 0x29AD98 / 0x29B300 (L06); 0x144E48 / 0x144858, 0x144198 /
0x1445E0 (L10); 0x11EF90 / 0x27EFD0 / 0x2819B8 / 0x283510 (L16). Names: no symbols; none of the 190 is in
`port/sdk_map.csv`. 0x126148 (L18) is also wrapped by `GOW_DL_DIAG` (keep the wrapper working).

Check method, every hot lot: (1) `--fuzz` for the leaves, (2) replay on C0's capture: 0 mismatches and every function
replayed >= 50 times (else name the uncovered paths), (3) at INT the in-game PC check `GOW_EE_NATIVE=2` with the lot on,
(4) the console check of the integration package (coordinator). Lots with scratchpad accesses (L07, L17) need L00
item 3.

Function lists (address, F ms/f, guest instructions, VU0 / FPU / MMI ops, direct + indirect call sites, resume PCs):
- **L01** `143F28` 0.188, 156 i, 112/0/4, 1+0 c, 2 r; `145458` 0.094, 150, 48/0/26, 1+0, 2; `13C010` 0.064, 254, 136/0/18, 1+0, 3 (125 direct callers); `18B010` 0.059, 51, 14/25/1, leaf; `183330` 0.057, 83, 0/0/6, 6+0, 7; `143D48` 0.055, 120, 32/0/15, 2+0, 3 (76 callers); `1810F8` 0.053, 38, 10/0/0, leaf; `11F608` 0.052, 145, 20/17/31, 2+1, 5 (54 callers); `13BEF8` 0.049, 21, leaf; `181190` 0.044, 61, 11/0/9, 1+0, 2; `13C408` 0.041, 34, 0/8/0, leaf (65 callers); `174D10` 0.035, 25, 4+0, 5; `10AB90` 0.031, 108, 32/17/21, leaf; `18C950` 0.029, 134, 75/4/15, leaf; `14C610` 0.022, 18, 1+0, 1; `13AAD8` 0.016, 132, 88/20/8, leaf; `11F508` 0.015, 63, 3+0, 3; `14EE38` 0.014, 202, 4+0, 6; `18B200` 0.014, 52, 0/28/0, leaf; `18DE98` 0.013, 53, 4+0, 6; `13BD80` 0.013, 64, 36/0/12, 1+0, 1; `181288` 0.012, 88, leaf; `18B148` 0.012, 43, 3+0, 3; `14F228` 0.011, 42, 1+0, 1; `18B0E0` 0.010, 14, 1+0, 1; `18B4B8` 0.010, 168, 80/32/3, leaf; `18B768` 0.010, 85, 4+0, 4; `1335F8` 0.010, 81, 5+0, 5; `2813A8` 0.010, 4, leaf.
- **L02** `170DB8` 0.758, 2386 i, 592/126/99, 23+2 c, 58 r; `1706E0` 0.025, 397, 72/56/32, 8+0, 11; `170460` 0.011, 158, 81/35/1, leaf.
- **L03** `1759C0` 0.301, 732, 10/17/33, 10+0, 18; `173B28` 0.136, 480, 0/0/20, 11+0, 16; `15B138` 0.060, 20, 1+0, 1; `174BF0` 0.049, 42, 4+0, 4; `15AFD0` 0.035, 48, 4+0, 4; `178180` 0.027, 404, 0/36/29, 15+0, 19; `15B190` 0.021, 14, 1+0, 1; `15B1C8` 0.019, 39, 2+0, 2; `173A98` 0.015, 32, leaf; `1757A0` 0.015, 32, leaf; `1789A8` 0.014, 84, leaf; `162028` 0.013, 81, 12/18/11, leaf; `174E68` 0.013, 189, leaf; `15DD28` 0.012, 122, 2+0, 6; `15E0B0` 0.011, 24, leaf; `15E020` 0.010, 24, leaf; `15CB48` 0.010, 17, leaf; `15ABF0` 0.010, 98, 5+0, 7.
- **L04** `179C50` 0.136, 106, 51/28/0, leaf (segment vs triangle); `179E08` 0.131, 294, 0/77/37, 2+1, 7; `1770F8` 0.040, 63, 0/46/0, leaf; `17DE20` 0.026, 570, 15/70/18, 17+0, 21; `1777E8` 0.023, 310, 189/8/28, 8+0, 8; `179948` 0.020, 194, 26/0/28, leaf; `177210` 0.018, 140, 15/65/21, 1+0, 1; `176FE8` 0.011, 68, 0/37/20, leaf; `1776B8` 0.011, 66, 6/30/15, leaf.
- **L05** `112380` 0.229, 4372, 0/1257/43, 12+0, 84; `272B28` 0.034, 175, 0/52/2, leaf; `272730` 0.027, 253, 0/79/2, leaf.
- **L06** `2A4468` 0.028, 381, 0/117/18, 4+0, 9; `296280` 0.021, 438, 0/50/22, 35+3, 43; `29B300` 0.021, 185, 0/56/2, leaf; `2A2E48` 0.019, 381, 4+0, 9; `2A3D18` 0.019, 381, 4+0, 9; `299310` 0.015, 438, 35+3, 43; `29AD98` 0.014, 155, 0/44/1, leaf.
- **L07** `1034C8` 0.180, 291, 103/92/2, leaf; `104580` 0.083, 1256, 380/246/19, leaf; `103C30` 0.070, 579, 170/156/18, 3+0, 7 (scratchpad); `1030E8` 0.028, 193, 52/17/37, leaf; `103968` 0.027, 178, 22/0/23, 2+0, 4; `1024A0` 0.019, 189, 68/4/44, 3+0, 5; `102798` 0.013, 157, 14/32/13, 3+0, 7; `102E00` 0.012, 186, 27/42/47, 2+0, 4.
- **L08** `166D50` 0.163, 189, 2/11/19, 3+0, 5; `165960` 0.114, 464, 109/33/55, 11+0, 12; `1660A0` 0.082, 328, 18/76/34, 4+0, 6; `167960` 0.070, 272, 30/72/32, 1+0, 2; `1658F0` 0.040, 25, leaf; `166AE8` 0.037, 153, 0/32/19, 2+0, 5; `1665D0` 0.033, 325, 17/51/32, 3+0, 5; `167DA8` 0.032, 170, 31/8/29, 6+0, 8; `1680A0` 0.019, 46, 2+1, 4; `168050` 0.011, 20, leaf.
- **L09** `16A578` 0.066, 790, 106/72/42, 8+8, 24; `16C3E8` 0.066, 1184, 165/76/128, 38+0, 43; `16B1D8` 0.059, 360, 47/49/35, 6+0, 7; `1379C8` 0.043, 78, 38/14/2, leaf; `16EDB8` 0.022, 570, 0/0/18, 26+18, 44; `169820` 0.019, 35, leaf; `16E2E8` 0.018, 117, 4+1, 7; `16A268` 0.010, 111, 3+0, 4; `16E4C0` 0.010, 62, 2+0, 3.
- **L10** `146818` 0.107, 609, 91/75/19, 2+1, 11; `144E48` 0.078, 386, 116/6/45, 1+0, 6; `147708` 0.056, 299, 3+2, 8; `144858` 0.050, 378, 116/6/45, 1+0, 6; `148BF8` 0.038, 104, 1+0, 3; `148230` 0.035, 68, 1+1, 2; `144198` 0.033, 148, 49/5/26, 1+0, 2; `1445E0` 0.032, 158, 48/5/26, 1+0, 2; `147BC8` 0.020, 198, 79/37/6, leaf; `148538` 0.015, 281, 63/11/38, 4+0, 7; `149938` 0.015, 164, 0+2, 2; `148340` 0.013, 124, 2+0, 3.
- **L11** `1549A0` 0.080, 467, 15+2, 22; `1543E0` 0.047, 366, 98/38/43, 3+1, 6; `154210` 0.046, 116, 7/73/23, leaf; `153668` 0.030, 726, 23+0, 25; `1559F0` 0.015, 807, 118/57/44, 20+0, 29; `157A18` 0.012, 175, 2+0, 3.
- **L12** `15F178` 0.059, 113, 0+8, 9; `160088` 0.056, 598, 236/72/60, 5+0, 8; `160CD0` 0.024, 327, 15+15, 35; `15F0D8` 0.020, 38, 0+2, 3; `14F358` 0.020, 459, 78/20/43, 8+0, 10; `15F340` 0.010, 26, 0+1, 2; `15FF70` 0.010, 46, 1+0, 2.
- **L13** `228F90` 0.100, 2727, 375/251/300, 128+8, 157; `21B7D8` 0.028, 175, 3+2, 7; `21E998` 0.020, 270, 89/24/26, 5+0, 7; `21B228` 0.018, 363, 108/67/63, 3+2, 5; `225318` 0.016, 256, 9+3, 14; `21D150` 0.016, 357, 32+0, 32; `22BAB0` 0.014, 152, 11+0, 15; `227048` 0.014, 741, 32+0, 42; `226AF0` 0.013, 338, 15+0, 20; `222780` 0.012, 409, 197/23/67, 9+1, 10; `225AA8` 0.010, 213, 5+2, 13.
- **L14** `247BD8` 0.048, 1412, 60/164/30, 48+3, 56 (51 callers); `24CB78` 0.036, 496, 21+1, 32; `24F250` 0.032, 281, 12+1, 14; `24AE28` 0.025, 835, 31+0, 50; `24EB00` 0.018, 372, 8+0, 9; `24E210` 0.016, 504, 13+1, 432; `249560` 0.016, 161, 3+0, 3; `24D7B8` 0.015, 376, 9+3, 17; `247968` 0.011, 132, 1+0, 4; `24F6C0` 0.011, 178, 10+1, 13.
- **L15** `2016E8` 0.028, 766, 39+5, 47; `1BA3B0` 0.026, 255, 4+0, 6; `237E28` 0.026, 1311, 211/433/80, 45+0, 47; `23E950` 0.023, 947, 273/82/142, 30+2, 36; `236908` 0.022, 268, 4+0, 6; `23B5B8` 0.019, 228, 3+0, 4; `1CFD30` 0.017, 646, 31+2, 48; `23F820` 0.013, 521, 211/38/63, 3+1, 4; `20F330` 0.013, 512, 24+6, 36; `20CEC8` 0.012, 504, 24+0, 25; `2336E8` 0.011, 620, 18+0, 35; `23AD28` 0.011, 236, 9+2, 12.
- **L16** `27D6B0` 0.090, 54, 2+1, 4; `27D788` 0.055, 54, 2+1, 4; `288EE0` 0.044, 14, leaf; `288EB8` 0.031, 10, leaf; `27EFD0` 0.024, 168, 0+9, 10; `281EC0` 0.014, 496, 24+0, 33; `283510` 0.013, 168, 0+9, 10; `2819B8` 0.013, 168, 0+9, 10; `2A81C8` 0.012, 200, 10+0, 15; `27F6B0` 0.011, 8, leaf; `277200` 0.011, 40, 0+2, 3; `11EF90` 0.010, 170, 0+9, 10.
- **L17** `10D2E8` 0.053, 310, 0/58/40, 2+0, 4 (scratchpad); `10B348` 0.035, 256, 4+2, 11; `1060B8` 0.032, 47, 2+2, 5; `1073B8` 0.020, 64, 1+0, 5; `1108A8` 0.020, 348, 2+0, 4; `1113E0` 0.018, 416, 2+0, 4; `10B138` 0.018, 131, 3+0, 5; `108D08` 0.013, 189, 8+0, 9; `100C20` 0.011, 66, 1+1, 3; `10FC70` 0.011, 392, 2+0, 4.
- **L18** `118070` 0.085, 377, 0/160/8, 16+9, 27; `135E48` 0.069, 345, 112/92/47, 8+0, 9; `140FF8` 0.063, 138, 0+1, 5; `11E880` 0.029, 72, 1+3, 5; `118C88` 0.025, 59, 3+0, 4; `13EF28` 0.024, 164, 2+2, 7; `123C60` 0.023, 1308, 43+5, 68; `1198B8` 0.018, 39, 1+1, 3; `1175F0` 0.016, 251, 80/37/47, 1+0, 1; `11FA40` 0.013, 111, 2+1, 4; `13F8E8` 0.012, 240, 2+9, 13; `126148` 0.011, 849, 38+0, 48 (GOW_DL_DIAG wrapper); `11DCD0` 0.010, 64, 1+3, 5; `120268` 0.010, 95, leaf.

### Tail lots (the other 6271 functions, by address, ~34 000 guest instructions each)
Inside a tail lot the order is F (by ms/f), then P (by samples), then S (largest first). Every rewrite needs a replay
capture of that function, so a tail lot first extends C0 with routes that reach its functions (fullcheck items: levels,
bosses, movies, saves); functions never reached in any capture stay recompiled and are listed as such (an unchecked
rewrite is not allowed). Expected Switch gain of the whole tail: at most its 1.79 ms/f (F), realistically a few
tenths: tail lots come after all hot lots.

| lot | address range | fns | guest instr | F fns / ms/f | P-only fns | S-only fns | SDK names | first targets (F ms/f; P samples) |
|---|---|---|---|---|---|---|---|---|
| T01 | 0x100008-0x12F3A0 | 354 | 34294 | 82 / 0.186 | 11 | 261 | 0 | 11DEB8, 117FB8, 11FD18, 117158 (0.009); P 10D7C0 |
| T02 | 0x12F638-0x159540 | 500 | 34287 | 130 / 0.274 | 23 | 347 | 0 | 133BD8, 1332A8, 13A9C0, 143BA0; P 134968 |
| T03 | 0x159578-0x189870 | 535 | 34335 | 136 / 0.331 | 41 | 358 | 0 | 174CA0, 1806C8, 177440, 17A740; P 1790B0 |
| T04 | 0x189998-0x1AC540 | 448 | 34292 | 25 / 0.089 | 13 | 410 | 0 | 18AEA0, 18C7E8, 18AF58; P movie 192D20, 190A08, 191C48 |
| T05 | 0x1ACA68-0x1CE9A0 | 416 | 34280 | 14 / 0.018 | 2 | 400 | 0 | 1CE160, 1CE3E0 |
| T06 | 0x1CEA48-0x1F1020 | 439 | 34282 | 30 / 0.052 | 5 | 404 | 0 | 1D0C98, 1D0760, 1E0A68 |
| T07 | 0x1F1110-0x214A10 | 291 | 34498 | 55 / 0.102 | 2 | 234 | 0 | 2010A8, 1FE2E8, 2012E0, 20E038 |
| T08 | 0x214DA8-0x240048 | 425 | 34711 | 110 / 0.275 | 2 | 313 | 0 | 2284C8, 222250, 2340B8, 21EDD0 |
| T09 | 0x2410E0-0x2679B0 | 470 | 34297 | 93 / 0.147 | 6 | 371 | 0 | 249B50, 24DEB0, 24C4B0; P 25A1F0 |
| T10 | 0x267A58-0x28B358 | 1241 | 34280 | 98 / 0.181 | 13 | 1130 | 3 | 272F40, 27EF80, 272430, 27F8F8 |
| T11 | 0x28B360-0x2B06A8 | 672 | 34558 | 44 / 0.085 | 14 | 614 | 28 | 299A00, 28B840, 2A7990; P 2A9418, 2A8EA0 |
| T12 | 0x2B0DB0-0x2D7710 | 480 | 33229 | 32 / 0.050 | 9 | 439 | 220 | SDK / libc: 2C6ACC, 2C73A8, 2C93A8, 2C8448 (rand); the stubbed / overridden SDK functions are excluded |

Tail lots depend on L00 and on their own capture routes; none depends on another lot.

## 4. Per-agent workflow
### 4.1 Branches and worktrees
- The native code is in this repo (as port/ee1 today), so each lot gets **branch `eenat-<lot>` in the GoW II repo**
  with its own worktree `C:\Users\lovas\Claude\GoW2-eenat\<lot>` (2351 tracked files, small). The generated code is not
  tracked: point the scripts at the main checkout's `port/output/` (read-only, `EENAT_GEN=<path>`).
- **Ext**: one branch `gow2-eenat` (worktree `ext/PS2Recomp-eenat`) = ext gow2-comb10 **3bffa1f** (a09a0fe + the
  DISPLAY2 window change), owned by L00 / INT. A lot gets its own ext branch `gow2-eenat-<lot>` (worktree
  `ext/PS2Recomp-eenat-<lot>`) only if it needs a runtime change or its own PC exe; a seeded PC build tree is ~7 GB, so
  at most 3 such worktrees exist at once and each is deleted when its PC run is done.
### 4.2 Writing and checking one function
1. Take the next function of the lot (order of section 3), read its generated file `port/output/sub_<ADDR>_0x<addr>.cpp`.
2. Write `nat_<ADDR>` in the lot file: an exact rewrite under ee-native.md's rules (same GPR / FPR / VU0 / flags /
   pc / delay-slot state, the same guest writes in the same order, the same checkpoint cycles at the same points, the
   same dispatched calls with the same context, every resume PC handled). Guest registers as host locals, written back
   before every dispatch / checkpoint / slow path / return.
3. Register entry + all resume PCs; `kDefaultOn = false` until INT turns it on.
4. `bash port/eenat/harness.sh <lot> --fuzz 100000` (leaves) and `--replay port/eenat/cap/*.bin`: 0 mismatches, 0
   uncovered, >= 50 replayed entries, else note the gap in the lot file header.
5. Commit (one function or one template family per commit, message `eenat <lot>: 0x<addr> native, replay N/0`), then
   update the own row of section 5 on master (below). Commit locally as Waffle565, never push.
6. After 3-4 functions or a usage-limit warning: commit, row updated with the exact next function, hand off.
### 4.3 PC game runs (only INT and C0, never per function)
`source port/hw/pc_lock.sh` with `PC_LOCK_SLOTS=1` (one GPU run at a time machine-wide; it exports
`GOW_WINDOW_BACKGROUND=1` and `GOW_WINDOW_DISPLAY2=1`: windows only on DISPLAY2, never focused) and
`PC_LOCK_MINRAM_GB=6`; runner at BelowNormal; no run while `larp.exe` runs (wait, pause the tree as
port/fc10/pause.ps1 does, resume 5 min after it ends: port/trim/larpguard.ps1). The comb10 fullcheck holds the GPU
tonight: no PC game run until it ends or the coordinator says so; harness work needs none.
### 4.4 Builds: one at a time across all agents (`port/hw/build_lock.sh`, proposed, L00 creates it)
Modeled on pc_lock.sh: one slot file `port/hw/build.lock` taken by an atomic noclobber create holding
`<owner> <date> pid <bash pid> t <epoch>`, stale when the pid is gone or after 4 h, released by a trap. It takes the
slot only while:
- no foreign `cl.exe` / `link.exe` / `MSBuild.exe` / `ninja.exe` runs (a build that ignores the lock still blocks);
- Windows free RAM >= 6 GB and C: free >= 60 GB (powershell Get-CimInstance / Get-PSDrive, as pc_lock / pcbuild do);
- `larp.exe` is not running.
While held, a hidden helper (port/comb10/lowprio.ps1's loop, generic: a marker file instead of a folder filter) keeps
cl / link / MSBuild / cmake / ninja at BelowNormal, suspends the build tree while larp.exe runs or free RAM < 5 GB and
resumes it after. It exports `BUILD_JOBS=8` (max 8 threads: `-m:1` with `CL=/MP8` for MSBuild, `-j8` for ninja /
make; the WSL Switch recipes keep their -j1 / -j2 because of WSL RAM) and refuses a build directory whose
CMakeCache.txt has `/Zi`, `-Zi`, `/DEBUG` or `-DEBUG` in the RelWithDebInfo flags. Usage:
`source port/hw/build_lock.sh; build_lock_wait "<agent> (<what>)" 14400 || exit 1; trap build_lock_release EXIT`.
Harness builds (one lot file + its plain functions) take it too; they are seconds to minutes.
### 4.5 Housekeeping
Every brief and every hand-off: `df` / C: free check (>= 60 GB), delete own superseded harness binaries, captures
of removed routes, PC exes and ext worktrees as soon as nothing runs on them (`git worktree remove`, then the
directory); captures and PC trees never go to Z:; D: archive only for what may be needed later (storage.md).
### 4.6 Merging (INT)
- GoW II branch `eenat-int` from master; merge each lot branch with passing replay (`git merge --no-ff eenat-<lot>`):
  disjoint files, so no conflicts by construction; `port/eenat/gen_all.py` picks up the new lot file.
- Ext `gow2-eenat` = 3bffa1f + L00's runtime commits (if any), rebased onto whatever the coordinator merges next.
- INT builds one PC exe with all merged lots (build_lock), runs the in-game check on 2-3 routes with every lot on and
  `GOW_EE_NATIVE=2` (pc_lock, GPU; 0 mismatches per function line), then the coordinator builds the Switch package
  (`port/eenat/build_sw.sh`) and runs the console check + A/B (section 6). Only after both pass: `kDefaultOn = true`
  in the lot file, `GOW_EENAT_<LOT>=0` stays the A/B switch; then merge into master and the default per the
  coordinator.

## 5. Progress table (agents update their own row only, on master in the main checkout)
Edit with a python one-liner that replaces the whole row (no sed; keep the LF line endings), then `git commit --
docs/ee-native-plan.md` with only this file. States: `todo`, `wip`, `fuzz-ok`, `replay-ok`, `merged`, `ingame-ok`,
`console-ok`, `default`.

| lot | state | owner | next step |
|---|---|---|---|
| L00 | wip | eenat-L00 | done: INTERFACE.md, build_lock.sh, dry.h (+ scratchpad overlay), glue.h, gen_all.py, pcbuild.sh (PC build OK), harness (replay.cpp, harness.sh, --fuzz / --selfcap / resume test), pilot 0x2813A8 / 0x13BEF8 / 0x14C610 PASS, rank.py; next: fuzz no-NaN default + VU0 fuzz commit, Switch recipe port/eenat/build_sw.sh |
| C0 | done | eenat-L00 | done 2026-12-24: port/eenat/cap/c0.bin + c0menu.bin (cap.md), 174 / 190 functions; 16 uncaptured need extra routes (cap.md) |
| L01 | wip | eenat-L01 | 9/29 written (l01.inc on eenat/L01), scratch fuzz 0 mismatches, L00 harness not yet run; next: harness on the 9, then 0x181190 (order in port/eenat/lots/L01.md hand-off) |
| L02 | todo | - | 0x170460 (leaf, warm-up), then 0x170DB8 in parts (resume PCs first) |
| L03 | wip | eenat-L03 | 14/18 written (unchecked); next 0x174E68, 0x178180, 0x173B28, 0x1759C0; then harness fuzz / replay |
| L04 | pass 8/9 | eenat-L04b | branch eenat/L04 07872e5: eegen.py output (no hand edits), C0 replay HARNESS PASS, 0 mismatches / 0 uncovered; 179948 out of the table (5 C0 records < 50); port/eenat/lots/L04.md |
| L05 | todo | - | 0x272B28 / 0x272730, then 0x112380 |
| L06 | todo | - | 0x2A4468 template (also 0x2A2E48 / 0x2A3D18) |
| L07 | todo | - | 0x1034C8 |
| L08 | verified | eenat-L08 | 10/10 in EENAT_TABLE on eenat/L08: HARNESS PASS on the C0 replay (0 mismatches, 0 uncovered); fuzz pending --fuzz-nonan; kDefaultOn false (INT) (hand-off: port/eenat/lots/L08.md) |
| L09 | todo | - | 0x16A578 |
| L10 | replay-ok | eenat-L10 | 10 of 12 replay-ok (C0, 0 mismatches / 0 uncovered, branch eenat/L10); 0x146818 (5 records) + 0x1445E0 (none) written but off: need a capture of another route |
| L11 | todo | - | 0x1549A0 |
| L12 | todo | - | 0x15F178 |
| L13 | todo | - | 0x21B7D8 (small ones first), 0x228F90 last |
| L14 | todo | - | 0x247BD8 |
| L15 | todo | - | 0x2016E8 |
| L16 | todo | - | 0x27D6B0 / 0x27D788 |
| L17 | todo | - | 0x10D2E8 (needs L00's scratchpad overlay) |
| L18 | verified | eenat-L18 | 12/14 in EENAT_TABLE on eenat/L18: HARNESS PASS on the C0 replay (0 mismatches, 0 uncovered); 0x135E48 / 0x11FA40 drafted, no C0 records (need a capture route); fuzz pending --fuzz-nonan; GOW_DL_DIAG vs 0x126148 order for INT (hand-off: port/eenat/lots/L18.md) |
| T01-T12 | todo | - | after the hot lots: capture routes for the lot, then F / P / S order |
| INT | console-slower (een1: GameThread +2.6 ms/f, fps -4.9 vs comb10, sw-ab1 below) | eenat-INT | eenat/INT (gow2-wt/INT): L01 L03 L05 L07 L08 L09 L13 L16 L17 L18 merged (117 natives) + master d37042e; harness 117/117 0 mismatches; PC check PASS (CMBT11 check mode 0 mismatches / 3.9 M, PEGA50 tee 0 differing); Switch package update_een1 md5 cec017a0 (lots on by default on the Switch only, test package); next: een2 = L02 L04 L06 L10 L11 L12 L14 L15 + COV table changes (s. 8 on eenat/INT) |
| M1 | todo | - | console A/B of L01 + L02 + L03 + L08 (section 6) |

### INT console A/B (agent sw-ab1, 2026-12-24): update_een1 vs update_comb10 - **een1 slower**
One lock hold 06:09-07:39 (handheld, runtime default clocks, FTP; `port/ab1/sess.sh` = port/trim/sess.sh's method with
one console_hw_c8.sh invocation per run, so the default is restored + read back (d3e05ae0) after every run). Fight
window 105-330 s (`python -I port/ab1/absum.py <run dir>`: gssum.py's windows + GameThread `ee_ms` / f).

| run | package | GOW_EENAT_OFF | fps | GameThread (ee) | GS worker | GS thread | ms/f |
|---|---|---|---|---|---|---|---|
| r01 | een1 | 13BEF8,183330,11F608,1789A8,222780 (112 on) | 48.5 | 14.74 | 18.32 | 16.01 | |
| r02 | comb10 | - | 55.1 | 12.11 | 15.94 | 14.79 | |
| r03 | comb10 | - (death screen at the end) | 49.8 | 12.49 | 18.17 | 16.11 | |
| r04 | een1 | 13BEF8,183330,11F608,1789A8,174E68 (112 on) | 46.6 | 15.12 | 18.29 | 18.52 | |
| r05 | een1 + KCHECK | 13BEF8,183330,11F608,1789A8 (113 on) | (check run) | | | | |
| r06 | een1 Load (phase 3) | 13BEF8,183330,11F608,1789A8 (113 on) | 47.2 (10 w) | 14.89 | 17.18 | 20.16 | |

- Means een1 / comb10: fps 47.6 / 52.5 (**-4.9**; pairs -6.6 / -3.2), GameThread 14.93 / 12.30 (**+2.63 ms/f, both
  pairs +2.6**), worker 18.31 / 17.06, GS thread 17.27 / 15.45. The GameThread rise is the same in both pairs and in the
  Load run (14.89): the natives as built cost more on the console than the recompiled code they replace (open: why -
  dispatch / env overhead per call, or the native bodies; a GameThread PC-sample run of een1 vs comb10 would show it).
- OFF lists (coordinator, changed during the session): r01 the first list, r04 the second (0x222780 back, 0x174E68 out),
  r05 / r06 the final 4-function list. The one-list difference does not explain +2.6 ms/f (r01 and r04 agree).
- Checks: installed md5 cec017a0 every time, ACCEPT ok 4 / 4, LOADCHK ok (r06), KCHECK = the same 6 skin + 6 lit
  `(named)` lines as trim's comb10 run (identical text), montages port/ab1/r0*_montage.jpg looked at: correct (KCHECK
  pictures wrong as always under KCHECK). `GOW_EE_NATIVE=2` check mode not run (een1's 256k dry caps stall it at boot).
- **Verdict: een1 not adopted**; the EE natives need a console cost check before een2.

### Console slowdown (eenat-PERF, 2026-12-24): why een1's natives cost +2.6 ms/f, and the fixes
Method: the een1 and comb10 ELFs (`/root/elf_update_een1.elf`, `/root/elf_update_comb10.elf`) disassembled per function;
one lot (L08, 10 functions, eegen) compiled alone with the exact Switch command of the runner TU (unity_0: devkitA64
-O2, no PGO on EE code) and run under qemu-aarch64 on the C17 / C18 capture records against comb10's own runner
functions for the same entries (port/eenat/perf/: fake runtime, calls return at once, same paths in all variants).
Ruled out: compile flags (the same unity command for the lot TU and the generated code), PGO (the profile covers only
`ps2_vu1_core.cpp` / `ps2_vif1_interpreter.cpp`: neither comb10's EE code nor the natives are profiled), debug counters
(real_ = one `ee1::mode()` compare), per-call getenv / map (the switches are read once in applyLots), sse2neon (both).
Causes, ranked:
1. **Guest registers on the stack** (in 67 of the 117 natives = 3.28 of their 4.53 ms/f): GCC kept the `sync` / `reload`
   lambdas and `RealEnv::rd / wr` out of line (56 rd / wr instances), so every local was address-taken and lived in
   memory; rdram / ctx were reloaded through the `env` reference before every access. 0x165960: 2664 stack accesses vs
   86 in comb10's function. **Fixed** (master): RealEnv members PS2_FORCEINLINE, the slow path a free function
   (`realSlowRd / realSlowWr`, no `this`), lambdas `[&]() EENAT_INL` (dry.h), eegen writes `nat_` PS2_FORCEINLINE.
2. **All-locals write-back** at every call: eegen's natives are a register-locals transform that stores every written
   local before each call and reloads all after it; comb10's recompiler output stores only the dirty set (ee-native.md:
   the same pattern cost 0x228F90 +46 % in update_ee1b), and comb10 keeps 7 functions plain where register locals lost
   (0x13C010, 0x1034C8, 0x16B1D8, 0x103C30, 0x18B010, 0x144E48, 0x179C50), which een1 replaced by register-local natives.
3. **Write-back before every checkpoint** (each loop back-edge): comb10 runs only the quiet check. **Fixed**:
   `env.checkpointq(cycles, sync)` (RealEnv: quiet path, `sync()` + full checkpoint only when it fails; DryEnv: always
   syncs, so the dry records and the harness resume state are unchanged).
   **Fixed** (eegen): the written-locals dataflow of register_locals.cpp's writeBackDirtyOnly (clean after a reload,
   dirty where a line assigns; joins at labels / block ends), every `sync();` and checkpoint write-back = its dirty set.
4. **Calls through the table**: env.call = dispatchGuestBranch (call-cache load); comb10 uses dispatchDirectCall.
   **Fixed**: a static JAL to a generated function = `env.callf(T, S, F, EENAT_DFN(sub_X))` -> dispatchDirectCall.
5. **FPU / VU0 registers on ctx** (L08's 0x167960 = 71 % of the bench is a VU0 loop): **fixed**: `ctx->f[N]` /
   `ctx->vu0_vf[N]` / `ctx->vu0_acc` -> locals (constant indices only), in the same dirty write-back.
Fixes 1-5 reach parity only (comb10's code is the same register-locals translation). Below it, three eegen rules
(switches `EENAT_SPFAST` / `EENAT_LAZYPC` = 0 turn them off; INTERFACE.md s. 3a):
- **(a) sp fast path (exact)**: sp only moves by constants, so eegen bounds every sp access from the current sp; the
  function is instantiated twice: `nat_X<Env, true>` checks that range at its start and after every call (sp comes
  back from ctx) and else continues in `nat_X<Env, false>` (noinline, all checked; resumed at the call's fall-through
  label). No range check on the sp accesses (3818 of the INT lots' 9699 accesses). Not for functions with brk / ovf.
- **(b) s-registers kept across calls**: not done. Upper bound (reloads dropped without proof): -0.9 on L08. A safe
  whitelist needs a callee analyzer (save / restore of s0-s7 / fp / sp, no store into the save slots, transitive over
  the callee's calls), and the harness cannot check it (dry calls are no-ops). Not worth it for under 1 point.
- **(c) lazy pc / delay-slot bookkeeping**: a delay slot's `pc / in_delay_slot / branch_pc` stores move into that
  access's sync (slow path only; RealEnv clears in_delay_slot after it), a pc store before a checkpoint into its
  write-back, and a pc store that straight-line code overwrites is dropped. Only state that differs: branch_pc outside
  a delay slot (read only while in_delay_slot, raiseCop0Exception): dead; the harness now ignores it there.
L08 qemu bench, executed aarch64 instructions of the lot's code (c17 + c18, 40 records per function; comb10 = 100):
| variant | % |
|---|---|
| een1-style natives (old eegen) | 139 |
| fixes 1 + 3 | 105 |
| + 2 + 4 | 104.7 |
| + 5 (FPU / VU0 locals) | 103.0 |
| + (a) | 95.6 |
| + (c) | 99.9 |
| + (a) + (c) (eegen default) | **92.7** |
| + (b) unsafe upper bound, with (a) + (c) (port/eenat/perf/relax.py, not exact) | 91.1 |
The bench's dispatcher is a fake (calls return at once), so the direct calls' gain is not in it. Harness on the 22
current captures + fuzz 20000: L08 with (a) alone, (c) alone and (a) + (c): PASS. All 10 INT lots regenerated with
the default: port/eenat/perf/regen_int.sh (see "een2 with the new eegen" below). Bench scripts: port/eenat/perf/.

#### een2 with the new eegen (recipe; one grouped Switch build, not built by eenat-PERF)
1. **Base**: in gow2-wt/INT `git merge --no-ff master` (6811159 or later): eegen.py, dry.h, port/ee1/gow2_ee_native.cpp
   (RealEnv: checkpointq, callf, rdsp / wrsp, slow path clears in_delay_slot), tools/eenat/replay.cpp (branch_pc). Take
   these from master, never from a lot branch.
2. **Lots**, from the main checkout: `bash port/eenat/perf/regen_int.sh /c/Users/lovas/Claude/gow2-wt/INT/port/eenat/lots
   /c/Users/lovas/Claude/gow2-wt/INT/port/eenat/lots 13BEF8,183330,11F608,1789A8` rewrites the 10 een1 lots in place
   (L01 L03 L05 L07 L08 L09 L13 L16 L17 L18; table = the lot's EENAT_FN list minus COV's low-coverage four; Switch
   default on). The same files, from INT's tables of 2026-12-24 (L03 with 174E68): port/eenat/build/regen4 (git-ignored).
   Harness on c4-c8 + c10-c26 + fuzz 20000: every lot 0 mismatches / 0 uncovered; with the four out, L01 / L03 PASS
   too (with them in, only their body coverage failed: 0/1, 1/7 points).
3. **Switch**: in INT `bash port/eenat/build_sw_int_lock.sh update_een2` (heavy lock, WSL -j1). Console A/B in fights
   against update_comb10; `GOW_EENAT_ALL=0` in env.txt = all lots off in the same binary.
The other een2 items of s. 8.1 (COV heads of L02 L04 L06 L10 L11 L12 L14 L15, tail lots) are separate: they are
old-eegen code; regenerate them the same way (regen_int.sh's lot list) before they go in, or they keep the slowdown.

### een1 with every native off vs update_comb10 (agent sw-ab2, 2026-12-24): **equal** - the cost is in the natives
eenat-PERF's env line `GOW_EENAT_ALL=0` (not `GOW_EE_NATIVE=0`, which also turns off ee1's natives that comb10 has).
One ABBA pair in its own lock hold 12:45-13:40 (`port/ab2/sess.sh 3`, sw-ab1's method, default restored + md5 read back
after every run); log: `[eenat] lot ... off` for all 10 lots, 0 on; ACCEPT ok 2 / 2, montages correct.

| run | package | fps | GameThread (ee) | GS worker | GS thread | ms/f |
|---|---|---|---|---|---|---|
| r13 | een1 + GOW_EENAT_ALL=0 | 53.1 | 12.81 | 16.27 | 17.40 | |
| r14 | comb10 | 53.3 | 12.42 | 16.25 | 16.30 | |
| r15 | comb10 | 50.5 | 12.47 | 17.06 | 18.27 | |
| r16 | een1 + GOW_EENAT_ALL=0 | 54.6 | 12.19 | 16.06 | 14.94 | |

- Means een1-all-off / comb10: fps 53.9 / 51.9, GameThread **12.50 / 12.45 (+0.05 ms/f)**, worker 16.17 / 16.66,
  GS thread 16.17 / 17.29. The een1 build with its natives off runs like comb10, so the +2.6 ms/f GameThread of sw-ab1's
  A/B is not the build itself or whatever runs with the natives switched off: it comes from the natives (bodies or
  entry / exit path) when on. Next: bisect by lot (`GOW_EENAT_ALL=0` + one lot on) or a GameThread PC-sample run.

### INT console A/B (agent sw-ab3, 2026-12-24): update_een2 vs update_comb10 - **GameThread +0.43, not yet below comb10**
update_een2 (md5 ea56689f, 10 INT lots regenerated with the new eegen, 113 natives, all lots on by default; built on
inputs-ee2 = lang patch / overlay). Method = sw-ab2's (`port/ab3/sess.sh` = port/ab2/sess.sh: handheld, runtime default
clocks, FTP, console_hw_c8.sh once per run, default update_comb10 restored and read back d3e05ae0 after every run,
HOME before each launch, fight window 105-330 s, `python -I port/ab3/absum.py` / `gpusum.py`). Hold 1 14:46-16:10:
3 adjacent pairs A B B A A B, `GOW_DK_GPU_TIME=1` in every run (sw-ab2: costs nothing visible). Log of every een2 run:
`[eenat] natives on 113, off 0, mode 1`, all 10 lots on.

| run | package | fps | GameThread (ee) | GS worker | GS thread | GPU busy ms/f |
|---|---|---|---|---|---|---|
| r01 | een2 | 50.4 | 12.96 | 17.36 | 17.46 | 16.19 |
| r02 | comb10 | 55.1 | 12.05 | 15.97 | 14.87 | 15.39 |
| r03 | comb10 | 52.3 | 12.35 | 16.46 | 17.35 | 16.08 |
| r04 | een2 | 52.0 | 12.60 | 17.19 | 15.78 | 15.61 |
| r05 | een2 (death screen at the end) | 50.5 | 12.52 | 17.98 | 14.79 | 15.21 |
| r06 | comb10 | 50.2 | 12.39 | 17.87 | 16.99 | 16.19 |

- Means een2 / comb10: fps 51.0 / 52.5 (-1.6; pairs -4.7 / -0.3 / +0.3), GameThread **12.69 / 12.26 (+0.43 ms/f;
  pairs +0.91 / +0.25 / +0.13)**, worker 17.51 / 16.77 (+0.74), GS thread 16.01 / 16.40 (-0.39), GPU busy 15.67 /
  15.89 (-0.22).
- **Verdict: target (negative GameThread delta) not met**, but the slowdown fixes worked: een1 was +2.63 ms/f
  (sw-ab1), een2 +0.43, and +0.19 on the last two pairs (the first pair's r02 is the session's fastest comb10 run).
  een2 is at parity within noise, not faster; not adopted as default. The worker +0.74 is not explained by the EE
  natives (same GS code); likely run-to-run noise (worker range 15.97-17.98 across the six runs).
- Hold 2 16:12-16:36: r07 een2 + `GOW_VU1PKT_KCHECK=1`: ACCEPT ok, the 12 `(named)` KCHECK lines identical text to
  sw-ab1's een1 / comb10 run (pictures wrong under KCHECK as always); r08 een2 Load (phase 3, hw_mig.mcd): ACCEPT ok,
  **LOADCHK ok**, 46.6 fps (10 w), GameThread 13.04. Installed md5 ea56689f every time, ACCEPT ok 7 / 7.
- Montages port/ab3/r0*_montage.jpg looked at: pictures correct, Italian texts (lang overlay) in every run.
  SD at the end: log.txt / log_prev.txt, users, lang + the default exefs.
- Not run: `EENAT_SPFAST=0` vs een2: it is an eegen (generator) switch, compile-time only (eegen.py: `os.environ`
  read at generation), so it needs a separate build, not an env.txt line.

## 6. First milestone (M1)
- **Lots: L00, then L01 + L02 + L03 + L08** = 60 functions, 3.21 ms/f of the 9.19 ms/f recompiled code (35 %), the
  four largest lots. L01 is also the most-called set (0x13C010 125 direct callers, 0x143D48 76, 0x13C408 65) and the
  callee of nearly every other lot, so it is the base for phase 2 below. L10 (0.49) is the next one.
- **Expected effect**: GameThread busy -0.3 .. -1.0 ms/f in fights (estimate: 10-30 % of the lots' time; exact rewrites
  keep the guest RAM loads; section 2). **No fps change is expected in today's fights**: on update_comb10 the GS worker
  (16.1 ms/f) limits the frame, GameThread busy is ~12-12.7 ms/f (optimize-plan.md s. 1d, profile.md s. 18). The gain
  is headroom: GameThread work that stops mattering for 60 fps once the worker drops, and a lower CPU clock at the
  same fps (target-60fps rule: lower clocks once fights hold >= 50).
- **How to measure** (coordinator, console rules: handheld, ask before use, default restored + md5 read back): one
  package with the four lots, ABBA in fights t 105-330 s, A = `GOW_EENAT_L01=1 ... L08=1`, B = all 0 (env.txt), with
  `GOW_PC_SAMPLE=1000 GOW_PC_SAMPLE_THREADS=GameThread`; `tools/switch/eeprof.py` per run + `port/ee2/abcmp2.py`
  (each function's ms/f as a share of the EE code outside the set, so content differences cancel) and
  `tools/switch/profsum.py` for GameThread busy; fps with gssum as a control. Before the console, a CPU-only proxy:
  replay timing of the lot in the harness on x86 (relative only) and the devkitA64 -O2 host-code size / ctx loads of
  the lot file (`aarch64-none-elf-objdump` in WSL, as ee-native.md's static numbers).
- **Phase 2 (decision for the coordinator, not part of M1)**: dispatch / scheduler is 1.20 ms/f; inside a lot a
  native caller could call a native callee (e.g. L01's helpers) directly instead of through dispatchDirectCall. That
  changes what the check compares (the callee's dispatch record disappears; its checkpoint cycles move), so it needs a
  check mode that runs the callee's plain function dry inside the root's dry run and a rule for where the cycles are
  charged. Not allowed until decided.

## 7. Reproducing the numbers
- Counts: `ls port/output/sub_*.cpp | wc -l`; the `stubs = [...]` block of port/recomp.toml; `replaceFunction` lines in
  port/overrides/gow2_overrides.cpp mapped to function starts with port/functions.csv; NativeMc2.cpp `install`;
  `applyEe1` in port/ee1/gow2_ee_native.cpp.
- Ranking: `python -I tools/switch/eeprof.py port/opt/p1/run1x/pcs_GameThread.txt.gz <syms_update_comb3.txt.gz>
  105000 330000 --frames 10058 --top 100000 --csv ee_fight.csv` (and `0 104999` for P).
- Static columns: per generated file, the instruction comments (`// 0x<pc>: 0x<word>  <mnemonic>`): VU0 = `v*`,
  `lqc2 / sqc2 / qmfc2 / qmtc2 / cfc2 / ctc2`; FPU = `*.s`, `lwc1 / swc1 / mfc1 / mtc1 / cfc1 / ctc1`; MMI = `p*`,
  `lq / sq`, `*1` HI1 / LO1 ops; calls = `GuestBranchKind::DirectCall` / `IndirectCall` sites; resume PCs = the
  `case 0x...: goto label_` lines before `ctx->pc = <entry>`; callers = distinct functions with a DirectCall to it.
- Lots: the lists above; L00 commits the scripts that produced them as `port/eenat/rank.py` (gow2-inv's copies were
  scratch files, not kept).
