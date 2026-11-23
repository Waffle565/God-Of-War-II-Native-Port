# PCSX2 comparison (external picture reference)

Every exactness check of the native renderer compares the port against itself (GPU path vs the native CPU path). This
file compares the port's **PC build** with **PCSX2** (the reference emulator) at the same game moments. PCSX2 is only an
outside oracle: nothing from it goes into the port (zero-emulation rule). First pass: 2026-11-23 (agent pcsx2cmp).

## Setup (port/pcsx2cmp/, scripts in git, runs / binaries / cards not)
- **PCSX2**: a private copy of GoW1's portable PCSX2 2.8.2 (`God Of War/ref/pcsx2`, copied without its states / cards /
  snaps; the GoW1 copy is not touched) in `port/pcsx2cmp/pcsx2/`, BIOS scph39001 (USA), ISO
  `D:\Claude Archive\GoW-Archive\gamedata\gow2\iso\God of War II (USA).iso` read in place. `inis/PCSX2.ini`: D3D11,
  upscale x2 (1024x896 = the port's 2x frame), screenshots at internal resolution uncorrected (PNG, F8), F9 = toggle
  software renderer, PINE on slot 28012, sound muted, widescreen / no-interlace patches off. The GameIndex GS fixes of
  SCUS-97481 (halfPixelOffset 5, alignSprite, autoFlush, nativeScaling) apply to the HW renderer as usual.
- **Port**: `port/pcsx2cmp/bin/ps2EntryRunner.exe` = copy of `port/sh/bin7` (ext gow2-sh 43706d1 = the PC code of the
  console default update_sh13), run with the Switch defaults of `gs_mesh.h`: `GOW_GPU_MESH=0x3FFF35
  GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1` (part B on), `GOW_NATIVE_MC2=0` (the .ps2 card image is the save medium, so
  both read the same file), silent, background window, no host pad, pad script `GOW_PAD_GUION`, frames from
  `GOW_PAD_CAPTURAS`. `GOW_DEBUG_SAVE=99999` only logs the game state word 0x2D8EC0.
- **Card**: `port/pcsx2cmp/cards/rhodes.ps2` (gitignored): an empty card PCSX2 created, formatted + saved by the port
  (debug save menu at the start of gameplay, run mk4; "* Not A Save Point *", Spartan). Loading it puts Kratos at the
  start of the first fight in both.
- Scripts:
  - `pcsx2drv.py`: starts PCSX2 with `-batch -nogui`, `SW_SHOWNOACTIVATE`, `LockSetForegroundWindow` during start-up
    and its windows moved off screen (no focus is taken; a minimized PCSX2 or one pushed to HWND_BOTTOM ignores posted
    keys / screenshot hotkeys), posts keys to its windows by PID, PINE read / write, F8 screenshots, kills only its own
    process tree.
  - `pcsx2seq.py <run> <card> "<steps>"`: step list (`st=` wait for game states, `k=` pad, `s=` shot, `sw` renderer
    toggle, `mem=` PINE write) -> `runs/<run>/*.png` + `seq.log`.
  - `portrun.sh <run> <secs> <pad script> <captures> [ENV=..]`: one port run (refuses to start while its own runner is
    alive, kills only that exe).
  - `compare.py pairs.txt shots`: per pair the port frame closest to the PCSX2 frame (lowest mean abs diff after a
    +-3 px shift search, at 512x448), montage PCSX2 | port | diff x4 and the score table (`shots/scores.md`);
    `imgcmp.py` (PNG via System.Drawing -> BMP, numpy only), `crop.py` (magnified crops), `sheet.py` (contact sheets),
    `bisect_menu.sh` (GOW_GPU_MESH bit bisection on the load menu).
- Flows used: title (6 s after state 3) -> Load (stick down, X) -> slot list -> X -> "Load Complete" -> X -> gameplay
  (state 0xB) -> Start (Power Up menu, state 0xD) -> X (Athena's Blades page). New Game (X, X) for the intro scenes.

## Results (montages in port/pcsx2cmp/shots/, PCSX2 | port | diff x4; not in git (repo rule `port/*/shots/`), rebuilt from the kept runs by `python -I port/pcsx2cmp/compare.py port/pcsx2cmp/pairs.txt port/pcsx2cmp/shots`)
Scores (`shots/scores.md`, 512x448, after the shift search): mad = mean |diff| (0-255), PSNR.
| shot | mad | PSNR | note |
|---|---|---|---|
| title (HW / SW ref) | 9.6 / 9.5 | 24.8 | cloth animation + lifted blacks (4) |
| load slot list | 7.6 | 24.4 | fire missing (2), haze, date text (explained) |
| Load Complete | 6.5 | 26.2 | fire missing (2) |
| gameplay start / fight / tutorial | 26-34 | 13-16 | different room shell (1) |
| Power Up info (HW / SW ref) | 2.2 / 3.0 | 32.4 / 27.1 | button glyph (5), SW text sharper |
| Athena's Blades page | 3.9 | 29.5 | same |
| intro cutscene, Athena close-up (best frame) | 4.1 | 31.0 | same (luma percentiles equal within 1) |
| save menu ("Gaia has given you...", fading in; HW / SW ref) | 0.6 / 1.2 | 37.7 / 31.6 | same |

### Real differences, ranked
1. **Rhodes start (first fight room): the port shows an open terrace at night (sea, cliffs, star sky, broken parapet)
   where PCSX2 shows a closed hall** (back wall with two tall arched stained-glass windows, pillars, side walls, a domed
   ceiling with a skylight, an intact railing) - `shots/06_fight_sw.png` (PCSX2 software renderer), more in
   `shots/more/05_start_hw.png`, `07_fight_hw.png`, `08_tutorial_sw.png`. Floor, lion statues, lamps, Kratos, enemies
   and HUD match in position. PCSX2 HW and SW agree; reached the same way by Load and by New Game. The port shows it
   on the exact path too (`GOW_GPU_MESH=0`, run L2), so not the GPU mesh path, and it is old (play.md's "balcony arena"
   2026-11-08). Either the room's shell geometry is not drawn (and the vista behind it shows), or the game selects
   another state / visibility set of the level (the broken parapet suggests a "destroyed" variant). Not yet narrowed.
2. **Menu backdrop: the brazier fires are missing** (load slot list, "Load Complete"): PCSX2 draws two bright fires at
   the left / right braziers, the port draws the braziers empty - `shots/03_loadlist.png`, `04_loadcomplete.png`,
   `c_brazier_3way.png`. Same on the exact path (run L3). Torch fires inside cutscenes are drawn (Athena scene), so it
   is this effect / menu, not fire in general.
3. **GPU mesh path (Switch default mask) shades the menu braziers / columns wrong**: smooth chrome-like highlights,
   brighter, the carved detail lost; the exact path matches PCSX2 - `shots/c_brazier_3way.png` (PCSX2 | port default |
   port `GOW_GPU_MESH=0`). Bisection on the "Load Complete" frame (brazier crop, mean abs diff vs the exact path):
   0x3FFF35 3.19, 0x3F0000 0.14, 0xFF35 3.24, 0x35 0.39, 0xF00 3.25, **0x100 3.21**, 0x200 0.24, 0x400 0.63: **family 8 (`GOW_GPU_MESH` bit 0x100, unlit kind 2 and its Div loop, native-render.md "Kind 2")** alone reproduces it. The GPU checks (VCHK / SETCHK) only
   ran on gameplay / fight routes, never on this menu. **Fixed (gpu-sh9, ext gow2-sh 5959401)**: Z rounding differed
   between the raw stages and the mesh / CPU paths, a mesh layer over a raw layer failed its ZTST GEQUAL
   ([gpu-mesh.md](gpu-mesh.md) section 20); the menu is now in the standard PC checks (below).

## Menu check (part of the standard PC exactness checks since gpu-sh9)
`bash port/pcsx2cmp/menucheck.sh <runner dir under port/pcsx2cmp> [stages]` (copy the PC build's ps2EntryRunner.exe to
`port/pcsx2cmp/bin_<name>/`, gitignored): the load-menu route above with the Switch default mesh configuration;
1 CHECK + KEYCHK + VSTATE, 2 VCHK=3 + SETCHK, 3 VCHK=4, 4 tee (GPU mesh vs CPU, 17 menu presents, **without**
`GOW_GS_HW_RAWCPU=1`: the fight tee's RAWCPU=1 hides faults between raw and mesh batches), each with the brazier crop's mean
abs diff against the exact run L3 (~3.9 / ~1.0 is correct, the fault gave 6.2). One menu run: `port/sh9/menu.sh <run> [ENV..]`.
4. **Title screen and menu backdrop look hazier**: blacks lifted and highlights lower on the port (title luma
   percentiles 5 / 25 / 99 %: PCSX2 1.2 / 13.0 / 137, port 4.5 / 19.5 / 118; load list 4.8 / 15.2 vs 7.0 / 19.0),
   both port paths alike - `shots/01_title_hw.png`. Cutscene frames have the same luma distribution as PCSX2, so it is
   specific to these screens (a full-screen glow / fog pass), not a global colour error.
5. **Button glyph dimmer**: the X glyph in the Power Up text is a darker, less saturated blue on the port -
   `shots/c_powerup_icons.png` (small).

### Differences that are explained (not bugs)
- Save date on the slot list: PCSX2 21:31:30, port 18:01:30 for the same card: the game converts the card's Japan
  time with the console's time zone; PCSX2's BIOS NVM time zone differs from the PC's (the port uses the host's).
- The port shows "Loading Game from MEMORY CARD" for a few seconds, PCSX2 goes to "Load Complete" almost at once
  (load timing only).
- Edges everywhere in the diffs: PCSX2 software renderer is native 512x448 (sharp), the port is 2x then averaged;
  sub-pixel offsets of the upscaled HW renderers. Animation phase (title cloth, idle) where frames are not identical.
- Aspect: both render the same 4:3 projection (the Athena close-up matches at mad 4.1 with no scaling); the port
  presents its frame at 16:9 (`gs_host_present.cpp`, displayAspect 16/9) while the runtime reports OSD screen type 4:3 (`Runtime.h`; the game's widescreen
  flag 0x2D86D8 was not read), i.e. stretched 4:3 on a 16:9 screen, as PCSX2's "Stretch" / 16:9 output would show it. Whether
  that is wanted is a product decision (PCSX2 default shows 4:3 pillarboxed); not checked on the console.

## Not compared (yet) and why
- Save menu: compared only while fading in (PCSX2 reached it by the PINE write 0x2D84C4 = 1 in state 0xB, the
  port's debug-save hook does the same write); the slot page of the save menu was not compared.
- Pause menu (Select) and HUD alone: gameplay frames differ by finding 1, so the HUD was only checked by eye (health /
  magic bar, orb counter: same).
- Later levels / fights with particles or fog: need saves further in; the card holds only the start.
- Frame-exact gameplay: timing differs (wall-clock pad script vs posted keys); menus and cutscene best-frame matches were
  used instead.
- Console: not used (another agent owns it).
