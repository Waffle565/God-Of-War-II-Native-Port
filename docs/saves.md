# Saves: the native save store (libmc2 on host files)

The game saves through Sony's EE memory card library **libmc2 3.0.1** (recompiled with the game). Since gow2-hw1
(ext branch `gow2-hw`, 2026-11-12) the game's libmc2 calls are answered by C++ on plain host files: no PS2 card image,
no card file system code, no MC2_D page service in the save path. The card image path stays as the oracle
(`GOW_NATIVE_MC2=0`). Code: ext `ps2xRuntime/src/lib/Kernel/NativeMc2.cpp` + `include/ps2_native_mc2.h`; the
addresses are bound in `port/overrides/gow2_overrides.cpp` (`ps2_native_mc2::install`).

## Where the saves are
| | card image (before, and the oracle) | native store (now) |
|---|---|---|
| Switch | `sdmc:/switch/gow2/users/<uid>/play.mcd` (per account, docs/switch.md) | **`sdmc:/switch/gow2/users/<uid>/play.saves/`** |
| PC | `GOW_MC0=<file>`, else `disc/Mcd001.ps2` | the same path with the extension replaced by `.saves` (`disc/Mcd001.saves/`) |
| explicit | | `GOW_MC2_STORE=<dir>` |

The account choice (which `<uid>`), `GOW_MC0` in env.txt for test cards and `GOW_MC0=0` (slot 1 empty) work as before:
the store is always `<card path>.saves`, so a test card `iopn_test.mcd` gets `iopn_test.saves/`.
Slot 2 (port 3) has no card, as before (`0x81010013`).

## Store layout
    play.saves/
      entries.txt                     one line per folder slot, in card order (tab separated):
                                      folder, name, mode (hex), length, created, modified (8 bytes hex each), attr
      files/BASCUS-97481GOWII/        one host folder per card folder
        BASCUS-97481GOWII             the index file (992 bytes)
        data00.bin .. data10.bin      40960 bytes each
        static.ico, icon.sys
    play.saves.bak/                   the store as it was before the first change of the last session
Every host file holds exactly the card file's bytes. `entries.txt` keeps what libmc2 reports beside the bytes: the
slot order (GetDir lists in slot order), the mode bits (0x8427 folder, 0x8497 written file, 0x8417 new file), the
created / modified times (card clock: Japan time, binary `{0, sec, min, hour, day, month, year u16}`), the '.' / '..'
slots and deleted slots (mode without 0x8000; libmc2 reuses the first free one), so a GetDir answers byte for byte
what the card would. File sizes come from the host files.

`python -I tools/mc2store.py list <store>` prints a store; `card <image>` a card image the same way;
`cmp <image> <store>` compares them (file bytes, slot names / modes / times / order).

## What the game calls (libmc2 entry points, GoW II addresses)
`0x2B81F0` sceMc2Init, `0x2B8470` socket (port 2 = slot 1, port 3 = slot 2), and the async commands
`0x2B85B0` GetInfo (cmd 2), `0x2B8500` Format (3), `0x2B8670` ReadFile (5), `0x2B8790` WriteFile (6),
`0x2B88B0` CreateFile (7), `0x2B89A8` Delete (8), `0x2B8A90` GetDir (10, 0x38-byte entries), `0x2B8BC0` Mkdir (11);
`0x2B8F80` is the completion check behind sceMc2CheckAsync (0x2B9028) and the synchronous GetInfo (0x2B9058).
Callers: the game's card layer 0x26CBF0-0x26E028 (paths `/BASCUS-97481GOWII/...`), init from 0x1886B0.
Natively each command runs when it is issued; the check returns "finished" with its command and result at the next
poll (libmc2's worker thread, its semaphores and the SIF RPC to MC2_D are never started).
Results as libmc2 gives them (checked against the oracle): GetInfo `{type 2, formatted, free 1 KB clusters}` with
`0x81019003` (new card) once after start, `0x8101002F` while unformatted, 0 after a format; ReadFile / WriteFile return
the byte count; GetDir on a missing folder `0x81010002`; Mkdir / CreateFile on an existing name `0x81010011`.
Free clusters = 8000 (a formatted 8 MB card) - file clusters - folder slot clusters (2 slots per cluster; the root's
first cluster is in the 8000): 7474 after the game's first save, as on the card.

## Safety
- Every write goes to `<file>.tmp` and is renamed over the file (the Switch's rename does not replace: the target is
  removed first); `entries.txt` the same way after each change.
- Before the first change of a session the whole store is copied to `<store>.bak` (previous `.bak` replaced).
- A Format never deletes: an existing store is renamed to `<store>.formatted-<unix time>` first.
- `entries.txt` unreadable: the card shows as unformatted, the files stay as they are.

## Migration from a card image (automatic, read only)
At start, when `<card>.saves/entries.txt` does not exist but the card image does, the image is read (528- or 512-byte
pages, superblock, FAT, folders), every folder and file is written to `<card>.saves.tmp/`, read back and compared byte
for byte, and only then renamed to `<card>.saves/`. **The image is never written, renamed or deleted** (it stays as
the old path's card and as a backup). Log: `[mc2] migrated <image> -> <store>: N folders, M files, B bytes`.
- unformatted or missing image: nothing to migrate (unformatted card; the game offers its format, which creates the
  store);
- an image with an interrupted write pending (backup block markers set), a broken FAT chain or an unexpected size:
  not migrated; libmc2 keeps using the image for that session (`[mc2] card image not migrated: ...`), as before.
- Once the store exists the image is not read again: saves made later with `GOW_NATIVE_MC2=0` stay in the image only.

## Verification (PC, 2026-11-12, ext gow2-hw 20ce050; runs port/hw/, `port/hw/run.sh`, not in git)
Trace `GOW_MC2_TRACE=1` (every call, result, GetInfo / GetDir bytes, read / write sizes + FNV hashes), same pad
script on both paths (`r<k>+<s>:button` = seconds after the k-th `GOW_DEBUG_SAVE` request, so menu input does not
depend on the level's load time):
- Boot on a missing card, format + first save (f_ora / f_nat): identical call sequence and results (Format, GetInfo
  free 8000 -> 7474, GetDir 0x81010002, Mkdir, 13 CreateFile + 14 WriteFile); each stored file equals the last bytes
  the game wrote (FNV), on both paths. Data files differ between the two runs only where the game's own state
  differed (the save was made at another moment of play).
- Load from the oracle's card (c_ora) vs the same card migrated (c_nat_mig): identical trace including GetDir times
  and read hashes; both reach gameplay. The native-made store loads into gameplay too (c_nat_store).
- Second save into slot 2 on that card (s_ora / s_nat): identical trace; afterwards the card's files and the store's
  are byte-equal, same slots and times (`mc2store.py cmp`); the image md5 unchanged; `.bak` = the store before.

## Console check (handheld, 2026-11-12, update_hw1 = gow2-switch d3c4488; logs port/hw/con1, con2, not in git)
Test card copies only (`GOW_MC0=sdmc:/switch/gow2/hw_test.mcd` = a PC card with one save, `hw_mig.mcd` = a
console-written card with two); the users' folders hold no GoW II saves yet (only `user.txt`; backed up read only to
port/hw/user_saves_backup/2026-11-12/).
- hw_test.mcd migrated at start (`2 folders, 14 files, 529056 bytes`), save into slot 2 -> Save Complete (states
  17 -> 19 -> 20 -> 11), the slot read back on a fresh boot into gameplay (same FNV as written).
- hw_mig.mcd migrated at start, Load slot 1 -> gameplay.
- Found there: the session backup failed on the console (`fs::copy` recursive: "Function not implemented" in the
  Switch's newlib) and left `<store>.bak.tmp`; now copied file by file and a failed copy removes its `.tmp`
  (ext 9a358c6, gow2-switch a54fb81).
- The menus for scripted console saves are driven by the guest pad script (`GOW_PAD_TEST=1`, items `r1+<s>`) instead of
  the bot's timed clicks: the time from the save request to an interactive menu varies by 10-20 s on the console.
