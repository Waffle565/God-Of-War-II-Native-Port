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
  then scripted walking / attacks and 5 more captures. Process watched every 2 s.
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
