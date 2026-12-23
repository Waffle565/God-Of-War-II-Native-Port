# GS texture / CLUT store: unchanged re-uploads and CLUT undo log (GOW_GS_TEXBK)

Agent gow2-tex, 2026-12-22. Work package C of [native-inventory.md](native-inventory.md) (item 5: "GS texture / CLUT
store decoded and bookkept on the CPU", GS thread 2.7 ms per fight frame). Ext branch **`gow2-tex`** (worktree
`ext/PS2Recomp-tex`, off gow2-rz 9e6abd0 = gow2-comb4 e0079f4 + the env-gated RZ stages; rebased on gow2-rz as asked
because it edits `gs_hw_backend.cpp`). Scripts `port/tex/` (build_sw.sh / build_bg.sh with the private WSL copies
`/root/src-tex` + `/root/tex-switch-build`, sess.sh / runcon.sh / console_hw_sess.sh for the console session).

## What the 2.7 ms are (measured, not assumed)
The plan's idea was to move texture decoding (swizzle, palette expansion) to the GPU. The console data says there is
almost nothing to decode in a fight:
- c17 (update_comb7, fight, every 5 s): `[gs-hw-cpu] tex_decodes=0 tex_revalidated=~6400 park_hits=~1200 cluts=~49 k
  clut_kept=~8 k tex_ms=~240 clut_ms=~200` (port/comb4/c17/run1b/log.txt). No texture is decoded; every texture whose
  memory was uploaded again is **revalidated by hashing** (the bytes are the same) or found parked.
- p1 GS-thread profile ([optimize-plan.md](optimize-plan.md) 1b, port/opt/p1_gsthread.txt) "textures / CLUT" 2.69 ms/f:
  BeginTransfer 0.47 (self: `invalidateBlocks` walks the whole decoded-texture map on every transfer, + dirtyBlocks),
  store LoadClut 0.46 + backend LoadClut 0.36 (two 1 KB CLUT copies and a compare per load, ~200 loads / frame),
  recordHash 0.25 + BlockHash 0.18 + cellOf 0.11 (the revalidation hashes), newRecord 0.21 + completeRecord 0.10
  (a record per re-upload), fmt 0.11, readRect 0.10 (the only "decode": CLUT source reads), ClutHash 0.09, cellRecord
  0.08; plus the record byte copies inside "memmove" (2.84, shared with other callers).

So the cost is **bookkeeping of uploads the game repeats every frame with identical bytes**, and of CLUT loads, not
decoding. A GPU decode stage would not remove it: the CPU would still copy each upload, detect what changed (the
hashes) and record a dispatch per texture, and the GPU (89 % busy at 460.8 MHz, optimize-plan.md s. 1e) would get the
decode work back plus compute -> fragment barriers. Moving the same bookkeeping to GSStage (core 3, plan #6) keeps all
of it and adds a hand-off with ordering rules (the store's state at each draw must stay in stream order); the c3
experiment showed core-3 moves give a tie in fps while the worker limits. **Chosen: remove the repeated work on the GS
thread itself**, exactly (no GPU load added, no new thread hand-off). The GPU form of item 5 stays open for the case it
was meant for (decode-heavy scenes: menus, streaming zones with real decodes), see "Not done" below.

## Design (GOW_GS_TEXBK=1)
- **Unchanged re-uploads** (`GSTextureStore::BeginTransfer` / `UploadAligned`): a host->local upload whose PSM, DBP,
  DBW, TRXPOS and TRXREG equal those of the **newest record of every block it lists** (complete, not degenerate, still
  listed in all its blocks: `findSame`, O(1) candidate = the back of the first cell's block list, then O(cells) checks)
  makes no record. Its bytes are compared against that record as they arrive (`pixelsEqual`: memcmp at the same byte
  offsets the record copy uses, 4-bit odd starts nibble by nibble). While they match, no bit of GS memory changes:
  painting the record's pixels again with the same values onto blocks where it is already on top changes nothing, and
  the pixels outside its rectangle are not written. So there is no record, no `m_gen` change (the resolved-block and
  CLUT-word caches stay valid), and `SameState()` is 1. At the first differing pixel `materializeSame` makes the record
  exactly as the old path had it at that point (same parameters, the matched prefix as its filled pixels; nothing else
  can have touched the block lists in between: only a new transfer ends this one, and `Write` materializes first), and
  the upload continues on the old path (`SameState()` 2). An upload cut short while still matching changed nothing.
- **Renderer** (`GSHwBackend::BeginTransfer` / `UploadImage` / `WriteVram`): while the store reports the transfer
  unchanged, the decoded textures over its block range stay valid and their block hashes current (`invalidateBlocks`
  / `dirtyBlocks` skipped); if it differs later, both are done right after the differing chunk, before any further
  draw. `flushPending` before the transfer and the upload log (render-target vs upload order) are unchanged.
- **Transfers that do change memory** (ext 945110f): `invalidateBlocks` walks a list of the valid textures
  (`validTextures`, node pointers into the texture map; `markValid` at the six places a texture becomes valid, entries
  dropped as the walk meets them invalid, `evictOld` removes the ones it erases) instead of the whole map (thousands of
  entries, most of them invalid); `=2` checks that every valid texture is listed (`[gs-texbk-chk] valid texture not
  listed`).
- **CLUT loads** (`storeClutWords` / `GSHwBackend::LoadClut`): the store logs each CLUT entry a load changes
  (index, before, after; at most 512); the backend's keep-batch path asks `ClutChanged()` instead of copying the
  1 KB CLUT before and after and comparing, and uses `UndoClut()` / `RedoClut()` around the flush that draws the
  pending batch with the old palette. Same results; the flush-first path is unchanged.
- `GOW_GS_TEXBK=0` (default for now): the old path, untouched. `=2` **check mode**: the old path runs (so pictures are
  the old ones) and every upload the new path would have found unchanged is verified: the resolved bytes of all its
  blocks before the upload are compared with those after it; every CLUT load's undo log is checked against full copies
  (`CheckClutUndo`). Counters every 5 s: `[gs-texbk] mode M uploads U unchanged S diverged D | clut loads L changed C
  | check: unchanged .. blocks .. bad .., clut .. bad ..`; first differences printed as `[gs-texbk-chk]`.
- The oracle image modes (`GOW_GS_MEMIMAGE=1/2`) keep the old path (`m_bkMode` forced 0).

## Exactness evidence
- **Randomized store test** `tools/gs/texbk_fuzz.cpp` (`bash tools/gs/texbk_fuzz.sh <ext worktree> [steps] [seed]`, WSL
  host g++, no game run): three stores (mode 0 / 1 / 2) fed the same random stream of uploads (11 PSMs incl. CT24 /
  4-bit / degenerate rects wider than the buffer, low-entropy bytes so equal pixels happen, random chunking incl. odd
  sizes, cut-short uploads, one-bit changes incl. the last nibble), CLUT loads (T4 / T8, CT32 / CT16, CSM1 / 2, every
  CLD), single-pixel writes, resets and ReadRect32 reads. Checked after every step: resolved GS memory (blocks 0-1023)
  of mode 1 and of mode 2 byte-equal to mode 0, CLUTs equal, mode 1's memory unchanged during every chunk it reports
  unchanged, Undo / Redo giving the CLUT before / after, ClutChanged right, the check mode's counters 0 bad.
  Results (ext a003e8b's store): seed 1 3000 steps (2108 uploads, 250 unchanged, 93 diverged, 575 CLUT loads), seed 7
  6000 steps (4189 / 694 / 262 / 1202), seed 11 6000 steps (4229 / 477 / 236 / 1168): **0 fails**, check-mode counters
  0 bad (671 + 458 unchanged uploads verified block by block). Negative control: materializeSame copying half the
  matched prefix -> 1054 fails in 1500 steps (the test sees a wrong record).
- Console check mode: session t1 below. PC oracle checks: queued (PC game runs paused by the user), see "Queued".

## Console (handheld, max clocks; package update_tex2, main 8e10f83d = ext 945110f; session 2026-12-23 05:32-06:49)
Every run ACCEPT ok, default read back c009ed51, SD left with logs / users / lang. Montage `port/tex/t2_montage.jpg`
(left TEXBK=0, right TEXBK=1): pictures correct; run1b's fight ended in a death ("SEI MORTO": its 43.1 fps is an outlier).
- **t1 check** (`GOW_GS_TEXBK=2`, port/tex/t1/run1b): 9278 uploads the new path finds unchanged verified (44572 blocks)
  **0 bad**, 1.24 M CLUT undo logs **0 bad**, no `[gs-texbk-chk]` line (valid-texture list complete).
- **t2 fps** (same package, 1b = TEXBK 0, 1x = TEXBK 1, fight gssum / texsum):

| run | fps | GSThread ms/f | clut ms/f | tex_ms / 5 s | uploads / unchanged / diverged per 5 s |
|---|---|---|---|---|---|
| 0 (1b, 1b_2, 1b_3) | 43.1 (death) / 51.1 / 51.5 = 48.6 | 20.96 / 15.58 / 16.31 | 0.87 / 0.93 / 0.93 | 223 / 288 / 287 | |
| 1 (1x, 1x_2, 1x_3) | 51.5 / 47.3 / 50.8 = 49.9 | 16.14 / 19.04 / 16.65 | 1.18 / 1.21 / 1.18 | 300 / 289 / 295 | 4388 / 258 / 2579 (and alike) |

**Result: no gain; TEXBK stays off.** Only ~6 % of the fight's uploads repeat the newest record byte for byte; ~60 % have
the same rectangle but other bytes (the game streams different textures through the same slots: the content cycles,
which is why revalidation finds earlier / parked copies), so the compare costs a memcmp + prefix copy for nothing. The
CLUT undo log is **slower** (+0.25-0.3 ms/f clut time: ~80 % of the ~170 loads / frame change the CLUT, and the
per-entry logged writes cost more than the old two 1 KB copies + memcmp). fps a tie (noise ±3).

## What would pay instead (not built)
- The revalidation cost is hashing slot contents that cycle among a few textures: hash each upload record **once while
  it is copied** (streaming hash in UploadAligned, already sequential) instead of lazily per revalidation, and key the
  texture cache by (shape, record hash) directly, skipping BlockHash / cellOf per block for single-record blocks.
- CLUT loads: keep the old copies; skip the work for loads whose source words and destination are equal to a recent
  load (cache keyed by the CLUT source's per-block write generation, not the global m_gen that every upload bumps).

## Not done / next
- The GPU form of item 5 (raw upload records in a GPU buffer, decode / CLUT expansion in a compute or fragment stage)
  only pays where textures are really decoded (menus, streaming zones: `tex_decodes` > 0); fights have none.
