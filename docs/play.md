# Playability on PC (scripted play tests)

How GoW II is checked for playability on the PC build, what has been verified, and the fixes that came out of it.
Test tooling: `tools/pad_run.sh` (docs/status.md "Play work"), pnach patches: [patches.md](patches.md).

## Test runs
    GOW_RUNNER=<private exe copy> GOW_RUNDIR=<private cwd> tools/pad_run.sh <s> <name> \
      GOW_PNACH='C:\...\port\vu1rec\skip.pnach' "GOW_PNACH_SECTIONS=Skip Cutscenes" GOW_MOVIE_NOW=1 \
      GOW_MC0='C:\...\card.ps2' GOW_AUDIO_STATS=1 GOW_AUDIO_PCM=<file> \
      GOW_PAD_GUION="15:x,22:x,40:x,50:x,60:x,90:lup*4,100:square*0.2,105:x*0.3,110:start*0.3" GOW_PAD_CAPTURAS="..."
- `GOW_RUNNER` / `GOW_RUNDIR`: a private copy of the runner and a private working directory (the runner writes its
  captures and GS dumps into the cwd), so two agents' runs never mix. `GOW_PNACH` must be an absolute path when
  `GOW_RUNDIR` is used (it is opened relative to the cwd).
- `GOW_MC0=<file>`: the memory card image of slot 1 (PCSX2 .ps2 format; a missing file is an unformatted card that is
  created on the first write). Default `disc/Mcd001.ps2`.
- Pad script times and capture times are wall-clock seconds from the first pad read. With Skip Cutscenes and X at
  15 / 22 (New Game, Spartan) and every 10 s to 60 s, the combat tutorial starts at ~45-60 s.

## Verified (combat tutorial, 2026-11-08/09)
- **Player control**: stick up walks Kratos (camera follows him from the balcony into the arched hall), square gives
  light attacks (slash trail, "2 Hits" counter), X jumps, start opens the pause / Power Up menu ("Power Up Info").
  Shots: port/pl2 (not in git).
- **Sound**: music and SFX play in gameplay through the IOP timer and the native sound engine (`GOW_AUDIO_PCM`:
  RMS 5-6.7k per 20 s, peaks at full scale in fights, ~5.6 saturated samples/s). After the frame-clock fix below:
  299 s of audio in a 300 s run, `GOW_AUDIO_STATS` missing = 0 in gameplay (was 15-20 %) (port/pl4 vs port/pl3).
- **Long play** (port/pl4, 300 s of walking + square / triangle / X in the balcony arena): no crash, no hang, orbs
  collected, 41-51 fps (heavier at 230-300 s: 41-43).
- **Arena cleared** (port/pm1, Mortal difficulty: `20:up` at the difficulty menu, 600 s, stick direction cycling +
  square / triangle combos): the balcony arena is won (544 orbs, "Launch" tutorial), Kratos walks on to a barred gate
  with an **R1** prompt and into a hall with lion statues, where the blind script runs into a wall from ~360 s. No
  crash or hang in 600 s, audio `missing=0` throughout, 41-57 fps.
- **End to end without Skip Cutscenes** (port/ns1, port/ns2): title -> New Game -> Spartan -> in-engine scenes
  (portal, throne room) -> intro movie (Rhodes, 3750 pictures) -> in-engine scenes (Colossus, Zeus statue, the blade)
  -> combat tutorial at ~190 s -> fights in the arena. No regression. Kratos died at ~480 s under the blind pad
  script ("You Are Dead" / Restart from last checkpoint works as a menu).
- **Memory card**: the card is found and read: Load on the title with an empty card shows "No God of War II Data
  found on MEMORY CARD (PS2) in MEMORY CARD Slot 1", X returns to the title (port/mc1). Saving needs a save point
  (`goSavePoint`, R2 at the altar) - see "Open".

## Frame clock: guest time caught up to the wall clock
Below 60 fps the EE runs behind the VBlank wall grid; the IOP's sample clock is the EE cycles granted to it, so the
sound engine produced too few samples: `GOW_AUDIO_STATS` showed 15-20 % of the requested frames missing (underruns)
in gameplay at 46-51 fps, 0 at 60 fps (title, menus). The game also counts fewer VBlanks / T0 ticks than wall time
(slow motion). Fix (port/overrides/gow2_overrides.cpp `gow2VsyncWait`, GoW1's `gowFrameClock` idea): before every
vid VSync wait (0x186D38) `EeScheduler::catchUpToWall` brings guest time up to the wall clock, at most 4 fields per
frame; lags below 1/8 field are left alone, lags above 250 ms (host stalls) are dropped. `GOW_FCLK_CATCHUP=0` turns
it off; `[gow2-fps]` prints `caught_up_fields/s`.

## Movie in real time
The movie's playing loop (0x191620..0x191828 in the movie function 0x1910A8) never waits on a VBlank, so guest time
advanced only by executed cycles: 26 pictures/s (0.85x) and ~17 % audio underruns while the intro movie played
(port/ns1). `gow2MovieEndTest` wraps the loop's end test 0x191BD0 (called once per iteration, only there) and calls
`EeScheduler::catchUpToHost` (at most one field) first, as GoW1's `gowMovieStreamService` does. Result (port/ns2,
`GOW_MPEG_DIAG=1`): 30 pictures per wall second, audio produced = played, `missing=0` through the whole movie.

## Function starts found by play
- 0x28EFE0 (missing target, JALR from 0x16ADD8 through a pointer table at 0x2FD660 that 0x278xxx fills at run time):
  the pointer is built 10 instructions after its `lui`, beyond `find_functions.py`'s 8-instruction window. The window
  is now 16 instructions (a second `lui` to the same register ends it): +3 starts (0x1C90A0, 0x28CD38, 0x2BE208).
- New rule: every stack-frame prologue (`addiu $sp,$sp,-N`) right after a return is a start (0x1C0618, 0x2A9000).
  6585 starts.

## Open
- **Saves in game not verified**: the first save altar was not reached by the blind pad script (after the arena:
  the barred gate needs R1 held at the prompt, port/pm1 shots 6-10; then the lion-statue hall needs real navigation). Next: a scripted route (or a debug hook that opens the save menu of
  `goSavePoint`, strings at 0x2EBC50 / 0x2ED610, code 0x1CD00C / 0x1E3734), then save, reload from the title.
- Audio saturation in fights (~5 / s full-scale samples): check the mixer's clamp against GoW1 (sound.md, where the
  crackle fix brought it to 0).
