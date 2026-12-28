# Full check: every level, boss fight and movie (port/fullcheck/)

One script runs the whole game item by item on the PC build, compares with PCSX2 where both can start the same way,
and writes one report: `port/fullcheck/report.md` (table) + `port/fullcheck/index.html` (montages PCSX2 | port |
diff x4). Agent gow2-fullcheck, 2026-11-28. PC only (a console mode is not built: console runs belong to the agent
that owns the console).

## Inventory (port/fullcheck/inventory.py -> inventory.json, from the game data)
| list | count | source |
|---|---|---|
| levels | 122 (ATLAS 7, BOG 19, CMBT 21, FREE 3, ISLE 16, PAL 20, PEGA 12, RHOD 13, SPIR 10, ZEUS 1) | every GODOFWAR.TOC WAD that is not a resource WAD (`R_*`); CMBT* / FREE* are the bonus arenas (Challenge of the Titans / arena) |
| levels with a start locator | 109 | the level WAD holds an `ESC_gostart` entity (cardlevel.py --start); the 13 without: ATLAS250, ISLE13, PEGA10 / 30 / 35 / 40 / 60 / 70 / 79, RHOD20, SPIR15 / 37 / 38 |
| boss fights | 17 (+ Prometheus, a scene) | resource WADs of boss creatures (`BOSS_RES` in inventory.py: R_ name -> boss), placed in the level WADs that name the creature (`CRT_<X>` strings): Colossus RHOD10, Dark Rider PEGA70 / (griffin) PEGA30 + PEGA79, Theseus ISLE20, Barbarian King BOG245, Euryale SPIR37, Perseus ISLE47, Icarus BOG220 / 225, Kraken PAL17, Lakhesis + Atropos SPIR20, Sisters SPIR40, Zeus ZEUS10, Zeus (Blade of Olympus) RHOD50, Cerberus Breeder BOG45 |
| movies (FMV) | 43 | every `*.PSS` in the TOC; the level that plays each = the level WADs whose script strings name it (`8:<Name>`), all but INTROHUD found |
| in-engine scenes | 296 cut-scene cameras in 67 levels | the `CAM_CC*` / `CAM_CamCC*` camera entities of the level WADs (the game's cut-scene cameras: CCHandReveal, CamCCLavaRoomIntro, CamCCCerbusIntro, ...); one scene can use several |

Data fix found on the way: `port/cmp2/toc.py` read every layer-1 file as empty (TOC table words >= 10,000,000 are
`10,000,000 + sector` in PART2.PAK). That is why gow2-cmp5 found "no ESC_gostart" in PAL*, SPIR*, ATLAS*, ZEUS10:
those WADs were never read; 59 more levels have one.

## Reaching each item
- **Levels with a start locator**: a card copy from `port/pcsx2cmp/cards/rhodes.ps2` with `cardlevel.py <Level>
  --start` (cards/st_<LEVEL>.ps2): the save's level name + the hero matrix of `ESC_gostart`; the load flow of
  docs/pcsx2-compare.md (title -> Load -> slot -> X) starts the level in both the port and PCSX2.
- **Levels without one**: `GOW_WARP=<LEVEL>` (new test hook in port/overrides/gow2_overrides.cpp, env-gated,
  source port/fullcheck/tools/warp_hook.cpp): from gameplay of the Rhodes card, the game's own level-script builtins
  LoadForWarp(level) / Warp() (script VM builtin dispatcher 0x1D99D0, ids 4 / 5, jump table 0x2EC4A0, the same ids as
  GoW1's 0x1AFAD0) load the level next to the current one and jump Kratos to its warp point (0x1DD180 "Jumping to
  warp point"). Warp state 0x2D8484 slot / -1, 0x2D8488 loaded, 0x2D848C requested, 0x2D84D8 due (0x1DD038; Warp()
  is repeated until the load is done). Both builtins need a hero `*0x2D8734` with health (+0x178) > 0. At the
  arrival `[gow2-hero]` logs the hero record 0x3357E0 (= the save's block A); `cardlevel.py --matrix` writes it into
  a card (cards/st_<LEVEL>w.ps2), so PCSX2 and a second port run start there from a card.
- **Bosses**: the boss's level from its card (or warp) with 100 s of scripted fighting (walk, square / triangle).
  The level start is not always the arena; the notes say what the captures show.
- **Movies**: `GOW_MOVIE=<NAME>` (same hook): 2 s into gameplay of the Rhodes card, the script builtins' movie queue
  0x1DD438(name, flag) (name -> 0x36AAB6; the checkpoint loader 0x1DD6E0 opens it through 0x190B40), with
  `GOW_MOVIE_NOW=1`. Port only: a movie compare with PCSX2 needs the same trigger there (no PINE call).
- **In-engine scenes**: not triggered one by one (their triggers are level-script events); a scene counts as run when
  its level ran and it plays at the level start. A per-scene trigger needs the script entity's event.

## What is checked per item (fullcheck.py, runs/<item>/)
- Port run (`run_port.sh`, runner `port/fullcheck/bin` = ext gow2-full = gow2-sh 24ceed4 + the hook, the Switch
  default's mesh mask 0x3FFF35, silent, background window, scripted pad only): load flow, 8 idle captures 62-76 s,
  then scripted walking / attacks and 5 more captures. Process watched every 2 s. At the end only that run's own exe tree is
  killed (by Windows pid; before gow2-iopnat3's fix every fullcheck-bin runner was, which killed the other PC lock slot's
  run: `CRASH exit 1 at <s>`, see [play.md](play.md) "Two slots and fullcheck's runner kill").
- CRASH: early exit or a crash line in the log (unhandled exception, missing branch target, assert, abort). HANG:
  the fps log (GOW_FPS_LOG=5) stops > 25 s before the end, fps < 1, or every capture identical. UNREACHED: gameplay
  state 0xB never reached, or the warp never arrived. DIFF: PCSX2 best-frame mad > 9 (median over its 6 frames, each
  against the best of the port's idle captures, +-3 px shift) or a tee difference. Every DIFF montage is looked at by
  eye (the `review` notes in state.json).
- Counters: fps (mean / min after 60 s), the GPU-mesh CPU-fallback batches (`[gs-hw-mesh] ... cpu batches`), every
  log line kind matching error / fail / unknown / missing / declined / fallback ... (numbers masked), and the kinds
  not seen in the RHOD10 reference run are listed in the report ("new log kinds").
- PCSX2 (`port/pcsx2cmp/pcsx2seq.py`, Null audio backend, no focus, own process tree): same card, same load flow, 6
  frames 2 s apart after gameplay starts (runs FC_<item>).
- Tees (items `tee:<LEVEL>`, 8 levels): GOW_GPU_MESH_TEE=1 with and without GOW_GS_HW_RAWCPU=1, `port/gpu13/teediff.py`.

## Running it
    python port/fullcheck/fullcheck.py run            # everything still without a result (resumable)
    python port/fullcheck/fullcheck.py run --quick    # regression subset (QUICK in fullcheck.py, ~16 items)
    python port/fullcheck/fullcheck.py run --only 'level:PAL' --redo --no-pcsx2
    python port/fullcheck/fullcheck.py report         # report.md + index.html from state.json
Build the runner: `port/fullcheck/pcbuild.sh` (worktree ext/PS2Recomp-cmp, branch gow2-full). The hook is in
port/overrides/gow2_overrides.cpp; `tools/insert_hook.py` re-inserts tools/warp_hook.cpp into a fresh copy.
Tools: `tools/elfref.py` (code references / callers of an EE address or string), `tools/dis.py` (capstone).

## First full run (gow2-fullcheck, 2026-11-28; in progress when handed off)
Runner = gow2-sh 24ceed4 (the console default's PC code, no GS mipmapping) + the hook. State / report:
port/fullcheck/state.json, report.md, index.html; my per-item review notes are the `review` fields
(port/fullcheck/triage_notes.txt has the raw notes). At hand-off ~32 of 207 items were done (all quick-subset items,
ATLAS*, BOG*, CMBT11..21); the run continues item by item (resumable).

What was found so far:
1. **BOG80: the temple light shaft is missing** (PCSX2 mad 10.3). It is a mipmapped draw (TEX0 0x34a0, MIPTBP1
   level 1 at 0x3844, LOD 2.9..3.5), the same case as Pega50's dust: the gow2-cmp5 mip fix (ext a238fbd + 527fbea,
   runner port/fullcheck/bin_c5) draws it, mad 10.3 -> 5.1 (shots/mipfix_BOG80.jpg). The fix is merged on gow2-spr2
   (1387164) but not in gow2-sh / the console default: **merge it into gow2-sh**.
2. **CMBT12 (arena): sky and sea much darker, the lava glow under the two arena grates missing** (mad 11.0). Not
   mipmapping (bin_c5 unchanged, no `[gs-hw-mip]` draw). Lead: the glow / bloom chain (the same family as Pega50's
   darker floor after P#84..98, pcsx2-compare.md "Still open"); next: PCSX2 GS dump + replay of one CMBT12 frame
   against the port's RT dumps (pcsx2-compare.md "Draw-level comparison").
3. **Port hangs at level start (PCSX2 fine)**: ATLAS240 (after state 0xB at 59 s: no more pad reads / frames),
   BOG10 (during the load, state 9), BOG20 (after the load). BOG20 is intermittent: two reruns with
   GOW_THREAD_WATCH ran normally; in the hung run the EE main thread was "running" (not waiting) with scattered live
   pcs (sub_00186D38, sub_00277200, sub_00186C48, sub_0018ADD0 ...): a busy loop or a race, not a deadlock on a
   semaphore. run_port.sh now always sets GOW_THREAD_WATCH=15 so the next hang logs its EE pcs.
4. PAL17 (= the Kraken boss level) starts static: Kratos stands without HUD and nothing moves with input; PCSX2's
   idle frames are identical (also the black sky), so most likely the start locator is a scripted waiting point;
   PCSX2 with input was not tried.
5. Explained / not bugs: BOG225 and RHOD10 (animation and enemy phase), PEGA50 (the known mip dust + glow floor).

Reach notes: GOW_WARP works (PEGA10 warped in 0.9 s: Pegasus flight). A card with only the level name (PEGA10 +
the Rhodes matrix) is not a valid start (both PCSX2 and the port show a "Menu 1065353216 Yes / No" prompt), so the
13 levels without a start locator are port-only. 0x3357E0 is the save's copy of the hero record, not the live
object (it keeps the pre-warp matrix). Boss levels start at the level start (BOSS_SPOT in fullcheck.py moves Kratos
to an ESC_go<entity>'s position for Barbarian King, Perseus, Cerberus Breeder; RHOD10 `colsustest` made Kratos fall
and die). Movies: GOW_MOVIE plays them (COLOSSUSEYE, DEATHKRAKEN seen in the captures).

## Final result of the full run (gow2-fullcheck5, 2026-11-29)
All 190 items + 8 tees ran (report: port/fullcheck/report.md / index.html, `review` notes in state.json). Runners: items
1-96 `bin` (gow2-sh 24ceed4), the rest `bin_rc2` (gow2-full b699a26); the hang / crash items were rerun on `bin_fx`
(gow2-full c9f467b, the RPC-pool fix), then `rejudge` + `report`.

| kind | items | PASS | DIFF | CRASH | HANG |
|---|---|---|---|---|---|
| level | 122 | 106 | 15 | 1 | 0 |
| boss | 17 | 15 | 2 | 0 | 0 |
| movie | 43 | 40 | 0 | 0 | 3 |
| tee | 8 | 8 | 0 | 0 | 0 |

- The RPC-pool fix (c9f467b) cleared every level hang: RHOD50 + boss Zeus_Blade (now DIFF only for the opening-scene
  camera phase, mad 10.0 / 10.5), ATLAS240, BOG10, BOG20 PASS, and PEGA60 PASS warped from the Rhodes card (its
  earlier garbage-VIF break was the same corruption, not a warp artifact).
- DIFF, explained: CMBT12 / 22 / 32 / 42 / 62 / 72, FREE12 (bloom As / FIX > 128, fixed on gow2-full, items ran before
  the fix), PAL95 (FIX > 128, b699a26), BOG80 (mip fix a238fbd + 527fbea, not on the runner), CMBT43 (per-run fog
  state), BOG225, ISLE15, RHOD15, RHOD45, RHOD50, Zeus_Blade, Icarus (animation / camera phase).
- Open: PEGA40 crash on the forced warp (JALR 0x1859c8 -> 0xf604fc07, also on bin_fx; no start locator, probably not
  directly enterable). Movies DEATHICARUS, MIRRORPROTECT, SUMMONLAVAGEYSER (and ITEMEARTHQUAKE once) hang when
  GOW_MOVIE forces them at 61.5 s in the Rhodes card's context: GIF-path chain tags with the SPR flag and garbage
  addresses (7704bf04 / 1f4b24ed), fps < 1, on bin_rc2 and bin_fx alike. Hook context or a real movie-path bug: not
  decided (movies are port-only, no PCSX2 compare). **Both settled by gow2-ram, see "Movie HANGs and PEGA40" below:
  the movie HANGs were a judge false positive (no hang), PEGA40 is entered only from its neighbours.**
- Cleaned up: port/fullcheck/cards (941 MB; regenerate with cardlevel.py, `fullcheck.py run` re-makes missing ones),
  the item run folders (kept: runs/h50a, runs/h50a_bad.bin, runs/d5/sheet.jpg), port/pcsx2cmp/runs/FC_* /
  D_PAL95 / D_CMBT12, bin, bin_np*. Kept until the merge: bin_rc2, bin_fx. `rejudge` needs the run folders, so it
  cannot be repeated for the deleted items.

## Fixes on the runner branch (ext ext/PS2Recomp-cmp, branch gow2-full; not in gow2-sh / the console default)
| fix | ext commit | what | verified |
|---|---|---|---|
| bloom As > 128 | 5ebd617 | GS blend factor C = As is As / 128 up to ~2; the port clamped it at 1 (dual-source factor + GL blend). RT-textured C = As batches (CT24 / CT32) whose alpha can exceed 128 take the shader blend; raw batches of that state are CPU-converted (the bloom composite is raw). `GOW_GS_HW_ASHIGH=0` off | CMBT12 mad 11.04 -> 3.63, CMBT22 11.49 -> 3.68, PEGA50 unchanged; tees 121 / 121 equal with and without RAWCPU |
| RT CLAMP-mode sprites | c28daa0 | a sprite textured from a colour render target in CLAMP mode (WMS / WMT = 1) keeps its sampled texel range inside [0.5, TW - 0.5] x [0.5, TH - 0.5]. The port's target texture is often larger than TW x TH (the target holds the buffer at another FBW), so GL's clamp-to-edge did not reach. The CMBT bloom upsamples its 128 x 128 blur (tex 0xF00, TW = TH = 128) with u, v 1..129 (PCSX2 replay draw #98): the port read the neighbouring buffer -> a red / green stripe at the frame's right and bottom edges. `GOW_GS_HW_RTCLAMP=0` off | CMBT12 3.63 -> 3.48, stripe gone (shots/rc_CMBT12.jpg); tee rc_tee_r1 121 / 121 equal |
| blend FIX > 128 | b699a26 | C = FIX with FIX > 128: the GL constant colour was clamped at 1 (`min(fix / 128, 1)`). The bloom downsample of most levels is Cs * FIX with FIX 254 (PCSX2 replay of PAL95, draw 00092: frame 0x100 -> 0x1300): the glow lost half its light and the whole frame came out ~11 luma darker than PCSX2 (PAL95: 87.5 vs 100). CPU batches of that state take the shader blend (exact GS arithmetic). `GOW_GS_HW_FIXHIGH=0` off | PAL95 mad 11.24 -> 3.67 (luma 101 vs PCSX2 100), PEGA50 5.45 -> 2.75 (the "darker floor after the glow chain" of pcsx2-compare.md), CMBT12 3.47, PAL90 3.94 -> 3.42; tees rc2_tee_r1 / r0 121 / 121 equal |
| RPC pools out of game RAM | c9f467b | the runtime's RPC packet / dummy server descriptor / TLS / boot-mode pools moved from 0x01F00000 (GoW II level data) to the EE kernel area 0x30000; fixes the RHOD50 / Zeus Blade VIF1 hang (see Findings of the second part) | RHOD50 d5 / d6 no garbage VIFcodes, scene into gameplay; tees fx_tee_r1 (RAWCPU) / fx_tee_r0 121 / 121 equal |
| GS mipmapping | a238fbd + 527fbea (gow2-cmp5) | draws mipmapped textures (BOG80 light shaft, PEGA50 dust) | BOG80 10.3 -> 5.1 |
Runner with all three (ext b699a26): `OUTBIN=bin_rc2 bash port/fullcheck/pcbuild.sh` (bin_rc = without the FIX fix); checks: `port/fullcheck/rcverify.sh` (idle
captures of LEVELS + the Rhodes tees), `rcvar.sh <bin> <LEVEL> <run> [ENV=..]` (one diagnostic run), `rccmp.py <LEVEL> <run>..`
(mad against the item's PCSX2 frames, montage shots/<run>.jpg). **To merge into gow2-sh: 5ebd617, c28daa0, b699a26, c9f467b (gow2-full), a238fbd + 527fbea (mip).** Runner with the RPC fix: `bin_fx` (c9f467b).
The full run used `bin` (gow2-sh 24ceed4 + hook) for its first 96 items and `bin_rc2` for the other 94
(port/fullcheck/runner_rc2_items.txt).

CMBT43 (forest arena "darker, green light weaker"): not a port bug. Its brightness differs from run to run but stays
constant within a run (idle-capture mean luma, port runs 67.7 / 72.6 / 73.9 / 75.1, PCSX2 69.6): some per-run state of the
arena's fog / light. The GPU-mesh tee on CMBT43 (rc_tee43, 7 shots) is 0 differ; the GOW_GPU_MESH=0 run (mad 8.0) was only
a bright run.

## Findings of the second part (gow2-fullcheck4, 2026-11-28 / 29)
Reviews of every non-PASS item are the `review` fields in state.json (raw notes: port/fullcheck/review4.txt).
- **RHOD50 hang: fixed (gow2-fullcheck5, ext gow2-full c9f467b).** ~5 s into the level's opening scene (also
  boss:Zeus_Blade_of_Olympus, same start; every run, also on `bin` = the console default's code) the VIF1 parse hit
  garbage codes (`[vif1] unhandled VIFcode opcode=2c / 28 ...`) and the EE main thread then waited forever at 0x186e94
  for `*(0x2E8104) != 1` (a completion flag the lost VU / GS work never clears). Not a miscompile and not a VIF size
  rule: the REF packet at 0xE6FCA0 (tag 257; the stream offset of a tag's data = sum over the earlier tags of 8 + qwc *
  16, the 8 = the tag's upper VIFcodes) was correct up to 0xE7015F, where 0x150 bytes of 989snd's EE command buffer
  (0x339D40: count word, then records `cmd 0x4c, size 0x1c, 'DPMS'` = SMPD plugin calls) had been copied over the V4-8
  colours, byte-shifted. The writer: the runtime's sceSifCallRpc (Kernel/Syscalls/RPC.cpp) copies the send buffer to
  `server->buf` of the client's server descriptor; for IOP servers that is a dummy descriptor the runtime allocated in
  guest RAM at **0x01F10000** (with its RPC packet / TLS / boot-mode pools at 0x01F00000-0x01F31000). GoW II keeps level
  data there (RAM dumps: the descriptor at 0x1F10200 held vertex words; its `buf` read 0x800F0F0D in one dump and
  0x00E7015F in the next), so every 989snd call copied the command buffer to wherever that data pointed and wrote the
  descriptor fields (client, rpc_number, recvbuf, rsize, ...) into the level data. Fix: the four pools moved into the
  EE kernel area 0x30000-0x61000 (zero in all GoW II RAM dumps; the game cannot use kernel RAM). Verified: RHOD50
  runs d5 / d6 (bin_fx) 0 unhandled VIFcodes, all 13 captures, the scene plays into gameplay (runs/d5/sheet.jpg);
  descriptors now at 0x40000 with `buf` 0. How it was found: `GOW_RAMDUMP` around the hang + the dump's bytes
  matched against the command buffer; `GOW_EEW_WATCH=<lo>:<hi>` (IOP-side writes into an EE range) and the
  `[rpc-fallback]` log ruled out the IOP write and RPC fallback paths. Debug runs: port/fullcheck/h50dbg.sh.
  BOG20's earlier intermittent hang stopped in the same wait loops (sub_00186D38 / sub_00186C48): most likely the same
  corruption (what lies at 0x1F10000+ differs per level and per moment, so it only hurts when live data is there);
  not provable, it never reproduced.
- ATLAS240 / BOG10 / BOG20 level-start hangs: not reproduced in 18 reruns (runs hang_*, GOW_THREAD_WATCH=15).
- Warp-only levels: PEGA60 broke (garbage VIF codes, 5520x2 frames, fps 0.5) only when warped from the Rhodes card
  (Kratos on foot); warped from the PEGA50 card (Pegasus flight) it runs at 59 fps: a warp-context artifact. PEGA40
  crashes on the forced warp from both cards (JALR through a garbage vtable): probably not a directly enterable level;
  unverifiable without the natural route.
- Timing noise (same scene, animation / random phase): BOG225, Icarus (QTE poses), ISLE15 (sea / clouds), RHOD15
  (caustics, bubbles), RHOD45 (scrolling energy texture), RHOD50 / Zeus_Blade (opening scene camera), CMBT43 (per-run
  fog / light state).
  ISLE15's comb10 run.log line "[gs-hw] mesh program (stage family 31) link failed ... too many instructions" (gow2-isle15,
  2026-12-24) is not new and not ISLE15's: every comb10 log (68/68) and 59/60 comb8 logs have it (comb8 has no ISLE15 record:
  results.txt "comb8 -"). meshReady() first links the all-kinds mesh stage (kMeshFamAll = 31), which NVIDIA GL cannot assemble
  since gow2-sh (docs/gpu-mesh.md s.12, ext 0c7ef12, 2026-11-22), then uses family 0's stage for kMeshUber ("GPU mesh path
  ready" follows): nothing is lost on PC (all-kinds is only GOW_GPU_MESH_FAMVS=0's). deko3d: uam builds the all-kinds stage
  (502 KB, tools/switch/dk_shaders.py), no such limit. Possible cleanup: skip the all-kinds attempt when meshFamVsOn().
- Fixed on gow2-full (see above): the CMBT / FREE sea-arena bloom (As > 128 + edge stripe) and the global bloom
  darkening (FIX > 128, PAL95 and most levels).

## Movie HANGs and PEGA40 (agent gow2-ram, 2026-11-29)
- **The four movie HANGs were not hangs.** Rerun on bin_ram2 (gow2-ram 318391f) and on bin_fx (c9f467b), forced the
  same way (port/ram/seq1.sh / seq2.sh, runs in port/ram/runs): DEATHICARUS, MIRRORPROTECT, SUMMONLAVAGEYSER and
  ITEMEARTHQUAKE play to the end in the Rhodes card context (rh_*, rh_*_fx) and in their own levels (BOG225 / SPIR20 /
  PAL80 cards: m_icarus / m_mirror / m_lava), then return to gameplay (MIRRORPROTECT: 55 fps after it). The movie
  loop runs at 30 iterations / s throughout. The two signatures the reviews took for a hang are normal: (1) the 20
  `[dma] chain tag with SPR flag` lines (7704bf04 / 1f4b24ed; the log stops at 20) appear at every movie start, also
  in the movies' own levels; (2) the first `[gow2-fps]` line after a movie averages over the movie's span (the game
  loop stops while the movie loop owns the frame), so every movie that ends inside the 116 s run logs fps < 1 (0.2-0.9)
  -> `judge` returned HANG; movies still playing at the end print no fps line ("paused", PASS). Fixed in
  fullcheck.py: for movies, fps < 1 is a HANG only if the last captures are frozen. ITEMEARTHQUAKE "hung on bin_rc2,
  passed on bin_fx" = whether the movie ended before the kill.
- **PEGA40 is entered from its neighbours only.** Its name appears in no level script except PEGA35's and PEGA42's
  (scan of all level WADs; PEGA40 itself loads PEGA42 / PEGA60): the Pegasus chain RHOD50 -> PEGA10 -> 30 -> 35 -> 40
  -> 42 / 60, all without a start locator up to PEGA42. Warped from the PEGA42 card it arrives in 1.8 s and runs
  (cave, Kratos on foot, 48-59 fps, no errors) on bin_ram2 and on bin_fx (runs p40, p40_fx42); warped from the Rhodes
  card it crashes at the warp request on both (JALR 0x1859c8 -> 0xf604fc07, runs p40_rh, p40_fxrh), as from PEGA50
  before. A warp-context artifact of the test hook (the level expects its neighbour's state), not a port bug.

## IRX-code check, RHOD50 / Zeus in QUICK (gow2-comb4, 2026-12-22)
Every item now runs with `PS2X_IOP_NATIVE_STATS=1`; `parse_log` sums the windows' `compiled <module>=<n>` and keeps the
`[snd989-batch] stops:` lines, and `judge` returns **IRXCODE** when any IOP IRX code ran: the PC build silently runs
compiled IRX code where the Switch build has none and hangs (update_comb3's Load from the menu: SMPD 0x7958,
[runtime-ram.md](runtime-ram.md) last section). Every level / boss / tee item starts with a Load from the main menu, so
the suite is also the Load check. QUICK gained level:RHOD50 and boss:Zeus_Blade_of_Olympus (the c9f467b hang site).

## VU1 decline check (gow2-vu1vis, 2026-12-22)
A VU1 run the packet path declines is skipped on the Switch (no VU1 interpreter there since PS2X_ORACLES=OFF,
[native-inventory.md](native-inventory.md) items 3 / 4): a batch not drawn. The runtime prints `[vu1-decl] runs <n>
declined <d> window <w> | k<kind>.r<reason>:<runs> ...` every ~5 s (0 too) and, for the first 32 declines and the first
of every kind.reason, `[vu1pkt] run declined #<n>: kind .. reason .. pc .. top .. itop .. dpc .. entry .. h216 .. h288 ..`
(dpc: the native code's decline pc; for kind 1 = the header's entry, which no known program matches). `parse_log`
takes the larger of the last `[vu1-decl]` total and the highest `#<n>` (`vu1decl`, -1 for a build without either line),
`vu1decl_by` per kind.reason and the first lines; `judge` returns **VU1DECL** after CRASH / HANG / IRXCODE when it is
above 0. The report's coverage table has IRXCODE / VU1DECL columns. The state.json of the 190-item run (2026-11-28,
before the judge) has two such items in its suspect lines: level:ATLAS235 (kind 1 reason 30 in the run.log of
port/mipmesh/runs/mc_ATLAS235) and level:PEGA35 (its run.log is gone: kind / reason unknown).

## comb8 partial suite 2026-12-23 (retired; gow2-fc10)
The full suite on comb8 (`ONLY="5 6" bash port/comb8/pcq.sh`, exe port/comb8/bin 3200207a copied to
port/fullcheck/bin_comb8, shared port/fullcheck/state.json + runs/) ran 09:24-13:54, was suspended by the coordinator at
item 51 of step 6 (level:ISLE08 in its lock wait, no result) and was then retired with the PC manager's agreement: the
full suite runs on comb10 instead (port/fc10/, below). gow2-fc10 killed its process tree (pcq.sh wrapper, nice, python
fullcheck.py, the ISLE08 lock bash; the runner had already gone) and gow2-pcq3's two waiters port/pcq3/chain.sh /
chain2.sh (whose BOG / UNREACHED reruns therefore never ran). pcq.sh never reached its end; gow2-pcq2 then saved the
whole state as port/comb8/full_state_partial.json and restored port/fullcheck/state.json from port/comb8/state_before.json
(the 2026-11-28 / 12-22 results again).
Saved in **port/fullcheck/results_comb8_partial/**: `comb8_items.json` (the 58 records with t >= 2026-12-23 09:23: 8 of step 5 + 50 of
step 6; tracked; the comparison base of the comb10 watcher); git-ignored: `pcq_6.out` / `pcq_b.out`, `state.json` (the
whole state at the kill, = port/comb8/full_state_partial.json),
`runs/<item>/` (run.log, exit.txt, shots; also the partial level_ISLE08), `shots/<item>.jpg` montages.

Step 6 alone (50 items): 34 PASS, 4 DIFF, 1 IRXCODE, 3 CRASH, 8 UNREACHED.

| result | items |
|---|---|
| PASS (38) | step 5: ATLAS235, PEGA50, Colossus_of_Rhodes, tee:SPIR40; step 6: ATLAS210 / 220 / 230 / 240, BOG05 / 10 / 20 / 210 / 215 / 220 / 245 / 250 / 30 / 35 / 40 / 45 / 70 / 75 / 90, CMBT11 / 12 / 13 / 21 / 22 / 23 / 31 / 32 / 33 / 41 / 42 / 51 / 52, FREE11 / 12 |
| DIFF (6) | RHOD50 mad 12.0, Zeus_Blade_of_Olympus 9.6 (known animation phase), ATLAS247 12.5, BOG225 14.4, CMBT43 14.4, CMBT63 10.0 (all in the DIFF range before too) |
| IRXCODE (3) | PEGA10 / PEGA35 (989nomid 187, smpd 87), ATLAS250 (131 / 34): the SMPD loader error paths, native since gow2-iopnat3 (PEGA10 / 35 PASS on comb10; ATLAS250 per gow2-iopnat4) |
| IRXCODE on comb10 (fc10, 5) | PEGA30 / Dark_Rider_Griffin / SPIR37 / SPIR38 (4ac8 bank 0 / -1) and Zeus_Blade_of_Olympus (2ea0 eviction): native on ext gow2-irxfix, PASS x4 + Zeus DIFF (as comb8) with IRX 0 on its PC exe ([iop-native.md](iop-native.md) gow2-irxfix) |
| CRASH (3) | BOG80 / 85 / 87 `exit 1 at 64-74`: the old run_port.sh cross-kill (fixed by gow2-iopnat3), not a game crash |
| UNREACHED (8) | CMBT53 / 61 / 62 / 71 / 72 / 73, FREE13, ISLE06 (states [0, 8, 1, 3]): load-induced (11:50-13:50 the PC ran 2-3 game runs + MSVC builds, free RAM 1-5 GB), all reached gameplay in earlier runs: unconfirmed, as the CRASHes |
| not run (132 of 190) | ISLE08 onwards in item order (ISLE*, PAL*, PEGA* other than 10 / 35 / 50, RHOD* other than 50, SPIR*, ZEUS10, the other bosses, movies, the other tees) |

## comb10 full suite (port/fc10/, gow2-fc10, prepared 2026-12-23; runs only on the coordinator's / PC manager's go)
All 190 items on the comb10 PC exe (port/comb10/bin md5 5de768c2, copied to port/fullcheck/bin_fc10 so its processes are
told apart by exe path), Switch defaults by env (GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1), silent, no
host pad, background window, own state FC_OUT=port/fc10/fc (the comb8 results are untouched).
- `port/fc10/run.sh`: one item at a time (`fullcheck.py run --only ^<item>$ fc10`, fullcheck order), state saved after
  every item, resumable (restart = first item without a result). Each game run (port and PCSX2) through
  port/hw/pc_lock.sh with PC_LOCK_SLOTS=1 (a slot only while no other ps2EntryRunner runs) and PC_LOCK_MINRAM_GB=5; before
  each item it waits while Windows free RAM < 6 GB (FC10_MINRAM_GB; run_port.sh's own refusal threshold, so the 5 GB rule
  holds) or C: < 12 GB. BelowNormal: start.sh starts it at BelowNormal (children inherit), lowprio.ps1 re-applies it to
  the runner. FC_P2REUSE=1 (new in fullcheck.py): the PCSX2 frames of port/pcsx2cmp/runs/FC_<run> are reused when there
  (60 of them on 2026-12-23), else PCSX2 runs. An item whose run spanned a pause (pause.log) is dropped and redone (its
  wall-clock timings are broken); at most 3 attempts, then `fc10.py giveup` records UNREACHED. Log port/fc10/progress.txt
  (START / END / WAIT / REDO, FC10_DONE or FC10_STOPPED), fullcheck output port/fc10/run.out, report
  port/fc10/fc/report.md + index.html.
- Commands (from any shell; tested on dummy process trees, not on the game):
  start `bash "C:/Users/lovas/Claude/God Of War II/port/fc10/start.sh"`;
  pause `powershell -NoProfile -File "C:/Users/lovas/Claude/God Of War II/port/fc10/pause.ps1"`;
  resume `powershell -NoProfile -File "C:/Users/lovas/Claude/God Of War II/port/fc10/resume.ps1"`;
  stop `powershell -NoProfile -File "C:/Users/lovas/Claude/God Of War II/port/fc10/stop.ps1"` (stop between items
  instead: create port/fc10/stop.req). pause / resume use NtSuspendProcess / NtResumeProcess on the suite tree of
  sel.ps1 (command lines port/fc10/run.sh, fc10/lowprio.ps1, `fullcheck.py run ... fc10`, port/fc10/fc/runs paths, exe
  bin_fc10, plus all Windows descendants); a second pause while paused is refused (paused.txt).
- Watcher `python port/fc10/fc10.py watch`: every 30 s each newly finished item -> port/fc10/results.txt (`<item>
  comb10 <status> comb8 <status> | notes | run.log`); an item that PASSED in the comb8 partial suite
  (results_comb8_partial/comb8_items.json) and is not PASS on comb10 -> an ALERT line in port/fc10/alerts.txt and on
  stdout at once; ends after FC10_DONE / FC10_STOPPED.
- Start gate (coordinator 2026-12-23, conditional go): `port/fc10/gate.sh` (started detached 21:53, 10 h cap) runs
  `gate.ps1` every 5 min and starts the suite + the detached watcher (port/fc10/watch.out) after two CLEAR checks in a
  row: gow2-trim2's PC work over (no port/trim / PS2Recomp-trim process, no trim runner, no cl / MSBuild / link / cmake,
  no trim pc lock), no disk cleanup (d2tool.py, disk-list / disk-d2, robocopy / xcopy, cp / rsync / mv to D:), Windows
  free RAM >= 8 GB. Log port/fc10/gate.out (GATE_STARTED / GATE_TIMEOUT).
- larp.exe rule (coordinator 2026-12-23): gate.ps1 is BUSY while the user's game larp.exe runs (and while
  port/fc10/hold.req exists); `port/fc10/larpguard.ps1` (started detached 23:43) pauses a running suite at once
  (pause.ps1) when larp.exe appears and resumes it (resume.ps1) after larp.exe has been gone for 5 min, only if it paused
  it itself (guard_paused.txt); log port/fc10/larpguard.log. Tested on a dummy tree with a fake larp.exe.
- **Runner windows on DISPLAY2** (user 2026-12-24: runner windows only on the second monitor, never focus):
  `GOW_WINDOW_DISPLAY2=1` (exported by port/hw/pc_lock.sh, so every locked run gets it) in ext gow2-comb10 **3bffa1f**
  (ps2_runtime.cpp window setup: created hidden + unfocused as GOW_WINDOW_BACKGROUND, no shrink to the primary monitor;
  ps2_pad_rumble_win.cpp `gowPlaceWindowDisplay2Win32`: finds \\.\DISPLAY2 with EnumDisplayMonitors, SetWindowPos onto
  its top-left corner while still hidden, then ShowWindow SW_SHOWNOACTIVATE and HWND_BOTTOM with SWP_NOACTIVATE; no
  DISPLAY2 -> stays hidden, log `[gow-window] ...`). The captures (gow_pad_test_<n>.ppm) come from the GS frame copy
  (GS::copyLatchedHostPresentationFrame), not from the screen, so hidden / second-monitor windows capture the same.
  port/comb10/bin rebuilt (md5 **138e34cf**, peak build RAM 0.97 GB), copied to port/fullcheck/bin_fc10; run.sh checks
  that md5. Live check `port/fc10/wintest.sh` (2026-12-24 01:30, alone under the lock, `port/fc10/winwatch.py` hidden
  poller every 15 ms): two fresh runner processes started as fullcheck starts them (boot 15 s; Load of st_RHOD10 ->
  gameplay state 11 at 58 s, 58-60 fps, 2 non-black captures): both windows visible for the first time already at
  (-2560,0)-(-624,1119) inside DISPLAY2, 0 foreground changes (Chrome with the user's video stayed foreground), 0 console
  windows, GPU (whole card, incl. the video) mean 22 %, gameplay 35-42 %, one 1 s sample 84 % at the level load. Audio:
  GOW_AUDIO_OUT=0 (volume 0, ps2_audio.cpp:306), not measured at the mixer. PCSX2 (port/pcsx2cmp/pcsx2drv.py:127-155)
  still opens its windows with SW_SHOWNOACTIVATE at their saved place and moves them to x -3000 afterwards (a short
  appearance on the main screen possible): not changed yet; FC_P2REUSE=1 avoids PCSX2 for the 60 items with frames.
- **The fc10 exe 138e34cf differs from comb10's 5de768c2 only in the window creation** (GOW_WINDOW_DISPLAY2, ext
  3bffa1f): the comb10 results stand for comb10's game code.
- **PCSX2 on DISPLAY2** (`port/pcsx2cmp/pcsx2drv.py`, GOW_WINDOW_DISPLAY2=1 from pc_lock.sh): PCSX2 is created suspended
  with wShowWindow SW_HIDE and STARTF_USEPOSITION on DISPLAY2; `Display2Hook` (out-of-context WinEvent hook on its pid,
  installed before it runs: EVENT_OBJECT_CREATE / SHOW / LOCATIONCHANGE) moves each top-level window onto DISPLAY2 with
  SWP_NOACTIVATE; minimize() shows a still hidden titled window there with SW_SHOWNOACTIVATE; `ini_display2()` writes
  [UI] DisplayWindowGeometry (Qt saveGeometry v3) on DISPLAY2 into inis/PCSX2.ini. Live check: `port/fc10/after_trim.sh`
  (detached, waits until gate.ps1 reports only hold.req twice = gow2-trim2's queue over, then alone under the lock:
  winwatch + `pcsx2drv.py 25` with an F8 shot). P2TEST_PASS -> hold.req removed (suite with PCSX2); P2TEST_FAIL ->
  `port/fc10/nop2.req`: run.sh records every item that needs a NEW PCSX2 reference (`fc10.py needp2`: 65 level / boss
  items with a card and no FC_<run> frames on 2026-12-24) as **UNCHECKED** (never PASS, no alert) and queues it in
  port/fc10/unchecked.txt for a rerun when the user is away from the PC. Log port/fc10/after_trim.out; it also starts a
  new gate.sh when the first one (10 h cap from 21:53) has ended. larpguard.ps1 now lives until FC10_DONE / FC10_STOPPED
  (start.sh starts it when missing).
- Gate changes 2026-12-24 03:22 (coordinator): trim's console-session tools (sess*.sh, runcon.sh, console_hw*, switch_bot
  / mtp / log, ftp, redact_run) and builds (EE lots via build_lock at BelowNormal) no longer block the start; free RAM >= 8 GB
  decides. hold.req had vanished between 01:56 and 02:33 (not removed by these scripts); recreated 03:23 before a second
  CLEAR could start the suite without the PCSX2 test. Every game user takes pc_lock (PCSX2 test, eenat-L00's C0 capture
  between items via pause.ps1 / resume.ps1, the suite). The suite compares pictures and judges crash / hang / unreached /
  IRX / VU1 counters; it measures no timing except fps as a hang sign: every fps number of this run is **dirty** (other
  jobs run on the PC), so results.txt prints it as `fps <n> (dirty)`.
- Run log 2026-12-24: PCSX2 DISPLAY2 check P2TEST_PASS 03:35 (75 s: 0 focus changes, 0 windows outside DISPLAY2, 0
  consoles, F8 shot written) -> hold.req removed; first start 03:42 stopped at once (unquoted FCBIN with the spaces of
  the path; fixed e5e6fdc), suite running since 03:43 (progress_stop1.txt). 04:11 level:BOG215 UNREACHED (comb8 PASS):
  menu 3-27 fps while EE-lot builds compiled, load started at 74.7 s instead of 48.8 s = load artefact. From 04:17
  (coordinator, user asleep): the runner runs at **Normal** (lowprio.ps1 -Runner, FC10_RUNNER_PRIO; builds stay
  BelowNormal / Idle), and an UNREACHED item whose menu ran < 40 fps (`fc10.py slowmenu`) is redone (max 3 attempts),
  then listed in port/fc10/rerun.txt; BOG215 dropped and redone first (progress_stop2.txt = the run before the restart).

## comb10 full suite result 2026-12-24 (gow2-fc10 / gow2-fc10b)
Suite 03:43-19:44 (FC10_DONE; all 190 items, exe bin_fc10 138e34cf = comb10 + DISPLAY2 window), then the rerun queue
port/fc10/rerun.txt one item at a time by `port/fc10/rerun.sh` (20:07-20:15; waits for no cl / MSBuild / link / larp.exe /
WSL cc1plus, at most 20 min, never while a cc1plus runs with < 10 GB free). Suite-end state kept as
port/fc10/fc/state_suite_end.json (git-ignored), final state port/fc10/fc/state.json, report port/fc10/fc/report.md,
per-item lines port/fc10/results.txt. fps numbers are dirty (other jobs on the PC).
- **Boundary hold** (PC manager 2026-12-24 05:3x): `fc10.py next` (called by run.sh only between items) holds while a
  WSL cc1plus runs or port/fc10/hold.req exists and releases only with no cc1plus and free RAM >= 10 GB (HOLD / RELEASE
  in progress.txt); pause.ps1 cuts the running item (it is redone), so other agents use hold.req. A 3-attempt giveup
  goes to rerun.txt.
- **Final: 180 PASS, 5 DIFF, 5 IRXCODE, 1 CRASH, 0 HANG, 0 UNREACHED, 0 UNCHECKED** (no item needed a new PCSX2
  reference: nop2.req was never set). Suite end before the reruns: 177 PASS, 1 HANG (Atropos), 1 UNREACHED (CMBT11).
- **vs the comb8 partial suite (58 items)**: comb8 38 PASS / 6 DIFF / 3 IRXCODE / 3 CRASH / 8 UNREACHED; comb10 55 PASS /
  2 DIFF (ATLAS247 mad 17.7 vs 12.5, BOG225 13.9 vs 14.4: both DIFF on comb8 too) / 1 IRXCODE (Zeus_Blade). No item that
  passed on comb8 fails on comb10 after the reruns.
- **vs the full 190-item run of 2026-11-28 (port/fullcheck/state.json; no IRX check then)**: 169 PASS / 17 DIFF / 3 HANG /
  1 CRASH then. Passed then, not now: PEGA30, SPIR37, SPIR38, Dark_Rider_Griffin (IRXCODE: never measured then).
| item | comb10 | before | cause |
|---|---|---|---|
| CMBT11 | PASS (rerun 20:13) | comb8 PASS | suite: UNREACHED = harness giveup, all 3 attempts PASSED but were cut by external pause.ps1 calls (04:46-05:35) |
| BOG215 | PASS (suite 04:19, rerun 20:11) | comb8 PASS | first attempt 04:11 UNREACHED = load (menu 3-27 fps while EE-lot builds compiled) |
| boss:Atropos | PASS (rerun 20:07, fps min 2.7, 2 cl / MSBuild running) | 11-28 PASS | suite 12:39 HANG: no frames t 64-140 s then 60 fps, IOP alive, a light build running: load stall, not a game hang |
| Zeus_Blade_of_Olympus | IRXCODE (989nomid 41488, smpd 18733) | comb8 DIFF, 0 IRX | **new**: SMPD fn 0a 0x2ea0 declines at "smpdFn00 stream evict" (STREAMER KILL, iop_native_snd989_set.cpp:6930), 13 batch stops w1410/2ea0 |
| PEGA30, Dark_Rider_Griffin (450 / 856), SPIR37, SPIR38 (663 / 1284) | IRXCODE | 11-28 PASS (no IRX metric) | the 0x4c bank unload SMPD 0x4ac8: unloadBank11 declines on bank 0 / -1 (error 0x14 path, :5588) |
| PEGA40 | CRASH | 11-28 CRASH | known warp-context artifact (JALR 0x1859c8 -> 0xf604fc07 when warped from the Rhodes card, section above) |
| ATLAS247, BOG225, ISLE15, RHOD15, Icarus | DIFF | DIFF before | known animation / camera / sea phase (Icarus: Kratos died, as 11-28) |
- **Switch risk of the IRXCODE sites**: the Switch build has no IRX code (PS2X_IOP_IRX=OFF, iop-native.md "No IRX code in
  the shipped build"): there the call returns and the thread goes dormant, no crash, but the result is missing (sound
  lost / stuck, or a hang if the EE waits on the reply, as update_comb3's Load). Open: native handling of the two decline
  paths (0x4ac8 with bank 0 / -1, 0x2ea0 stream evict).
- Also seen in the comb10 logs (ISLE15, Atropos): `[gs-hw] mesh program (stage family N) link failed` after a cgc
  "vertex shader ... too many instructions" (gp5vp); not judged by the suite, not in the comb8 ISLE15 record: open.

## Level-to-level walking probe (gow2-walkprobe, 2026-12-25, PC only)
Question: can a test reach a real level exit and cross it by walking (fair: the first thing a good visitor meets)?
- **No game-made save past the opening exists.** Every GoW II card / store in the repo, `D:\Claude Archive\GoW-Archive\gow2`
  and the protected user-save backup (129 distinct card contents scanned, .ps2 / .mcd / .saves) is the Rhodes debug save
  (`port/pcsx2cmp/cards/rhodes.ps2`: RHOD10, hero at -1744,3712,-5248, "Not A Save Point") or a `cardlevel.py` edit of
  it (level name + hero matrix only; the entity state blocks stay RHOD10's). The 4 PCSX2 .p2s states in the archive
  (`port/pcsx2cmp/runs/R1`, `R2`) cannot be loaded by the port. The GoW II folder of the user-save backup holds no save.
- **Start-locator cards leave Kratos without control** outside the opening: st_RHOD16 (run tr_r16b) shows no HUD and
  Kratos stays in place under 50 s of stick input; PCSX2's capture of the same card is identical (fc10 montage), so
  this is the card edit, not the port (also the console r28 PEGA42 symptom). A card with Kratos placed inside RHOD16's
  `ESC_goloadcheck20` (tr_r16a) stays in game state 5 (never 6 / 9 / 11) with the level drawn and Kratos idle; PCSX2 not
  tried with that card.
- **A forced warp gives a controllable Kratos, and from there a real walk crossed into the next level** (tr_r16w:
  Rhodes card, `GOW_WARP=RHOD16 GOW_WARP_STAY=300`, then stick input): HUD on, Kratos moved, dropped off the RHOD16
  ledge into the water and arrived in RHOD15 (its swim tutorial message on screen, 26 s after the warp). EE RAM:
  'rhod15' strings 2 -> 30 and 'rhod20' 2 -> 22 between 68 s and 121 s, so both neighbours were streamed in.
  59.5-60 fps throughout, no error lines after the warp; the game then waits on the tutorial message (paused, no fps
  line). Three `989 ERROR 32 / 26 / 18` lines come at the warp request itself (60.0 s, before the arrival): the forced
  warp's sound teardown, absent in the walk.
- **Test helper for a bot from New Game: none exists.** No env flag, pnach or debug variable makes Kratos invulnerable
  or enemies weak. `GOW_PNACH` takes plain EE data writes only (no pointer codes), and the hero's health is behind a
  pointer (`*0x2D8734` -> object, float at +0x178). Cost of a test-only `GOW_TEST_GOD=1`: ~20 lines in
  `gow2VsyncWait` (port/overrides/gow2_overrides.cpp, beside the warp hook that already reads that health: keep the
  health at its first gameplay value), one runner rebuild and one PC check; for the console one package build. Limits:
  scripted deaths (death zones, failed QTEs) could get stuck with the health held up, and invulnerability alone does
  not get a blind-mashing bot through the opening's scripted parts.
- Runs (gitignored): `port/cpu2/fc/runs/tr_r16a`, `tr_r16b`, `tr_r16w` (port/cpu2/bin, hidden desktop, watcher
  `visible 0` each, audio off).
- **Console try (r33 / r34, 2026-12-26 00:38-00:57, fair-heat5): GOW_WARP does nothing on the Switch builds.**
  Rhodes card (Load slot 1 = "Not A Save Point", LOADCHK ok, state 9 -> 11) + env.txt `GOW_WARP=RHOD16
  GOW_WARP_STAY=600`, group w of port/cpu2ab/sess_walk.sh: r33 on the installed update_irxfix, r34 on update_irxpwr2.
  Kratos stayed in RHOD10's arena for 60-70 s of gameplay in both, and neither log has any `[gow2-warp]` /
  `[gow2-hero]` line (the hook prints `request` as soon as it fires), although env.txt carried the keys and the pad
  override is set up (`[gow2-pad2] socket`). So docs/native-inventory.md:309 holds in practice: the warp is PC-only.
  (Cause found later, see "Warp on the Switch" below: the Switch builds do not contain the hook at all.) No level crossed, nothing walked. fps in the
  arena 46-56 (5-s windows), no error lines beyond the known `no deko3d build of draw variant (uber used)` fallback
  (4-8 per run in every run). Default restored, user saves UNCHANGED after each.

## Warp on the Switch: cause, test package (warp-sw, 2026-12-26, PC / WSL only, no console)
- **Cause: no Switch build contains the hook.** The Switch recipe (tools/switch/build_switch.sh) copies the runner
  folder, `gow2_overrides.cpp` included, from a runner SNAPSHOT (`INPUTS`, for update_irxfix / update_irxpwr2
  `/root/g2sw/inputs-ee2`, taken 2026-11-15/16) over the ext branch; the ext branches do not track that file, and
  port/overrides/ is never read. The hook came later (6981d05, 2026-11-28), so it is absent: `grep "gow2-warp] request"`
  on `/root/elf_update_irxpwr2.elf` = 0. Not an eegen bypass and not the env: the pad override 0x2B7AE0 is set up on the
  console (`[gow2-pad2] socket`) and env.txt keys reach getenv (GOW_PWR_LOG works). The snapshot copy = port/overrides at
  5108cf5 without GOW_RAMDUMP, plus the ee1 `gow2_ee_native.inc` include. Any other PC-only addition to
  port/overrides after 2026-11-16 is missing on the console for the same reason.
- **Test package update_irxwarp1** (NOT installed, not a default candidate): ext **gow2-irxwarp** = gow2-irxpwr2
  **0fe51e6** (no source change: the branch only names the build), + `port/irxwarp/warp_hook.patch` (= `git diff 5108cf5
  6981d05 -- port/overrides/gow2_overrides.cpp`, the hook only) applied to the snapshot's gow2_overrides.cpp in an
  overlay over inputs-ee2 (snapshot not written). `bash port/irxwarp/build_sw_locked.sh update_irxwarp1` (irxpwr's
  recipe and overlays: PGO, release deko3d, -j2; 1 TU recompiled + link, ~12 min). exefs main md5
  **84bda8c1a272171ef7737be117838250**, output port/switch/out/update_irxwarp1, ELF /root/elf_update_irxwarp1.elf
  (contains `[gow2-warp] request` and the thermal stop `[switch-therm] STOP`). Untested on the console; env as r34
  (`GOW_WARP=RHOD16 GOW_WARP_STAY=600`). Cleaned 2026-12-26: ELF deleted, `/root/irxwarp-ov` (+ irxpwr-ov) archived to D (docs/storage.md "irx test-package cleanup").
- **Console run r36 (2026-12-26 01:39-01:48, fair-heat5, port/cpu2ab/sess_walk_w.sh arm W, ceilings 48 / 48 / 38): the
  warp WORKS on the Switch.** Rhodes card slot 1, state 9 -> 11 at t=45.4, `[gow2-warp] request RHOD16 at 47.3 s`, the
  same three `989 ERROR 32 / 26 / 18` lines as on PC at the request (the forced warp's sound teardown), `arrived RHOD16
  at 47.9 s (0.6 s)`, hero matrix unchanged (-1744, 3712, -5248) as on PC. fps around the warp 56.0-58.8 (5-s windows),
  after it min 55.8, mean 57.4. GS image memory 24.9 -> 31.9 MB of the 32 MB chunk, slots 604 -> 1119 over the run.
  No other error lines (the known `no deko3d build ... (uber used)` x3 and two `no native code for` IOP notices,
  present in r34 too). **No crossing:** Kratos on RHOD16's grated platform turned with the stick in every direction
  but did not translate (8 holds of 1.5-6 s: up, down, left, right; jumps with a held stick; B rolled him a step); R
  at the save beam opened the save prompt (answered No, state 17 -> 20 -> 11, no write). So the PC tr_r16w /
  fw_rhod16_a drop into the water was not reproduced blind; the walk back and forth was not possible. Default
  61d8e6a8 read back, user saves UNCHANGED. Shots port/cpu2ab/r36_w_W/run3/drive/s1-s15.jpg.

- **Console stick probe r37 (2026-12-26 02:06-02:21, fair-stick, `sess_walk.sh wn A` = installed update_irxfix, New Game
  arena, `port/cpu2ab/stickprobe.py`): the bot's LEFT stick does not move Kratos, its RIGHT stick does.** Full deflection
  (0x7FFF, PS2 byte 1 / 255), holds of 3-5 s timed in python, shots during the hold; the same with one usb-botbase
  connection kept open and with one connection per command (drive.sh style), so neither the connection close nor a
  short shell sleep is the cause. Clean case (probe8): Kratos alone by the gate after a roll, left stick up 3 s, no
  movement at all; right stick (evade roll) 0.6-1.5 s moved him across the arena every time (probe7 / probe8). Likely
  cause (from the code, not proven): `ps2_pad.cpp` reads libnx `padGetStickPos` on a pad set to handheld + P1, and libnx
  `padUpdate` takes the **handheld** stick first and uses P1's (the bot) only when the handheld stick reads exactly 0;
  the log has handheld=1 with the bot's P1 active (`[pad-sw] p1_style=0x20000001 p1_active=1 handheld=1`). A slightly
  non-zero left Joy-Con (drift) masks the bot's left stick on most frames: Kratos turns, never walks; menu taps need the
  adaptive tap length. The same as GoW 1's "usb-botbase setStick does not reach the game" (GoW1 docs/switch-sweep.md:92).
  Fair: docked with a Pro Controller no handheld device exists, so this masking does not apply; the PC walks with the same
  game code. Still open: a console shot of Kratos walking with a real stick (Joy-Cons off the console or a person
  playing). Default 61d8e6a8 read back, switch/gow2 = log / users / lang, both games' user saves UNCHANGED. Shots
  port/cpu2ab/r37_wn_A/run1/probe*.

- **Bot left stick: test package update_irxp1 (irxp1, 2026-12-26, PC / WSL only, no console, NOT installed, not a
  default candidate).** To confirm the masking above without taking the Joy-Cons off: ext branch **gow2-irxwarp-p1**
  **ef35a63** = gow2-irxwarp 0fe51e6 + one change in `ps2xRuntime/src/lib/ps2_pad.cpp:64-74`: with env
  **`GOW_PAD_P1_ONLY=1`** (env.txt) the pad is set up with `padInitialize(&pad, HidNpadIdType_No1)` instead of
  `padInitializeDefault` (No1 + Handheld), so buttons and both sticks come from P1 (the usb-botbase bot) only and the
  attached Joy-Cons are ignored; start line `[pad-sw] GOW_PAD_P1_ONLY=1: P1 (No1) only, handheld ignored`, and the
  `[pad-sw]` lines then show handheld=0. Without the flag the package behaves as update_irxwarp1 (same package, with /
  without). Built with `bash port/irxp1/build_sw_locked.sh update_irxp1` (irxwarp's recipe and its overlay layers +
  the warp patch, PGO, -j2; ps2_pad.cpp + link; build guard OK). exefs main md5
  **be76f513bd719bd89e521861a915f824**, output port/switch/out/update_irxp1, ELF /root/elf_update_irxp1.elf (kept for
  crash addresses; overlay /root/irxp1-ov deleted after the build). Strings in the NSO (tools/switch/nso_strings.py):
  `gow2-warp] request` 1, `[switch-therm] STOP` 1, `GOW_PAD_P1_ONLY` 2, `P1 (No1) only, handheld ignored` 1,
  `GOW_EE_NATIVE` 2, `smpdOpenByName out of buffers` 1. Console test (next agent with the console): r37's probe
  (left stick up 3 s by the arena gate) with `GOW_PAD_P1_ONLY=1`: Kratos walks = hypothesis confirmed (then the fix
  for bot tests is this flag; visitors docked with a Pro Controller are unaffected either way); still only turns = the
  cause is elsewhere. In P1-only mode the Joy-Cons do nothing, so a person cannot take over in that run.
- **Console r38 / r39 / r40 (2026-12-26 11:57-12:33, fair-long2, update_irxp1, handheld on the charger, Joy-Cons
  attached; port/cpu2ab/sess_walk_w.sh arms X = `GOW_PAD_P1_ONLY=1`, Y = without; `GOW_THERM_STOP_C=48`): the masking
  is CONFIRMED.** r38_wn_X (New Game arena, log `[pad-sw] GOW_PAD_P1_ONLY=1: P1 (No1) only, handheld ignored`,
  handheld=0): 3-s left-stick holds walked Kratos up (to the far railing), down (back to the camera) and left (to the
  pillar), montages r38_wn_X/run1/probe/m03.jpg, m08_12.jpg. r39_wn_Y (same package, no flag, handheld=1): the same
  holds left him turning in place, as r37 (r39_wn_Y/run1/probe/mY.jpg). **r40_w_X (Rhodes card copy + `GOW_WARP=RHOD16
  GOW_WARP_STAY=600`, arm X): first console level crossing by walking.** Warp RHOD16 in 0.6 s; left stick walked
  Kratos left to the platform's ladder (ladder tutorial, 4 pages dismissed with A), on along the edge and down into the
  water; the swim tutorial came up (the RHOD15 arrival as on PC tr_r16w) with a CD burst of 2736 sectors at that time.
  The way back was not found blind: from the water the stone step under the tower ladder could not be climbed (swim
  holds, A / Y), so **one crossing, no return** (the PC run did not return either). fps (5-s windows) 56.4-58.8 after
  the load, 56.8 in the crossing window, mean 57.5; max SoC 41.9 / PCB 43.0 C; no error lines (the warp's three
  `989 ERROR` and the known shader-fallback lines apart). Default 61d8e6a8 read back after every run, switch/gow2 =
  log / users / lang, both games' user saves UNCHANGED (new reference backup D:\Claude Archive\GoW-Saves-Backup\
  GoW*/2026-12-26_1149). Drive shots r40_w_X/run3/drive/s1-s15.jpg. The launch check now finds GoW II's tile when GoW 1
  is first (console_hw_walk.sh with GoW1 port/g1long/tile_g1.py `ICON=icon_gow2.png`).

## Forward walk probe (visitors' direction, warp-sw, 2026-12-26, PC only)
port/cpu2/fwdwalk.py: Rhodes card, `GOW_WARP=<level>` (arrives ~61 s), then a blind 110-s pad script (walk a: long
`lup` pushes, `x` jumps, small left / right turns), RAM dumps (count of each `rhodNN` name) and 9 frame shots
(montage.jpg). Level order assumed from the TOC (RHOD10, 15, 16, 20, 23, ...) and from the streaming: RHOD16 loads
rhod15 + rhod20. port/cpu2/bin, hidden desktop, watcher `visible 0` on all three, audio off, 59.7-60.2 fps after the
load in all.
- **fw_rhod15_a**: Kratos lands in water, swim-dash tutorial, then swims against an underwater grate for the rest of
  the run; rhod16 strings 5 -> 74 (streamed in at ~90 s), no crossing visible.
- **fw_rhod16_a**: drops off the ledge into the fire-lit flooded hall (the same direction as tr_r16w, i.e. back toward
  RHOD15: rhod15 3 -> 46, rhod20 3 -> 28, rhod23 0 -> 2); swims at the hall's edge, no forward exit.
- **fw_rhod20_a**: walks into a railing on a balcony, later stands by a pillar; level strings unchanged, nothing
  streamed.
- **Result: blind walking does not get through a forward transition** (needs real swimming / climbing / puzzle
  inputs); skipped as the task allowed. The one walked crossing remains tr_r16w (RHOD16 -> RHOD15, backward). For the
  fair, a person playing one real forward transition in the dock session stays the only check (docs/fair-readiness.md).
- Same three `989 ERROR 32 / 26 / 18` lines at each forced warp as before (absent for the RHOD15 warp); one
  `assembly compile error for vertex shader ... too many instructions` at boot in every run (also in tr_r16w; PC GL
  driver, the game runs on). Runs (gitignored): port/cpu2/fc/runs/fw_rhod15_a, fw_rhod16_a, fw_rhod20_a.

## Console audio levels r41 / r42 (fair-series, 2026-12-26 14:42-15:00, update_irxp1 arm X)
The four never-console-run audio items (SMPD 0x4ac8 bank 0 / -1 path; docs/iop-native.md gow2-irxfix): reached as on PC
(Rhodes card copy `port/pcsx2cmp/cards/rhodes.ps2`, Load slot 1, `GOW_WARP=<level>`), test package update_irxp1 as the
session's temporary exefs (`GOW_PAD_P1_ONLY=1` so the bot's left stick walks, `GOW_THERM_STOP_C=48`), handheld on the
charger. Tooling: `sess_walk_w.sh w XXX` with `WARP_SEQ="PEGA30 SPIR37 SPIR38"` (one warp per run),
`W_STAY=play_stay.sh` (240 s: left-stick holds + Y / X attacks, rolls, A; shot every 30 s), `MIG_PATH` = the test card
inside claude's own folder `switch/gow2/users/<claude uid>/hw_mig.mcd` (removed with its store at the restore), summary
`port/cpu2ab/aud_sum.py <log>`.
| run | level | warp | 989 ERROR lines | native error paths | IRX errors | audio missing / dropped | fps per min (mean) | soc / pcb max |
|---|---|---|---|---|---|---|---|---|
| r41_w_X | PEGA30 (flight level) | 1.5 s | 32 / 26 / 18 at the warp (as on PC), then 32 / 26 + 2 x `20 0 0 0 0` (= PC's PEGA30 pair) | **2 reports** (expected > 0) | 0 | 0 after the first (boot) window / 0 | 56.1-57.9, worst 5 s 50.4 | 43.4 / 45.8 C |
| r42_w_X | SPIR37 (fight with many enemies) | 1.1 s | warp triple, two more 32 / 26 pairs, 3 x `20` / 3 x `18` | 0 | 0 | 0 after the boot window / 0 | 53.2 -> 43.7 (min 38.8) while the crowd fight went on; clocks steady 1785 / 460.8 / 1600 | 44.9 / **47.6 C** |
No hang, no crash, no thermal stop, LOADCHK ok, ACCEPT ok, 4-5 known shader-fallback lines per run; picture fine in the
shots (PEGA30: flying through a cave, some shots dark at the cave wall; SPIR37: Kratos fighting a crowd). The boot window's
`missing=33024 missing_audible=0` is the same as r40. **SPIR38 skipped in this session** (stop.req): the PCB reached 47.6 C,
too close to the 48 C stop for a third run; it runs alone after cooling. After the session: default 61d8e6a8 read back,
switch/gow2 = log / users / lang, claude's folder back to user.txt only, save_verify (2026-12-26_1149) UNCHANGED both
games, GoW1 g1_verify OK, GoW1 env.txt b9e9aa2a with no extra name in switch/gow.
- **r43_w_X SPIR38 (15:23-15:33, alone after ~23 min of cooling, 300 s of play):** warp 1.1 s (arrival in the same
  stained-glass hall as SPIR37, crowd fight, a block tutorial page on screen once), 989 lines: the warp triple, two more
  32 / 26 pairs, 3 x `20` / 3 x `18`; **native error paths 4 reports**, IRX errors 0, audio missing 0 after the boot
  window / dropped 0; fps per minute 53.3 -> 43.0 (min 36.2) as the crowd grew, clocks steady; soc 44.1 / pcb 46.6 C max;
  no hang, LOADCHK / ACCEPT ok. Read-back after: default 61d8e6a8, switch/gow2 = log / users / lang, save_verify
  UNCHANGED, GoW1 post_check. **So all four untested audio items (PEGA30 with its boss item's level, SPIR37, SPIR38) have
  now run on the console without a hang or an audio error** (the PEGA30 boss fight itself was not reached: the warp
  lands at the level's warp point).

## Console random keys r44 (fair-series, 2026-12-26 15:55-16:16, INSTALLED default update_irxfix, profile Claude)
`UPD=update_irxfix CLOCK_ENV= STAY_CMD=port/cpu2ab/rand_stay.sh RAND_SECS=1080 QUIT_EVERY=300 CARD_PATH=<claude's
folder>/hw_test.mcd bash port/cpu2ab/runcon_walk.sh r44_k_D K` (new phase K of console_hw_walk.sh: no install, env.txt
with only the test card path in claude's folder + diagnostics, no pnach, no debug save, runtime default clocks).
18 min of visitor-style random keys (319 actions: attacks, jump, MINUS / PLUS, shoulders, d-pad, stick flicks, mash
bursts; never HOME / Capture; the title checked before every press), a quit to the title every 5 min.
- Game states (log): title menus, Load on the empty card (states 5 / 7, twice), New Game twice, the opening's
  in-engine sequences, gameplay with many pause menus (12) and Power Up menus (13), one quit to the title through the
  pause menu, the Power Up screen opened by the keys. Alive to the end (`[gow-perf]` to t=1150 s), closed normally.
- No hang, no crash, no error line, IRX errors 0, audio missing only in the boot window (missing_audible 0), dropped 0.
  fps 52-58 in gameplay, ~31 in the opening's in-engine sequences (known), lowest gameplay minutes 44-47 in fights.
- Quit to the title: QUIT 2 ok (title menu reached and New Game again); QUIT 1 and the END CHECK did not reach the
  pause menu's last row (the menu was open: the bot's masked left stick did not move the cursor; rand_stay.sh's nav now
  uses the d-pad on every second step). The game kept reacting to input in the last shots (combat, HUD changes) and
  closed on HOME / X at the end.
- No meter on the default build: temperatures not logged. Read-back after: default 61d8e6a8, switch/gow2 = log /
  users / lang, save_verify UNCHANGED both games, GoW1 post_check (see below).

## Console save / quit / reopen / load x3, r46 (fair-series, 2026-12-26 17:00-17:23, INSTALLED default, profile Claude)
`UPD=update_irxfix ON_DEFAULT=1 CLOCK_ENV= STAY_CMD= PB_TAIL=20 LOAD_STAY=20 LOAD2_MOVES=0
CARD_PATH=switch/gow2/users/<claude uid>/play.mcd bash port/cpu2ab/runcon_walk.sh r46_sv_D "Pb 2 Pb 2 Pb 2"`: no
install (the installed default, only the end's restore re-puts the same 61d8e6a8), the card at claude's own per-account
path, so the store is claude's real `users/<claude uid>/play.saves` (docs/saves.md). Each Pb: a copy of
port/hw/con1/hw_test.mcd put there (migrated to play.saves), New Game, the save menu opened by `GOW_DEBUG_SAVE=60` (the
call a save altar makes, docs/play.md: the bot cannot walk to an altar on the default build) and the guest pad script
saving into slot 2, a short fight, close. Each 2: the game reopened, Load (the menu opens on the newest save, "Not A Save
Point", the time of the save), gameplay, close.
| cycle | save (game states) | slot 2 written (data01.bin fnv) | reopen + Load | read back (fnv) | errors |
|---|---|---|---|---|---|
| 1 | 11 -> 17 -> 19 -> 20 -> 11 (Save complete) | a3879badf3712789 | LOADCHK ok (5 -> 6 -> 9 -> 11) | a3879badf3712789 | none |
| 2 | same | 59b3d22c32c3d6ae | LOADCHK ok | 59b3d22c32c3d6ae | none |
| 3 | same | 97aaea55f2f66439 | LOADCHK ok | 97aaea55f2f66439 | none |
Every save loaded on a fresh boot with the exact bytes written. fps 51-56 per minute in gameplay, audio missing only
in each boot window (missing_audible 0), dropped 0, IRX 0, no 989 lines. A first try (r45, LOAD2_MOVES=1) moved the Load
cursor past the newest save onto an empty slot (no load, LOADCHK FAIL, stopped by TERM after cycle 1, default restored):
the GoW II Load menu opens ON the newest save. At the end the restore removed play.mcd / play.saves(.bak) from claude's
folder (back to user.txt only); save_verify (2026-12-26_1149) UNCHANGED both games, so the user's GoW II folder
(user.txt only, no saves) was never written.

## Console save / quit / reopen / load x3 on update_comb11 + flags, r58 (perf-comb11, 2026-12-28 07:51-08:16, TEST package, profile Claude)
`bash port/comb11/sess_sv11.sh` = `UPD=update_comb11 EXPECT_SHADERS=195 CLOCK_ENV= STAY_CMD= PB_TAIL=20 LOAD_STAY=20
LOAD2_MOVES=0 CARD_PATH=switch/gow2/users/<claude uid>/hw_test.mcd bash port/cpu2ab/runcon_walk.sh r58_sv_Z
"1b 2 1b 2 1b 2" "<flags>"`, flags `GOW_VU1_CULLSOA=1 GOW_GS_SETUP_STAGE=1 GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1`
(+ GOW_DK_GPU_TIME / GOW_PWR_LOG / GOW_THERM_STOP_C=48). As r46 but on the test package (installed main 39e31506, the
default restored and read back at the end) and on claude's TEST card (hw_test.mcd + its hw_test.saves store), not
play.mcd. Each 1b: a fresh hw_test copy, New Game, debug save (GOW_DEBUG_SAVE=60) into slot 2, short fight, close; each
2: reopen, Load of the newest save, gameplay, close. Check: port/comb11/svcheck.py (data01.bin fnv written in 1b = fnv
read in the next 2, state 20 reached, LOADCHK).
| cycle | save (game states) | slot 2 written (fnv) | reopen + Load | read back (fnv) | heat max soc / pcb |
|---|---|---|---|---|---|
| 1 | 11 -> 17 -> 19 -> 20 -> 11 | d7da4dcedcea1ddd | LOADCHK ok | d7da4dcedcea1ddd | 41.6 / 42.9 C |
| 2 | same | bba20cc5272e0677 | LOADCHK ok | bba20cc5272e0677 | 42.2 / 43.9 C |
| 3 | same | 86fc059cc934d6b0 | LOADCHK ok | 86fc059cc934d6b0 | 42.4 / 44.0 C |
All 6 launches: build check 195 shaders, ACCEPT ok; every save loaded on a fresh boot with the exact bytes written. At
the end: default 61d8e6a8 read back, switch/gow2 = log.txt / users / lang (no env.txt), the test card and stores removed
from claude's folder (users/* = user.txt only), save_verify (2026-12-26_1149) UNCHANGED both games, POSTCHECK below.
POSTCHECK OK 08:25 (port/comb11/post_sv11.out): GoW II main 61d8e6a8, switch/gow2 = log.txt / users / lang, GoW 1 env.txt restored.

## Console save / quit / reopen / load x3 on the INSTALLED default update_comb11d, r60 (agent c11d, 2026-12-28 11:00-11:2x, profile Claude)
`bash port/c11d/sess_sv_d.sh` = r58's recipe (port/comb11/sess_sv11.sh) on update_comb11d with NO flag env (the four flags
are its defaults), claude's TEST card `users/<claude uid>/hw_test.mcd` + store, phases "1b 2 1b 2 1b 2"
(+ GOW_DK_GPU_TIME / GOW_PWR_LOG / GOW_THERM_STOP_C=48). Installed main b6136cfe before and after (read back).
| cycle | save (game states) | slot 2 written (fnv) | reopen + Load | read back (fnv) | heat max soc / pcb |
|---|---|---|---|---|---|
| 1 | reaches 20 (Save complete) | 48c8d61fae2f0088 | LOADCHK ok | 48c8d61fae2f0088 | 42.4 / 44.1 C |
| 2 | same | 6aefce126c85ddca | LOADCHK ok | 6aefce126c85ddca | 42.0 / 43.6 C |
| 3 | same | 5812bed99c5ec22b | LOADCHK ok | 5812bed99c5ec22b | 42.0 / 43.8 C |
All 6 launches: build check 195 shaders, ACCEPT ok. Test card and stores removed from claude's folder, save_verify
(2026-12-26_1149) UNCHANGED both games, POSTCHECK (port/c11d/post_i5.out).
