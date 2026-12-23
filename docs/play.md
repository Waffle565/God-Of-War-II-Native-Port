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

### One game instance machine-wide: the PC run lock (gpu-sh17, 2026-11-24)
Every script that starts `ps2EntryRunner.exe` takes `port/hw/pc_lock.sh` first (several agents' PC runs collided):
`source port/hw/pc_lock.sh; pc_lock_wait "<agent> (<what>)" [timeout s] || exit 1; trap pc_lock_release EXIT`. `PC_LOCK_POLL=<s>` sets the wait's poll interval (default 20 s; a waiter polling every 20 s can starve behind a
sequence of short runs that takes the lock again at once: port/meshcpu/htee.sh polls every 3 s).
**Slots (gow2-lock2, 2026-12-22)**: the lock has `PC_LOCK_SLOTS` slots (concurrent game runs machine-wide; default
**2** since gow2-pcq2's validation 2026-12-23; `PC_LOCK_SLOTS=1` = the old one-instance rule). Slot 0 is
`port/hw/pc_run.lock` (the old single file, so a script still running the old code counts as slot 0), slot i > 0 is
`port/hw/pc_run.lock.<i>`. A take is an atomic create of the lowest free slot file (noclobber, as the console lock) and
succeeds only while no ps2EntryRunner.exe runs beyond the other held slots (scripts without the lock still block it);
a slot whose bash pid is gone or older than `PC_LOCK_MAX_S` (4 h) is stale and removed. `PC_LOCK_EXCLUSIVE=1
pc_lock_wait ...` takes the intent file `port/hw/pc_run.excl` (stops new non-exclusive takes), then collects every slot
as it frees and holds all of them: use it for anything that measures PC fps or depends on wall-clock timing beyond the
blind pad scripts. Gap scripts (port/*/gapseq.sh) watch only slot 0 (`pc_run.lock`); takers fill slot 0 first, so a
second-slot holder only lengthens their gap to `GAP_MAX`. Unit-tested with dummy holders (2 concurrent, 3rd waits,
exclusive waits for both and blocks later takers, stale slot reclaimed, old-format holder counted, lock-less runner
blocks). **Validated (gow2-pcq2, 2026-12-23)**: tee_pq2a (RAWCPU=1) and tee_pq2b ran at the same time 09:15-09:23 on two
slots, both `shots 121 nonzero 0 noshot 0`, fight reached (~46 fps each; port/hw/ctee_pq2a.out / _pq2b.out), so the
default is 2. Runs that measure PC fps or depend on wall-clock timing take `PC_LOCK_EXCLUSIVE=1`. The validation was: Run two fight tees at once with `port/hw/ctee.sh` (takes the lock with `PC_LOCK_SLOTS=2`, runs
`port/gen/tee.sh <name> 0x3FFF35 GOW_EE_PACE_STEPS=64` on `port/fullcheck/bin_fix3`), e.g.
`bash port/hw/ctee.sh tee_lk2a GOW_GS_HW_RAWCPU=1 & bash port/hw/ctee.sh tee_lk2b &`, ideally also one fullcheck
`--quick` item at the same time (back up / restore port/fullcheck/state.json as port/ram/seq4.sh does). Pass = both tees
`shots 121 nonzero 0 noshot 0` and the fight reached (fps lines in run.log); then set the default in `pc_lock_slots()`
to 2 and list here which runs need `PC_LOCK_EXCLUSIVE=1` (PC fps measurements at least). Any false diff or route failure
-> keep 1. Take it once in the outermost script of a run sequence (checks / tee
stages), not per stage, so another agent cannot slip in between two stages of a paired measurement.
**Two slots and fullcheck's runner kill (gow2-iopnat3, 2026-12-23)**: until 34164d1, `port/fullcheck/run_port.sh` ended
each run by killing every `*\fullcheck\bin*\ps2EntryRunner.exe` on the machine, so with two slots the end of one
fullcheck / shchk run killed the run in the other slot: it shows as `CRASH exit 1 at <s>` (taskkill's exit code),
e.g. comb8's suite BOG80 / BOG85 and the pq2fix3 PEGA10 at 13 s. Now it kills only its own exe tree (Windows pid from
`/proc/<pid>/winpid`). A `CRASH exit 1` from a run that overlapped another fullcheck-type run before that commit is
not a result: rerun it.
**No focus stealing (gow2-pcq3, 2026-12-23; user: game windows popped up in front of them)**: every PC game run must
open its window hidden + unfocused and then minimized without activation: env `GOW_WINDOW_BACKGROUND=1` (runner
`ps2_runtime.cpp`: raylib FLAG_WINDOW_HIDDEN | UNFOCUSED | ALWAYS_RUN, then ShowWindow SW_SHOWMINNOACTIVE; the picture is
unchanged, fullcheck / tees always ran with it). `port/fullcheck/run_port.sh`, `port/pcsx2cmp/portrun.sh` and
`tools/vu1/run_quiet.sh` set it; since this commit `port/hw/pc_lock.sh` also exports it to every script that sources it,
so any launcher run under the lock inherits it. The offender was GoW1's gow1-pb PC runner (GoW1's trees had no
`GOW_WINDOW_BACKGROUND`; ported to ext gow1-pb, GoW1 docs/gow2-port-back.md s.7) started from a plain bash script. A new
launcher: take the lock (or set the env itself); a runner without the option: start it with SW_SHOWMINNOACTIVE
(Python `STARTUPINFO.wShowWindow = 7`, as GoW1 tools/zones.py).

## Verified (combat tutorial, 2026-11-08/09)
- **Player control**: stick up walks Kratos (camera follows him from the balcony into the arched hall), square gives
  light attacks (slash trail, "2 Hits" counter), X jumps, start opens the pause / Power Up menu ("Power Up Info").
  Shots: port/pl2 (not in git).
- **Sound**: music and SFX play in gameplay through the IOP timer and the native sound engine (`GOW_AUDIO_PCM`:
  RMS 5-6.7k per 20 s, peaks at full scale in fights, ~5.6 saturated samples/s). After the frame-clock fix below:
  299 s of audio in a 300 s run, `GOW_AUDIO_STATS` missing = 0 in gameplay (was 15-20 %) (port/pl4 vs port/pl3).
- **Muting the host output** (PC test runs: required, the PC's audio output must stay silent): `GOW_AUDIO_OUT=0` drops
  the samples at the host output only (the SPU2 callback writes zeros after draining). The device, its pacing, the
  mixer / SPU2 path, the audio clock, `GOW_AUDIO_STATS`, `GOW_AUDIO_PCM`, LIBSD traces and the shadows run exactly as
  when heard. `GOW_AUDIO=0` instead opens no stream at all (no drain: not for verification runs).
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
  found on MEMORY CARD (PS2) in MEMORY CARD Slot 1", X returns to the title (port/mc1).
- **Save and load (2026-11-09)**: in one process (port/sv9): New Game -> save-game menu (debug hook below) -> Yes ->
  "Select Save file" (10 slots) -> X -> "Overwrite God of War II file?" (cursor on No: up, X) -> "Save Complete" ->
  gameplay -> Select (pause menu: Continue / Options / Restart from last checkpoint / Quit Game; the left stick moves
  the cursor, the d-pad does not) -> Quit Game -> Yes (up, X) -> title -> Load -> slot 1 ("* Not A Save Point *", date,
  "Spartan (Normal)") -> "Loading Game from MEMORY CARD" -> gameplay at 139 s. From a fresh boot the saved card loads
  into gameplay too (port/sv7, gameplay at 25 s instead of ~40 s for New Game).
  On an unformatted card the game first asks "unformatted. Do you want to format and create a save?" (cursor on No:
  up, X) -> "Formatting Complete." -> back to gameplay; the save itself needs a second visit (port/sv4).
  Card file checks (`tools/mcls.py <card> [dir]`: superblock, FAT chains, directories): md5 before
  71dc313f... (formatted, empty save directory) -> after 6d915bc4...; superblock "Sony PS2 Memory Card Format 1.2.0.0",
  8,650,752 bytes, root holds one directory `BASCUS-97481GOWII` (index file BASCUS-97481GOWII 992 bytes, data00-10.bin
  40960 bytes each = header + 10 slots, static.ico, icon.sys). The save changes 10 pages: the directory entries'
  times, the index file (slot 1 used), data01.bin (player state, floats) with its checksum, and the two backup
  blocks. Loading leaves the card unchanged (same md5).
- **X jump** (port/svj, after loading the save, X at 40.0 and 40.35 s): 40.71 s Kratos in the air in the tucked
  double-jump pose with the camera tilted up after him, 41.21 s landing crouch. Kratos leaves the ground.

## Where the card lives (PC and Switch)
Since gow2-hw1 the saves themselves are in the native save store next to the card path (`<card>.saves/`, the card
image only migrated from and kept): [saves.md](saves.md).
- PC: slot 1 = `GOW_MC0=<file>`, else `Mcd001.ps2` next to the ELF: `God Of War II/disc/Mcd001.ps2` (GoW1's play.cmd
  uses `God Of War/disc-usa/play.mcd`, its PC release `saves/GodOfWar.sav`). Separate files, so the games never share
  a card by default. Even one shared card would be safe, as on a PS2: each game keeps its own directory (GoW II
  `BASCUS-97481GOWII`, GoW1 `BASCUS-97399G...`) inside the same card file system.
- Switch: GoW II has its own title and SD folder (`sdmc:/switch/gow2/users/<uid>/play.mcd`, docs/switch.md).

### How the card file is written (ps2xIOP memory_card.cpp; gow2-fps, ext gow2-switch)
The card is an 8 MB image in memory; the IOP's card routines only read and change that image. The file is written
behind them by one **writer thread per card** (started at the first change, joined at exit / eject / insert):
- before (update 5 and older) every page write opened, wrote and closed the file on the IOP thread, which runs on the
  EE's core: a save took ~15 s at 2-7 fps on the Switch (IOP 95 % busy, EE starved), the first save (card format, 8 MB
  file creation) ~5 s with the picture almost stopped;
- now a write marks the changed 528-byte pages and returns; the writer takes a batch under a lock (copies of the pages)
  and writes it with one open: changed pages in place, or the whole image when the file is missing or short
  (`<path>.tmp`, then renamed over `<path>`; the Switch's rename does not replace, so the old file is removed first).
- Safety as before (GoW1 docs/saves.md, kx1): the session's first change of an existing complete card first writes a
  snapshot of the card as it was to `<path>.bak` (tmp + rename) - now always before the card file itself changes,
  since the writer does that job first. A new card (file created whole by the first write) makes no `.bak` (the old
  code made one of the half-written save at the second write). Failed opens / writes are logged and the image stays in
  memory; a failed whole-file creation is retried at the next write.
- `GOW_MC_SYNC=1`: the old write-through on the IOP thread (A/B). Log: `[SIO2] card file written behind the IOP: <batches> batches, <pages> pages, <ms> ms` (at most every 2 s and at
  exit). Risk: closing the game (HOME > close) within about a second after "Save Complete" can lose that save's last
  batch (the previous card / `.bak` stay intact); a first save on a new account needs the ~5 s of the 8 MB file.
- Check: scratchpad unit test (create, page writes, second session with `.bak` = first session's card; built with
  `-fsanitize=address,undefined`): all equal.

## Debug hook: the save-game menu without a save altar (test only)
`GOW_DEBUG_SAVE=<seconds>[:<mode>]` (port/overrides/gow2_overrides.cpp, VSync hook): once, from `<seconds>` after the
first VSync wait, when the game state word 0x2D8EC0 is a gameplay state (0xB / 0xF / 0x10), it writes `<mode>`
(default 1) to 0x2D84C4. The main loop 0x1DD6E0 then calls 0x25AA00(mode) and clears the word; that is the call a save
altar makes (its script command in 0x1D99D0 sets 0x2D84C0 = altar type, 0x26BB28 maps it to mode 1 or 8). 0x25AA00
stores the mode in the UI variable `SaveGame_Event` (UI object *0x2D85E4 + 0x380; the names / offsets are registered
by 0x1E1CD0) and sets the game state to 0x11 (save menu); 0x13 = card dialogs, 0x14 = writing. Game states seen:
1 / 3 title, 4 New Game start, 5 / 6 load, 9 level load, 0xB gameplay, 0xC pause menu, 0xD Power Up menu. It also logs
every game state change (`[gow2-save]`). Not for normal play.

## Audio clipping in fights (2026-11-09)
- `GOW_SND_CLIPSTATS=1` (sound_engine.cpp) prints every 5 s the frames whose final mix left the 16-bit range, the
  peaks per core, the most sounding voices and the core volumes. In fights both cores' voice sums pass full scale
  by themselves (core 0 up to ~45000, core 1 up to ~39000, up to 48 voices sounding) while MVOL is 0x3FFF on both
  cores and core 1's AVOL 0x7FFF, i.e. full: the levels are the game's own, not a volume decoding error (no voice uses
  sweep-mode volumes). PCSX2's mixer (Mixer.cpp `spu2Mix` / `MixCore`) saturates the same sums (clamp_mix per core,
  before the master volume), so a faithful SPU2 clips there as well.
- GoW1's crackle fix (GoW1 docs/sound.md, 2026-10-12) was not a clamp change: the output dropped blocks of samples
  when its buffer ran over the latency target; GoW II has that fix already (`missing=0`, `dropped=0` in gameplay).
  What GoW II lacked were GoW1's kx1 mixer fixes (from KIexster): an exponential release / decay step is
  `(step * envelope) >> 15` (the division stopped near 0x0FFF, so released voices kept sounding and stacked up) and
  the master mix in 64 bits. Both are now in the `gow2` branch, identical to `gow2-switch`.
- Fix where the mixer clamps (`SoundEngine::step`): an output limiter. When the stereo frame would pass 32000
  (-0.2 dB), the gain drops at once to what fits and returns to 1 with a 100 ms time constant; below that it does
  nothing, so mixes that never clip are unchanged sample for sample. `GOW_SND_LIMITER=0` turns it off. It is right for
  GoW1 too (same engine; GoW1's measured zones never reach full scale, so nothing changes there) but is only in GoW II's
  `gow2` branch so far.
- Measured (same pad script: Skip Cutscenes, 2 min of walking + square / triangle in the balcony arena,
  `GOW_AUDIO_PCM`, full-scale = |sample| >= 32767):

  | Build | full-scale samples/s (whole run) | worst 20 s window |
  |---|---|---|
  | before (port/bin_play runner, port/sv0) | 25.6 | 125.8 |
  | kx1 mixer fixes, no limiter (port/sv1) | 12.6 | 28.3 |
  | kx1, `GOW_SND_LIMITER=0` (port/aud_lim0) | 13.3 | 36.5 |
  | kx1 + limiter, default (port/aud_lim1) | 0 | 0 (peak 32000) |

  The sv0 / sv1 runs ran beside a WSL build (25-35 fps), aud_lim0 / 1 at 40-55 fps; fight intensity differs run to
  run (pre-limiter over-range frames 3504 vs 1184 in the two A/B runs). Per-window RMS 5.5-7.6k, `missing=0` in
  gameplay. The limiter's gain went as low as 0.53 (-5.5 dB) for a moment in the heaviest fights.

## Frame clock: guest time caught up to the wall clock
Below 60 fps the EE runs behind the VBlank wall grid; the IOP's sample clock is the EE cycles granted to it, so the
sound engine produced too few samples: `GOW_AUDIO_STATS` showed 15-20 % of the requested frames missing (underruns)
in gameplay at 46-51 fps, 0 at 60 fps (title, menus). The game also counts fewer VBlanks / T0 ticks than wall time
(slow motion). Fix (port/overrides/gow2_overrides.cpp `gow2VsyncWait`, GoW1's `gowFrameClock` idea): before every
vid VSync wait (0x186D38) `EeScheduler::catchUpToWall` brings guest time up to the wall clock, at most 4 fields per
frame; lags below 1/8 field are left alone, lags above 250 ms (host stalls) are dropped. `GOW_FCLK_CATCHUP=0` turns
it off; `[gow2-fps]` prints `caught_up_fields/s`.

## Frame pacing: how the game picks 60 / 30 fps and what is frame-rate dependent (gow2-ee1, 2026-11-15, read from the code)
GoW II has no per-scene 30 / 60 fps mode: it is a 60 fps game with a variable time step, the same engine code as GoW1
(GoW1 docs/benchmark.md "Fixed frame step", 0x17D778).
- **Frame clock 0x18A0E0** (called from 0x187498 / 0x187540; a copy of its first half is inlined in vid::WaitForDMAComplete
  0x186E08): T0 COUNT (0x10000000, BUSCLK/256) extended to 64 bit (last raw 0x2FD2F8, high part 0x336F20), ticks since
  the previous frame start (0x2D80F0) -> 0x2D80EC; `fields = clamp(ticks / 96.1 / 100, 1, 4)` (NTSC constant only,
  no PAL branch), then `max(fields, 60 / target)`; **step = fields / 60 -> 0x2D80D8**, **scaled step = step x 0x2D80BC
  x 0x2D80C0 -> 0x2D80DC**. Flags 0x2D80E0 (initial 5): bit 0 = measure (else the step is the minimum), bit 1 = one-shot
  "use the minimum" (cleared by the clock).
- **Target fps 0x2D80B8 = 60** (initial .data value) and no instruction in the 6588 generated functions writes it (no
  direct store, no address build of 0x2D80B8): the minimum step is always 1 field. The time scale 0x2D80C0 is written
  only by 0x24C398 (slow motion / pause effects); 0x2D80BC is never written (1.0).
- **Who uses the step**: 36 functions read the step 0x2D80D8 and 77 the scaled step 0x2D80DC (animation, camera,
  effects, the object updates 0x193218..0x1FFB48 ...): the logic is dt-scaled, not frame-counted.
- **Pacing**: vid::WaitForDMAComplete 0x186E08 waits for the GS FINISH flag (0x2D8104), then the vid VSync wait 0x186D38
  with `a0 = 60 / target = 1`: wait until at least one VBlank has been counted (0x2D8108, incremented by the VBlank
  handler 0x18A3C8) since the last wait, then clear the count. On the PS2 a frame that misses a field therefore shows for
  2 fields (30 fps), 3 (20 fps)...; the measured step follows, so game speed is the same at any rate. That quantised
  drop is the "30 / 60 depending on scene" seen on hardware; it is load, not a mode.
- **In the port**: `gow2VsyncWait` (gow2_overrides.cpp) replaces 0x186D38 and paces on the host; with `catchUpToWall`
  (above) guest T0 follows the wall clock, so at 40 fps the game measures 1.5 fields per frame and steps 25 ms: correct
  speed, no slow motion, not quantised to 30.
- **What forcing 60 in fights would mean**: nothing to force; the game asks for 60 everywhere. Showing 60 needs every
  frame's work under 16.7 ms on every thread (GameThread, GSWorker, GSStage, GSThread, GPU). The only pacing lever the
  game has is the other way: target 30 (0x2D80B8 = 30 -> minimum step 2 fields) would halve the game's frames per second
  at the same game speed; not wanted. Below 1 field the clock still counts 1 field (the [1, 4] clamp), so a host frame
  shorter than 16.7 ms only adds game time if the host does not wait for the VBlank grid (it does: catchUpToWall keeps
  guest time on the wall clock).
- Not checked at run time yet: the value of 0x2D80B8 / the step in fights (static reading only; a `[gow2-fps]` field for
  them is planned in the next ee1 build).

## Movie in real time
The movie's playing loop (0x191620..0x191828 in the movie function 0x1910A8) never waits on a VBlank, so guest time
advanced only by executed cycles and by the VSync waits of the MPEG stub's picture pacing: 26 pictures/s (0.85x) and
~17 % audio underruns while the intro movie played (port/ns1). `gow2MovieEndTest` wraps the loop's end test 0x191BD0
(called once per iteration, only there) and brings guest time up to the wall clock first
(`EeScheduler::catchUpToWall`, at most 4 fields per call; lags below 1/8 field are left alone, a lag above 250 ms is
dropped as a host stall).

The first version used `catchUpToHost` (at most the cycle of the VBlank that is due, i.e. one field per iteration). That
was enough on the PC (port/ns2: 30 pictures per wall second, audio produced = played) but not on a host that needs
more than ~1/60 s per iteration: the game waits for its next picture by polling (the demux step 0x192D20 runs
~1.4 million times per second on the PC), and what it waits for (audio ring space, the picture's VSync tick) only
comes as guest time advances, which the polling itself barely moves. On the Switch guest time, the pictures and the
movie sound all ran at ~0.55x (docs/switch.md "Update 3 console run": EE thread 96 % busy, mostly that polling).
Reproduced and checked on the PC with a simulated slow host (`GOW_MOVIE_HOSTLOAD_US`, runs port/mov_*, not in git):

| run | catch-up | host load per iteration | iterations (= pictures) / s | guest VSyncs / s | audio produced vs played |
|---|---|---|---|---|---|
| mov_host | catchUpToHost (old) | 25 ms | 17-19 | 34-37 | behind (as on the console) |
| mov_wall | catchUpToWall | 25 ms | 23-24 (25 ms + the host's 60 Hz present) | 60 | equal |
| mov_wall12 | catchUpToWall | 12 ms | 30.0 | 60 | equal, 3120 pictures in 104 s |
| mov_wall0 | catchUpToWall | none | 30.0 | 60 | equal, 3120 pictures in 104 s |

With guest time at real time the demux polling only fills the wait for the next picture; the picture rate is then
limited only by the loop's real work per picture (decode ~3.6 ms on the console). A host slower than 1/30 s per
picture still plays the sound at real time, the pictures fall behind it (the stub shows late pictures at once and
does not drop any).

Test switches (overrides): `GOW_MOVIE_DIAG=1` prints `[gow2-movie] iter/s vsync/s caught_fields/s` and the host
time / calls of the loop's callees (nodata callback 0x192BA8, demux step 0x192D20, picture 0x191AB0, sound drain
0x191B58) every 5 s; `GOW_MOVIE_HOSTLOAD_US=<us>` spins that long per iteration (a slow host on the PC);
`GOW_MOVIE_CATCHUP=host` the old catch-up for A/B; `GOW_FCLK_CATCHUP=0` no catch-up at all.

## Function starts found by play
- 0x28EFE0 (missing target, JALR from 0x16ADD8 through a pointer table at 0x2FD660 that 0x278xxx fills at run time):
  the pointer is built 10 instructions after its `lui`, beyond `find_functions.py`'s 8-instruction window. The window
  is now 16 instructions (a second `lui` to the same register ends it): +3 starts (0x1C90A0, 0x28CD38, 0x2BE208).
- New rule: every stack-frame prologue (`addiu $sp,$sp,-N`) right after a return is a start (0x1C0618, 0x2A9000).
  6585 starts.

## Open
- Saves at a real save altar not reached by play (the debug hook stands in for it); its mode / type may differ from
  the hook's mode 1 (the menu, slot list and card I/O are the same code).
