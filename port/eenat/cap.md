# eenat captures (C0) - files stay on C: in port/eenat/cap/ (git-ignored), only this note is tracked

| file | size | md5 | run |
|---|---|---|---|
| `c0.bin` (superseded by c0b; DELETED 2026-12-24 gow2-disk) | 139 279 614 B (46 k records) | 4b06a640b8e73228de8e15ae6c7ffae3 | **C0** 2026-12-24 03:29-03:34, `bash port/eenat/c0.sh`: exe port/eenat/bin_cap (md5 b24fd0ac..., ext comb10 3bffa1f tree + gow2_ee_native.cpp + gen_all `--capture-all`, no lot natives), start card CMBT11, title -> Load (state 11 = gameplay at 64.5 s) -> fullcheck FIGHT pad pattern 96-290 s; N 600 per function, >= 400 ms apart after the first 25; run dir port/eenat/c0run (log) |
| `c0menu.bin` (superseded; DELETED 2026-12-24 gow2-disk) | 154 568 891 B (46 k records) | a9eb178476181fd828b7949d5fe390cf | first try of the same run (03:21-03:26): the load screen came up after the 54 s X, so the whole run stayed in the title / load menus (menu code only; port/eenat/c0menurun, port/eenat/c0_montage.jpg) |
| `c1.bin` (superseded by c1b; DELETED 2026-12-24 gow2-disk) | 176 942 230 B (57 k records) | 53310763675cea03a860a5bd586ba554 | **C1** 2026-12-24 04:45-04:50 (eenat-CAP), `CAPBIN=bin_cap GOW_EENAT_CAPTURE_N=600 GOW_EENAT_CAPTURE_MS=400 bash port/eenat/capn.sh c1 boss:Colossus_of_Rhodes 240`: the C0 exe (hot lots only), RHOD10 start card (Colossus of Rhodes), title -> Load -> gameplay at 62 s -> PLAY 78 s -> FIGHT 102-230 s; run dir port/eenat/c1run |
| `c0b.bin` (superseded by c17, deleted) | 307 721 933 B (101 k records) | 3e9b8294f50a2be89a0c34eb923a2071 | **C0b** 2026-12-24 06:25-06:30 (eenat-CAP), `GOW_EENAT_CAPTURE_N=300 GOW_EENAT_CAPTURE_MS=400 GOW_EENAT_CAPTURE_TAIL_N=60 bash port/eenat/capbatch.sh c0b:level:CMBT11:300 ...`: exe port/eenat/bin_cap2 (md5 dff7db0b..., hot + 6220 tail functions, dry.h with the 256k caps of d37042e and the O(1) overlay), CMBT11 start card, gameplay at 58 s, PLAY 78 s, FIGHT 102-290 s; 0x170DB8: 300 records up to 21 740 reads (C0: 46, <= 16: every long body was skipped) |
| `c1b.bin` (superseded by c18, deleted) | 390 074 687 B (137 k records) | 1e16db089d43eb57d055019efc4a913c | **C1b** 06:30-06:34, same batch: `c1b:boss:Colossus_of_Rhodes:240` (RHOD10 start card, gameplay at 60 s, PLAY + FIGHT to 230 s) |
| `c3.bin` (superseded by c20, deleted) | 302 295 836 B (106 k records) | 99409af781d0da1088778924c0344000 | **C3** 06:34-06:38 `c3:level:PEGA42:240` (start card, gameplay 59 s, PLAY + FIGHT); same batch and exe as C0b |
| `c4.bin` | 317 817 640 B (110 k records) | cdf0ef17c33cf53e27a05005af255f33 | **C4** 06:38-06:42 `c4:level:ATLAS220:240` (start card, gameplay 60 s); same batch and exe as C0b |
| `c5.bin` | 326 702 242 B (111 k records) | 3085531cbbcdf89a23c8e768534b153e | **C5** 06:42-06:47 `c5:level:BOG20:240` (start card, gameplay 60 s); same batch and exe as C0b |
| `c6.bin` | 190 785 396 B (74 k records) | 360554d0da3604b5ae58acb675df2066 | **C6** 06:47-06:49 `c6:movie:ATLASTITANWAR:130` (rhodes card, GOW_MOVIE forced at 66 s); same batch and exe as C0b |
| `c7.bin` | 325 310 694 B (110 k records) | f6ea77d725465448e9c7262bf2fc6e6b | **C7** 06:49-06:53 `c7:save:CMBT11:240`: native save store (GOW_NATIVE_MC2=1, card migrated to card.saves), debug save menu at 80 s -> Yes -> slot -> overwrite -> saved at 113 s (game state 19 -> 20 -> 11, session backup written), pause menu at 160 s, FIGHT; same batch and exe as C0b |
| `c8.bin` | 363 742 849 B (134 k records) | f555c0e19754d71771976515d8e3af40 | **C8** 06:53-06:57 `c8:menu:200`: the down / X / circle walk on the title; it ended in Load -> slot -> gameplay at 63 s (rhodes card), so title / load menus only 48-63 s, then gameplay; same batch and exe as C0b |
| `c9.bin` (superseded by c19, deleted) | 355 398 137 B (117 k records) | 4cda435b718db390b9587efbfd682cd4 | **C9** batch 2 (one hold 07:29-08:04, exe bin_cap2 24811207 = dff7db0b + skip-reason log), `c9:boss:Theseus:240`, (ISLE20); gameplay at 59-63 s, PLAY + FIGHT |
| `c10.bin` | 329 703 456 B (113 k records) | 959f98d6c1ecfdbf40c357219245fd50 | **C10** batch 2 (one hold 07:29-08:04, exe bin_cap2 24811207 = dff7db0b + skip-reason log), `c10:boss:Kraken:240`, (PAL17); gameplay at 59-63 s, PLAY + FIGHT |
| `c11.bin` | 318 939 854 B (109 k records) | 96e03f24f592fdff37e1a060300d2811 | **C11** batch 2 (one hold 07:29-08:04, exe bin_cap2 24811207 = dff7db0b + skip-reason log), `c11:boss:Lakhesis:240`, (SPIR20); gameplay at 59-63 s, PLAY + FIGHT |
| `c12.bin` | 337 643 701 B (113 k records) | 5be7888e1896a1c9ce20490b60759dab | **C12** batch 2 (one hold 07:29-08:04, exe bin_cap2 24811207 = dff7db0b + skip-reason log), `c12:boss:Zeus:240`, (ZEUS10); gameplay at 59-63 s, PLAY + FIGHT |
| `c13.bin` | 311 233 908 B (106 k records) | 332bba6427eeaee1106de0f4cf6aa9cc | **C13** batch 2 (one hold 07:29-08:04, exe bin_cap2 24811207 = dff7db0b + skip-reason log), `c13:boss:Perseus:240`, (ISLE47 perseuscdfight); gameplay at 59-63 s, PLAY + FIGHT |
| `c14.bin` | 342 144 625 B (113 k records) | 0433f3eb3369c7768adc1809fc5a000b | **C14** batch 2 (one hold 07:29-08:04, exe bin_cap2 24811207 = dff7db0b + skip-reason log), `c14:level:RHOD23:240`, start card; gameplay at 59-63 s, PLAY + FIGHT |
| `c15.bin` | 319 059 333 B (106 k records) | 6241081ab790bd588cbad4dd6973a062 | **C15** batch 2 (one hold 07:29-08:04, exe bin_cap2 24811207 = dff7db0b + skip-reason log), `c15:level:SPIR30:240`, start card; gameplay at 59-63 s, PLAY + FIGHT |
| `c16.bin` | 371 453 940 B (113 k records) | 52cfc9a67e4d3cf5360b11b30e6649a2 | **C16** batch 2 (one hold 07:29-08:04, exe bin_cap2 24811207 = dff7db0b + skip-reason log), `c16:level:CMBT41:240`, start card; gameplay at 59-63 s, PLAY + FIGHT |
| `c17.bin` | 306 248 285 B (102 k records) | 30c6d8299ece5c9df6dba10edcfe7e09 | **C17** batch 3 (one hold 08:38-09:16, exe bin_cap2 73a59c4a = mirror fix), `c17:level:CMBT11:300` |
| `c18.bin` | 493 413 997 B (140 k records) | 3290a5bd30882a138f0814dcd1088dfd | **C18** batch 3 (one hold 08:38-09:16, exe bin_cap2 73a59c4a = mirror fix), `c18:boss:Colossus_of_Rhodes` |
| `c19.bin` | 366 458 965 B (118 k records) | a15b951b2252fcff10dc4c90d7cf505f | **C19** batch 3 (one hold 08:38-09:16, exe bin_cap2 73a59c4a = mirror fix), `c19:boss:Theseus` |
| `c20.bin` | 307 948 203 B (108 k records) | 59eb4f9c33e46ab83cbd87264c1a3020 | **C20** batch 3 (one hold 08:38-09:16, exe bin_cap2 73a59c4a = mirror fix), `c20:level:PEGA42` |
| `c21.bin` | 317 027 646 B (111 k records) | 045350282f19539971b57c3500171cd6 | **C21** batch 3 (one hold 08:38-09:16, exe bin_cap2 73a59c4a = mirror fix), `c21:boss:Icarus (BOG225)` |
| `c22.bin` | 336 198 342 B (113 k records) | 7bbfb7948212c92c38e7bb4f3128e92d | **C22** batch 3 (one hold 08:38-09:16, exe bin_cap2 73a59c4a = mirror fix), `c22:level:ISLE10` |
| `c23.bin` | 345 199 458 B (107 k records) | f1ceec3ae2f6478696e441262c003dd8 | **C23** batch 3 (one hold 08:38-09:16, exe bin_cap2 73a59c4a = mirror fix), `c23:level:PAL20` |
| `c24.bin` | 305 888 938 B (105 k records) | fdab7f5748139ce029b086890d95a80a | **C24** batch 3 (one hold 08:38-09:16, exe bin_cap2 73a59c4a = mirror fix), `c24:level:FREE11` |
| `c25.bin` | 196 017 766 B (74 k records) | e797c3ace70bd5edee1d2c50919ff9f8 | **C25** batch 3 (one hold 08:38-09:16, exe bin_cap2 73a59c4a = mirror fix), `c25:movie:INTROHUD:130` |
| `c26.bin` | 417 222 141 B (120 k records) | ca04b2ae54a84f6f2476dd64b52e634f | **C26** menu capture 09:25-09:29 (eenat-CAP2, PC manager request: c0menu was the only menu data), same exe, `c26:menu2:200` (capn.sh route `menu2`: base card, main menu New Game / Load / Options / Treasures walked with no X inside the load list; Options sub items entered and backed out, Treasures, New Game difficulty screen); menus only 45-150 s (game state 5), then a desync loaded a save (state 11 at 156 s), so the last 45 s are gameplay |

Coverage of both together (`python -I port/eenat/capstat.py port/eenat/cap/c0.bin port/eenat/cap/c0menu.bin`): 174 of
190 functions captured; >= 50 records: L02 / L03 / L05-L08 / L12 / L16 all, L01 28 of 29 (0x14EE38: 0), L04 8 / 9
(0x179948: 5), L09 8 / 9 (0x1379C8), L10 10 / 12 (0x146818: 5, 0x1445E0), L11 5 / 6 (0x1559F0), L13 9 / 11 (0x227048,
0x226AF0), L14 6 / 10 (0x247BD8, 0x24EB00, 0x24E210, 0x247968), L15 10 / 12 (0x2016E8, 0x236908), L17 8 / 10 (0x1113E0,
0x10FC70), L18 12 / 14 (0x135E48, 0x11FA40); the missing ones need other routes (another level / boss / movie run with
the same exe: `C0_SECS=... bash port/eenat/c0.sh` after changing the card), or a capture whose plain dry run was
skipped every time (special address / overflow: not written).
(c0.bin / c0menu.bin / c1.bin were deleted 2026-12-24, gow2-disk: 441 MB, superseded by c0b / c1b; no script or process read them; `bash port/eenat/c0.sh` / capn.sh recreate them.) Old use: `bash port/eenat/harness.sh <lot> --replay port/eenat/cap/c0.bin port/eenat/cap/c0menu.bin` (from a lot worktree:
the absolute path `C:/Users/lovas/Claude/God Of War II/port/eenat/cap/c0.bin`).

## C1..Cn (eenat-CAP, routes beyond CMBT11)
Runs: `bash port/eenat/capn.sh <name> <route> [secs]` (route = a fullcheck item id, or `save:<L>`; exe
`port/eenat/bin_cap2` = hot + tail functions, `CAPBIN=bin_cap` = C0's hot-only exe). Coverage of the 18 hot functions
C0 lacked (records; `capstat.py ... --fns`):

| capture | 14EE38 | 1379C8 | 135E48 | 11FA40 | 227048 | 226AF0 | 1113E0 | 10FC70 | 2016E8 | 236908 | 247BD8 | 24EB00 | 24E210 | 247968 | 1445E0 | 1559F0 | 179948 | 146818 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| C0 + C0menu | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 5 | 5 |
| C1 (Colossus, superseded) | 0 | 180 | 395 | 0 | 0 | 0 | 124 | 112 | 260 | 341 | 0 | 270 | 365 | 362 | 251 | 0 | 189 | 386 |
| C0b (CMBT11) | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 78 | 0 | 0 | 1 | 25 | 25 | 59 | 0 | 9 | 25 |
| C1b (Colossus) | 0 | 300 | 300 | 0 | 0 | 0 | 283 | 254 | 300 | 300 | 0 | 300 | 300 | 300 | 300 | 0 | 300 | 300 |

C0 + C0menu + C1: 184 of 190 hot functions captured, all >= 50 except 14EE38, 11FA40, 227048, 226AF0, 247BD8, 1559F0 (0).

**C0b + C1b (the current base; C0 / C0menu / C1 are superseded: their dry runs skipped every run over 4096 writes / 1024
calls, so long bodies such as 0x170DB8 were never recorded)**: 184 of 190 hot functions, all >= 50 except 14EE38,
11FA40, 227048, 226AF0, 247BD8, 1559F0 (0); 0x170DB8 600 records. Tail lots: 3271 of 6307 functions captured, 1381 >= 50
(TAIL_N 60 per run). The title / load menus are only passed through here (C0menu's menu-only records: a `menu` route
run follows). Use: `--replay port/eenat/cap/c0b.bin port/eenat/cap/c1b.bin` (+ later Cn).

**C0b + C1b + C3..C8 (batch 1, one suite hold 06:24-06:57, exe bin_cap2 dff7db0b)**: 884 k records, 2.4 GB. Hot: 184
of 190, the same 6 at 0 in every route (14EE38, 11FA40, 227048, 226AF0, 247BD8, 1559F0: F-ranked in fights, so they
are entered; most likely every dry run is skipped. The next exe logs the first skip reason per function:
`[eenat] capture: 0x... 25 dry runs not written, none written (skip kind K at 0x...)`, kinds in dry.h DryLog::skipKind).
Tail (TAIL_N 60 per run): 3522 of 6307 captured, 2138 >= 50:

| lot | T01 | T02 | T03 | T04 | T05 | T06 | T07 | T08 | T09 | T10 | T11 | T12 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| fns | 358 | 501 | 538 | 452 | 416 | 439 | 291 | 425 | 470 | 1241 | 675 | 501 |
| captured | 248 | 418 | 453 | 184 | 126 | 291 | 128 | 285 | 295 | 690 | 275 | 129 |
| >= 50 | 185 | 315 | 358 | 70 | 39 | 117 | 80 | 175 | 177 | 390 | 145 | 87 |

Replay set: `--replay port/eenat/cap/c0b.bin port/eenat/cap/c1b.bin port/eenat/cap/c3.bin ... port/eenat/cap/c8.bin`.

## How to continue (eenat-CAP handoff)
- Exe: `CAPTURE_TAIL=1 GEN_ALL_ARGS=--capture-all OUTBIN=bin_cap2 BL_WHO=<you> bash port/eenat/pcbuild.sh` (heavy lock;
  ~11 min when dry.h changed, the tail TUs are parked in port/eenat/tailstash between builds). Never edit
  pcbuild.sh / capn.sh / capbatch.sh while one of them runs (bash reads the script as it goes).
- Runs: only `bash port/eenat/capbatch.sh <name>:<route>[:<secs>] ...` (one suite hold via port/fc10/hold.req for the whole
  batch, waits for the HOLD line; never pause.ps1), then leave the suite alone >= 30 min. Env used for batch 1:
  `GOW_EENAT_CAPTURE_N=300 GOW_EENAT_CAPTURE_MS=400 GOW_EENAT_CAPTURE_TAIL_N=60`.
- Batch 3 done (C17..C26, below). Next ideas: boss:Barbarian_King (needs >= 400 s, gameplay only at 232 s); the 2 hot
  functions still at 0 cannot be captured by a dry-run fix alone (1559F0 kseg3 read, 247BD8 the 256k write cap, below);
  the menu2 route desyncs into a Load near 150 s (keep secs <= 150 for a menus-only capture).
- After each batch: capstat for the new files (`--fns` with the open hot functions), md5 + size rows above, a note to main.

**Batch 2 (C9..C16) + batch 1**: 1.77 M records, 5.0 GB. Hot still 184 / 190. Tail 3703 / 6307 captured, 2477 >= 50
(T01 204, T02 344, T03 387, T04 107, T05 54, T06 144, T07 98, T08 206, T09 200, T10 452, T11 188, T12 93 >= 50).
Why the 6 hot functions have no record (exe 24811207 log, C9 / C10; dry.h DryLog::skipKind): 11FA40 read at 0x3F000000,
227048 read at 0x08000170, 14EE38 write at 0x05000000 (kind 1 / 2: the dry runs skipped every non-special address above
RAM, which the real macros map to RAM & PS2_RAM_MASK; **fixed in dry.h** "a non-special address above RAM", exe rebuild
08:05); 1559F0 read at 0xFFFF0D4F (kseg3: special, still skipped: the real path is runtime->Load32); 247BD8 the 256k
write cap (kind 3: a loop whose exit depends on a call's result runs on in the dry run, calls being no-ops); 226AF0 no
log line (fewer than 25 skips). Of the 93 functions logged in C9 / C10, 60 were kind 1, 9 kind 2: batch 3 with the
fixed exe should add many tail functions too.

**Batch 3 (C17..C26, eenat-CAP2, exe bin_cap2 73a59c4a with the mirror fix): the CURRENT set**: c4 c5 c6 c7 c8 c10..c16
c17..c26 (22 files, 2.41 M records, 6.9 GB). C0b / C1b / C9 / C3 are superseded by the same routes rerun with the new
exe (C17 CMBT11, C18 Colossus, C19 Theseus, C20 PEGA42: per route the new file has every function of the old one,
except 0x213680 (1 record in C1b; 7 in the current set), plus ~75-110 more; ~12-25 functions per pair fell from 51-54
to 46-49 records, timing noise, all >= 50 over the set) and were deleted. Hot: **188 / 190** captured, all 188 >= 50
(14EE38 260, 11FA40 1546, 227048 1420, 226AF0 186 - only in C21 Icarus); still 0: 1559F0 (kseg3 read 0xFFFF0D4F,
special) and 247BD8 (256k write cap, kind 3). 226AF0: C16 logs kind 1 at 0xC1C4F4D8 (kseg2, special: the mirror fix
does not cover it), so it is captured only where that path is not taken (Icarus). Tail: **3871 / 6307 captured, 2624
>= 50** (batch 2 + 1: 3703 / 2477): T01 266 / 217, T02 443 / 353, T03 474 / 408, T04 228 / 120, T05 139 / 67, T06 327 /
155, T07 141 / 107, T08 312 / 211, T09 333 / 216, T10 751 / 473, T11 325 / 201, T12 132 / 96 (captured / >= 50).
C26 (menus) alone: 187 hot, tail 3335 captured. Replay set: `--replay` with the 22 current files listed above.
