# eenat captures (C0) - files stay on C: in port/eenat/cap/ (git-ignored), only this note is tracked

| file | size | md5 | run |
|---|---|---|---|
| `c0.bin` | 139 279 614 B (46 k records) | 4b06a640b8e73228de8e15ae6c7ffae3 | **C0** 2026-12-24 03:29-03:34, `bash port/eenat/c0.sh`: exe port/eenat/bin_cap (md5 b24fd0ac..., ext comb10 3bffa1f tree + gow2_ee_native.cpp + gen_all `--capture-all`, no lot natives), start card CMBT11, title -> Load (state 11 = gameplay at 64.5 s) -> fullcheck FIGHT pad pattern 96-290 s; N 600 per function, >= 400 ms apart after the first 25; run dir port/eenat/c0run (log) |
| `c0menu.bin` | 154 568 891 B (46 k records) | a9eb178476181fd828b7949d5fe390cf | first try of the same run (03:21-03:26): the load screen came up after the 54 s X, so the whole run stayed in the title / load menus (menu code only; port/eenat/c0menurun, port/eenat/c0_montage.jpg) |
| `c1.bin` | 176 942 230 B (57 k records) | 53310763675cea03a860a5bd586ba554 | **C1** 2026-12-24 04:45-04:50 (eenat-CAP), `CAPBIN=bin_cap GOW_EENAT_CAPTURE_N=600 GOW_EENAT_CAPTURE_MS=400 bash port/eenat/capn.sh c1 boss:Colossus_of_Rhodes 240`: the C0 exe (hot lots only), RHOD10 start card (Colossus of Rhodes), title -> Load -> gameplay at 62 s -> PLAY 78 s -> FIGHT 102-230 s; run dir port/eenat/c1run |

Coverage of both together (`python -I port/eenat/capstat.py port/eenat/cap/c0.bin port/eenat/cap/c0menu.bin`): 174 of
190 functions captured; >= 50 records: L02 / L03 / L05-L08 / L12 / L16 all, L01 28 of 29 (0x14EE38: 0), L04 8 / 9
(0x179948: 5), L09 8 / 9 (0x1379C8), L10 10 / 12 (0x146818: 5, 0x1445E0), L11 5 / 6 (0x1559F0), L13 9 / 11 (0x227048,
0x226AF0), L14 6 / 10 (0x247BD8, 0x24EB00, 0x24E210, 0x247968), L15 10 / 12 (0x2016E8, 0x236908), L17 8 / 10 (0x1113E0,
0x10FC70), L18 12 / 14 (0x135E48, 0x11FA40); the missing ones need other routes (another level / boss / movie run with
the same exe: `C0_SECS=... bash port/eenat/c0.sh` after changing the card), or a capture whose plain dry run was
skipped every time (special address / overflow: not written).
Use: `bash port/eenat/harness.sh <lot> --replay port/eenat/cap/c0.bin port/eenat/cap/c0menu.bin` (from a lot worktree:
the absolute path `C:/Users/lovas/Claude/God Of War II/port/eenat/cap/c0.bin`).

## C1..Cn (eenat-CAP, routes beyond CMBT11)
Runs: `bash port/eenat/capn.sh <name> <route> [secs]` (route = a fullcheck item id, or `save:<L>`; exe
`port/eenat/bin_cap2` = hot + tail functions, `CAPBIN=bin_cap` = C0's hot-only exe). Coverage of the 18 hot functions
C0 lacked (records; `capstat.py ... --fns`):

| capture | 14EE38 | 1379C8 | 135E48 | 11FA40 | 227048 | 226AF0 | 1113E0 | 10FC70 | 2016E8 | 236908 | 247BD8 | 24EB00 | 24E210 | 247968 | 1445E0 | 1559F0 | 179948 | 146818 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| C0 + C0menu | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 5 | 5 |
| C1 (Colossus) | 0 | 180 | 395 | 0 | 0 | 0 | 124 | 112 | 260 | 341 | 0 | 270 | 365 | 362 | 251 | 0 | 189 | 386 |

C0 + C0menu + C1: 184 of 190 hot functions captured, all >= 50 except 14EE38, 11FA40, 227048, 226AF0, 247BD8, 1559F0 (0).
