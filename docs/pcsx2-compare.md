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
| load slot list | 7.6 (4.25 after 1c89334 + fa427c8) | 24.4 (27.2) | fire missing (2, fixed), haze (4, fixed), date text (explained) |
| Load Complete | 6.5 (2.0 after 1c89334 + fa427c8) | 26.2 (35.9) | fire missing (2, fixed) |
| gameplay start / fight / tutorial | 26-34 | 13-16 | different room shell (1) |
| Power Up info (HW / SW ref) | 2.2 / 3.0 | 32.4 / 27.1 | button glyph (5), SW text sharper |
| Athena's Blades page | 3.9 | 29.5 | same |
| intro cutscene, Athena close-up (best frame) | 4.1 | 31.0 | same (luma percentiles equal within 1) |
| save menu ("Gaia has given you...", fading in; HW / SW ref) | 0.6 / 1.2 | 37.7 / 31.6 | same |
| pause menu (Select in gameplay; runs P3 / c5) | 4.3 | 30.7 | same (the blurred backdrop is a different gameplay moment) |
| pause -> Options page | 4.9 | 30.0 | same (values, layout; backdrop as above) |
| save prompt ("Gaia has given you...", settled; gow2-cmp2 V2 / W2) | 0.6 | 37.7 | same |
| save slot page (HW / SW ref) | 2.9 / 4.1 | 27.0 / 23.5 | same (selection frame 255,255,204 in both; date text as on the load list) |
| "You are dead" (HW / SW ref; card lv_Rhod15, V8 / W4) | 0.9 / 1.6 | 34.3 / 29.2 | same; the fly-in rays before it match by eye (phase-bound) |

### Real differences, ranked
1. **Rhodes start (first fight room): the port shows an open terrace at night (sea, cliffs, star sky, broken parapet)
   where PCSX2 shows a closed hall** (back wall with two tall arched stained-glass windows, pillars, side walls, a domed
   ceiling with a skylight, an intact railing) - `shots/06_fight_sw.png` (PCSX2 software renderer), more in
   `shots/more/05_start_hw.png`, `07_fight_hw.png`, `08_tutorial_sw.png`. Floor, lion statues, lamps, Kratos, enemies
   and HUD match in position. PCSX2 HW and SW agree; reached the same way by Load and by New Game. The port shows it
   on the exact path too (`GOW_GPU_MESH=0`, run L2), so not the GPU mesh path, and it is old (play.md's "balcony arena"
   2026-11-08). **Fixed (pcsx2-fix, ext gow2-cmp 89e0318)**: a GS depth clear the port dropped. The GS draw lists of
   both (PCSX2 GS dump vs the port's `[gs-hw-dump]`, `seqcmp.py`) are the same draws with the same boxes, except one
   VIF DIRECT packet (DMA CALL to EE 0x4767C0 from the frame's chain): after the distant vista (sky, sea, city, which
   write Z) a 512x224 sprite strip with **FRAME = PSMZ24 at the scene's ZBP** (colour 0 -> rows 0-223 of the depth) and
   its own **ZBUF Z24 at ZBP + 56 pages** (vertex Z 0 -> rows 224-447) clears the whole depth; the hall shell (ZTST
   GEQUAL, Z ~0x8039xx, below the city's ~0x81xxxx) then covers the vista. The backend's `submit()` skipped every
   non-colour FRAME (`skippedPsm`), so the vista's depth stayed and every shell draw failed its Z test (RT dumps: 18
   draws with 0 changed pixels). `submitDepthWrite` turns such a draw into depth-only draws into the target whose depth
   is at FBP (plain form: no texture, one colour, blend output Cs, no alpha / destination alpha test, ZTST ALWAYS; the
   own-ZBUF part when it lies whole page rows inside that depth). `GOW_GS_HW_ZFRAME=0` = old drop. Hall now matches
   (`port/cmp/shots/b2/12_start_g1.png`; start / tutorial mad 13.5 -> 7.5 / 14.4 -> 9.3, fight frames are timing-bound).
2. **Menu backdrop: the brazier fires are missing** (load slot list, "Load Complete"): PCSX2 draws two bright fires at
   the left / right braziers, the port draws the braziers empty - `shots/03_loadlist.png`, `04_loadcomplete.png`,
   `c_brazier_3way.png`. Same on the exact path (run L3). Torch fires inside cutscenes are drawn (Athena scene), so it
   is this effect / menu, not fire in general. **Fixed (pcsx2-fix, ext gow2-cmp fa427c8)**: a VU1 MAX semantics
   regression, not the GS. The fire is the particle program (family 16, `SubmitMesh`, sprite form 0x1488: 106 quads per
   brazier, textured T4 0x3630 / CLUT 0x3781, ALPHA 0x48, ATST GEQUAL 0x60 with AFAIL RGB_ONLY, so on the GS every fire
   fragment fails the alpha test and is drawn by the RGB-only write). Its corner c takes its UV through
   `max.x vf4, vf17, vf17` (the integer 0x400 = 64 texels, a denormal as a float). The hardware compares MAX / MINI
   operands as integers, so a register with itself is a raw copy; gow2-vu1b had made npart's `maxSelf` flush the word
   like the exact engine, so corner c's UV became (0, 0): both triangles of every quad sampled only the texture's top row
   / left column (palette entry 3: black, alpha 1) and the blend Cs * As + Cd changed nothing. Found with
   `GOW_GS_HW_TRACETBP=3630 GOW_GS_HW_TRACESEC=51.5` (the entry was `SubmitMesh`, not the run ring; the CPU expansion's
   corners read uv (64,0) (0,0) **(0,0)** (0,64) against PCSX2's (64,0) (0,0) (64,64) (0,64)) and `GOW_GS_HW_TBPMOD`
   (the batch drew only with the blend off, and then black). Now `g_vuHwMinMax` (self MAX / MINI = raw copy) is on by
   default in the interpreter, the compiled programs (vector form, fs == ft) and npart's `maxSelf`;
   `GOW_VU1_SELFMINMAX=0` = old. Each fire batch now changes ~15 000 host px by +63 / +20 / +13 RGB (PCSX2: ~3 650 px at
   1x, +70 R). No GS shader text changed. `GOW_VU1_HWMINMAX=1` (all MAX / MINI forms as the hardware) also fixes it but
   routes the compiled programs' MAX / MINI through the interpreter; it stays off.
   **PC checks of gow2-cmp fa427c8** (`port/cmp/checks.sh`, `port/cmp/checks2.out`): CHECK bad 0, KEYCHK differing 0,
   part-vstate data diffs 0, VCHK=3 bad 0, VCHK=4 bad 0; tee RAWCPU=1 121 shots, 10 nonzero, one above max 11 (present
   10900: 1.0 % of pixels, max 100, the hall's stained-glass window edge: the same GPU-mesh-vs-CPU difference as 10350 /
   10750 before). `menucheck.sh bin_cmp3`: CHECK / KEYCHK / VCHK=3 / VCHK=4 all 0 bad; its tee shows the family-8 brazier
   fault (~20 % of the menu pixels, max 63) because gow2-cmp lacks gow2-sh 5959401 (item 3), and its brazier crop
   numbers no longer mean anything against run L3 (L3 has no fire).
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
abs diff against the exact run L3 (L3 predates the haze fix 1c89334: before it ~3.9 / ~1.0 was correct and the fault gave 6.2; with it a correct frame gives ~5.9 / ~3.3, so judge by the tee and the crop, port/pcsx2cmp/crop.py). One menu run: `port/sh9/menu.sh <run> [ENV..]`.
4. **Title screen and menu backdrop look hazier**: blacks lifted and highlights lower on the port (title luma
   percentiles 5 / 25 / 99 %: PCSX2 1.2 / 13.0 / 137, port 4.5 / 19.5 / 118; load list 4.8 / 15.2 vs 7.0 / 19.0),
   both port paths alike - `shots/01_title_hw.png`. Cutscene frames have the same luma distribution as PCSX2, so it is
   specific to these screens (a full-screen glow / fog pass), not a global colour error. **Fixed (pcsx2-fix, ext
   gow2-cmp 1c89334)**: not the fog (its alpha and lerp match PCSX2's draw dumps to the value) but the glow: downsample
   -> 64x64 ping-pong sprites at u = x + 1 / u = x -> upsample -> additive composite (ALPHA 0x48). On the GS each pass is
   a 2x2 mean (bilinear at the pixel's integer sample point) truncated per lerp, so the glow blurs and loses energy
   (PCSX2 mean 23.9 -> 20.4 over the ping-pong); the port's rtNative read sampled at the host pixel's own point (the
   second host pixel of a PS2 pixel read one texel) and lerped in float with rounding (24.6 -> 25.0): a brighter glow.
   Now every host pixel of a sprite's rtNative read uses the GS sample point (`uNativeTexel = -scale`, all slopes) and
   the lerps are the GS's (`c0 + floor((c1 - c0) * w)`, horizontal then vertical; bit-exact against PCSX2's software
   renderer on one pass pair). `GOW_GS_HW_RTNATIVEPT=0` = old. Title mad 9.6 -> 3.9 (luma p5 / p25 / p99 now 2.5 / 15.4
   / 126 vs PCSX2 1.0 / 13.7 / 125), load list 7.6 -> 6.0, Load Complete 6.5 -> 3.9 (`port/cmp/shots/b2/`). The same
   glow runs in gameplay (start frame mean RGB was ~+10 over PCSX2, now ~+4). **The deko3d table must be rebuilt**
   (fragment source changed). **PC checks of gow2-cmp 1c89334** (`port/cmp/checks.sh`): CHECK + KEYCHK differing 0, VCHK=3 bad 0, VCHK=4 bad 0
   (2 x ~27.5 M verts); tee RAWCPU=1: 121 shots, 8 nonzero, two large (presents 10350 / 10750: 5.9 / 8.1 % of pixels,
   max 206) in the **now visible hall** (stained-glass window, GPU mesh vs CPU): the hall was never drawn before, so the
   earlier tee runs could not see this; whether it is a GPU-mesh-path fault in those draws is for the mesh owner
   (`port/cmp/shots/ck5/10750_side.png`).
5. **Button glyph dimmer**: the X glyph in the Power Up text is a darker, less saturated blue on the port -
   `shots/c_powerup_icons.png` (small). **Explained, not a render error (pcsx2-fix)**: the glyph draw is the same in
   both (untextured strip, bbox 268-278 x 185-196, colour 0x7a7acc, ALPHA 0x44 with As 0x80, on the exact path too), and
   the port's render target holds it exactly (RT dump of the Power Up frame, run `port/cmp/runs/c3`: 87 host px all
   (122, 122, 204), PCSX2's shot: 85 px, peak 204). The dimming is the PCRTC: the game outputs PMODE 0x8023 (both
   circuits, MMOD, ALP 0x80) with DISPFB1 DBY 1 and DISPFB2 DBY 0, i.e. every TV line is the 50 % mean of two frame
   lines (the PS2 anti-flicker filter); the port's present reproduces it (capture peak 185, mean 137 over the glyph),
   while PCSX2's default "PCRTC Anti-Blur" drops the offset circuit. The same halving softens every thin horizontal
   detail (text edges) in all port captures. Whether a progressive screen should keep the TV filter is a product choice
   (it does not matter for the Switch's button letters, which replace this glyph: [switch.md](switch.md) "Button
   icons"); not changed. **Since gow2-af (2026-11-27): removed by default** (`GOW_DISPLAY_ANTIBLUR`, PCSX2's Anti-Blur
   rule; glyph peak now (122, 122, 204) as in PCSX2): [native-render.md](native-render.md) section 26.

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

## Draw-level comparison (pcsx2-fix tooling, port/pcsx2cmp/ + port/cmp/)
- PCSX2 side: `pcsx2seq.py ... k=F6*0.1` saves a GS dump of one frame (`GSDumpSingleFrame`, uncompressed), `ss=<slot>`
  a savestate over PINE (`p2s.py` extracts eeMemory.bin etc.: zstd members). `gsdump.py <dump.gs> --merge [--uploads]`:
  the frame's draw list in the port's `[gs-hw-dump]` terms (path / transfer index per draw). `gsreplay.py <dump.gs> <dir>`:
  replays the dump in the private PCSX2 with its per-draw dumps on (software renderer, 1x): `NNNNN_context.txt`,
  `_vertex.txt`, `rt0` / `rt1` (target before / after), `rz0` / `rz1` (depth), with `SaveTexture` the texture / CLUT.
- Port side: `[gs-hw-dump]` (`GOW_GS_HW_DUMPAT=<s> GOW_GS_HW_DUMPALL=1`), RT dumps per batch
  (`GOW_GS_HW_RTDUMPAT / RTDUMPFBP / RTDUMPRANGE`, read with `rtsheet.py`), `GOW_GS_HW_ZPROBE=<tbp>[:n]` (depth under a
  textured batch; with `GOW_GS_HW_RAWCPU=1` for raw batches), `GOW_RAMDUMP=<s,..>` (overrides: EE RAM to
  gow_ram_<n>.bin). Alignment: `seqcmp.py <draws.txt> <run.log>`, `texcmp.py`; stage compare `port/cmp/stagecmp.py`,
  `port/cmp/glowcmp.py`. Runs: `port/cmp/run.sh` (own lock, `CMPBIN=`), `port/cmp/runload.sh` (load flow retried when
  the title misses the wall-clock pad script, which happens ~1 run in 3).
- Per-block tracing (pcsx2-fix, ext gow2-cmp 0bcc01b): `GOW_GS_HW_TRACETBP=<tbp>[:n]` logs which backend entry
  (`Submit`, `SubmitRun`, `SubmitKicks`, `SubmitKicksRun`, `SubmitKicksRing`, `SubmitMesh`) receives draws textured from
  that block, the CPU expansion of such mesh batches (vertex count, kicks, colour range, first corners), and with
  `GOW_GS_HW_TRACESEC=<s>` (from that time on) the CLUT and index histogram each such batch reads and the pixels it
  changed (with the alpha plan and blend factors). `GOW_GS_HW_TBPMOD=<tbp>:<bits>` redraws that block's mesh batches
  with 1 ZTST ALWAYS, 2 no alpha test, 4 no blend, 8 DECAL; `GOW_GS_HW_PLAINTBP` covers mesh batches too.
  `port/cmp/firediff.py <run>`: changed pixels per batch of an RT dump window.

## Other levels by editing the card (gow2-cmp2, gow2-cmp5; port/cmp2/)
- The save record (`BASCUS-97481GOWII/data00.bin` .. `data10.bin`, 40960 bytes, unencrypted; written by EE 0x26BD98,
  read by 0x26BE68, both through a byte stream 0x26C460 / 0x26C578): u32 magic 0xCAFEBAD4, u32 version, two level slots
  (name[0x14] + flag byte at 0x08 / 0x1d: "" / "Rhod10" flag 1), a third name at 0x32, then fixed blocks copied from EE
  globals (0x26C1D0 / 0x26C320): **A 0xA0 bytes at 0x46 = the hero record EE 0x3357E0 (+0 Kratos' 4x4 world matrix,
  translation at save 0x76)**, B 0x410 at 0xE6 = the camera stack EE 0x337A48 (+4 count, 0x80-byte records from +0x10:
  camera name "RCM_shellCCIntro" at 0xf6, its WAD "WAD_R_ShellA" at 0x10e, camera data from 0x11e), C 0xE4, D 0x1CC,
  E 0x98, F 0x10, G 0x3C, H 0x80, then entity states (hash, value pairs); the last u32 is the sum of all other u32
  words. gow2-cmp2 had taken 0x11e for Kratos' position: it is the camera record, which is why its edits failed.
- **Level start positions**: each level WAD that can be started on its own holds an `ESC_gostart` script entity
  (SCR_Entities, "8:Hero" "Start") whose 4x4 matrix sits 0x3c bytes after the name; for RHOD10 it is the save's hero
  matrix (rotation 25 deg about Y, translation -1744, 3714, -5248; the save has y 3712 after Kratos landed). Levels
  with one: RHOD10..55 except RHOD20, ISLE06..47 except ISLE13, BOG05..90 except BOG225, PEGA42..52; none in PAL*,
  SPIR*, ATLAS*, ZEUS10, PEGA10..40 (entered only through loaders from other levels).
- `port/cmp2/cardlevel.py <in> <out> <level> --start [--cams N]` writes a card copy with every save changed: the level
  name, the hero matrix from that level's `ESC_gostart` (read from the disc through `toc.py`), the checksum and the page
  ECC recomputed (`ecc.py`, checked against all 1137 written pages of rhodes.ps2; `mc.py` reads the card's file system,
  `toc.py` reads a disc file through GODOFWAR.TOC: the table words are 2048-byte sectors over PART1 + PART2). The
  saved camera (the Rhodes intro camera) can stay: the level's own cameras take over (`--cams 0` gives the same
  picture). Kratos keeps the Rhodes-start stats (health, magic, weapons), the entity states are Rhodes' (ignored).
- Cards (gitignored, port/pcsx2cmp/cards/): `st_<Level>.ps2`. Loading works the same in PCSX2 and the port (load flow
  of the Setup section); e.g. Isle10 = the Island of Creation courtyard, Rhod15 = the underwater swim tutorial.

## Later levels (gow2-cmp5, 2026-11-27): start positions of 8 levels
Cards `st_<Level>.ps2` (cardlevel.py --start), the load flow, Kratos idle at the level start. PCSX2: runs X1 / X2 /
`Y_<Level>` (HW renderer, frames g_0..5 2 s apart); port: runs `Z_<Level>` (runner `bin_af` = gow2-af 24ceed4, the PC code of
update_sh24, Switch default mesh mask), captures 62..76 s, best of 8 frames. Pairs `port/cmp5/pairs5.txt`, scores
`port/cmp5/scores5.md`, montages `port/cmp5/shots/` (rebuilt by `python -I port/pcsx2cmp/compare.py port/cmp5/pairs5.txt port/cmp5/shots`).
| level (area) | mad | PSNR | verdict |
|---|---|---|---|
| Isle10 (Island of Creation courtyard) | 3.2 | 33.9 | same (edges, Kratos idle phase) |
| Rhod15 (underwater swim tutorial) | 9.0 | 26.2 | same (bubbles, water distortion phase; tutorial text identical) |
| Rhod40 (Colossus interior, braziers / fire) | 4.9 | 29.3 | same (fire particles animate) |
| Rhod55 (climb with the soul hands) | 7.3 | 26.1 | same (hands animate; crops by eye match in shading) |
| Bog30 (temple corridor) | 3.3 | 32.8 | same |
| Bog250 (swamp, trees, sky) | 4.1 | 29.6 | same (cloud animation) |
| Pega50 (ice cave) | 6.2 | 29.8 | **difference** (light-shaft dust missing: GS mipmapping), see below |
| Isle45 (statue bridge) | 6.2 | 27.9 | same (clouds) |

### Pega50: the light-shaft dust was missing (GS mipmapping, gow2-cmp5)
- PCSX2 (HW and SW) draws grainy bright dust inside the light shafts of the ice cave (above / left of the big
  stalactite, `port/cmp5/p50d.png`: PCSX2 HW | SW | port exact path | port default); the port drew the shafts' area
  dark, on the exact path (`GOW_GPU_MESH=0`) too. Draw lists (PCSX2 GS dump `runs/D_Pega50/p50.gs`, `gsdump.py`,
  port `[gs-hw-dump]`, `seqcmp.py`) are the same; per-draw render targets (PCSX2 `gsreplay.py`, port RT dumps
  `runs/ZR_Pega50`) put the whole difference on one draw: the shafts (PATH3 from the EE, TEX0 0x3520 T4 128x128,
  CLUT 0x3b8a, ALPHA Cs * As + Cd, ATST GEQUAL 0x60 AFAIL RGB_ONLY, ZTST GEQUAL; vertices, Z and colours equal to
  PCSX2's) adds ~30 per pixel in PCSX2 and changes 0 pixels in the port. `GOW_GS_HW_TRACETBP=3520`: every texel the
  port reads is index 0 - and so is the PCSX2 VRAM at 0x3520 (the level uploads 8 KB of zeros there). The draw is
  **mipmapped**: TEX1 = 0xffffffa000000164 (MXL 1, MMAG linear, MMIN 5 = LINEAR_MIPMAP_LINEAR, LCM 0, L 0, K -6),
  MIPTBP1 TBP1 0x38a4 / TBW1 1 (a 64x64 T4 speckle texture). With the vertices' Q 0.0005..0.0013 the GS LOD
  log2(1 / Q) + K is 3.6..5.1, i.e. clamped to MXL: the GS samples level 1 only. The port's GS backend had no
  mipmapping at all (TEX1 only gave the filter), so it sampled the black level 0.
- Fix (ext gow2-cmp5, `GSHwBackend` `mipLevel()` called at the top of `draw()`): a draw with MXL > 0 and MMIN 2..5
  gets its LOD range from its vertices' Q (PCSX2's GSVertexTrace rule; LCM 1 / FST: K); a range inside one level
  (all >= MXL, or one nearest level for MMIN 2 / 4) is drawn from that level (TEX0 TBP / TBW / TW / TH of the level
  from MIPTBP1 / 2, CLAMP region bounds halved per level, MMIN's in-level filter); LOD <= 0 stays level 0. Not
  handled (stay on level 0, counted in `[gs-hw-mip]`): per-pixel level changes inside one draw (trilinear across a
  level boundary), MTBA = 1 (automatic level addresses). A mipmapped GPU mesh batch (the default path drew the shafts
  as one) is drawn as CPU vertices (`meshToCpu`) so its Q is known; a direct batch's Q is read from the mapped vertex
  buffer. `GOW_GS_HW_MIP=0` = old. No shader change (the deko3d table stays). Mipmapped draws are rare: 1 of 101 in
  the Pega50 frame (~1 a frame there), 0 in the Rhodes start and menu dumps (`port/cmp5/mipscan.py <dump.gs>`).
- Result (runner bin_c5 = ext gow2-cmp5 527fbea, default mesh mask): `[gs-hw-mip] tbp=3520 -> level 1 tbp=38a4 64x64
  (lod 3.60..5.13)` (PCSX2's trace of the same draw: 3.61..5.12; its replay samples `itex0` 0x3520 and `itex1` 0x38a4),
  every mipmapped draw from level 1; the dust area (x 256-352, y 32-128) mean RGB 42.0 / 46.4 / 55.8 vs PCSX2 SW 42.1 /
  47.2 / 57.4 (before: 31.2 / 35.9 / 44.0); `port/cmp5/p50fix.png` (PCSX2 | fixed exact path | old default).
- Still open in Pega50 (not a mipmap matter): the lower half (ice floor) ends ~4-10 darker than PCSX2 (rows 300-448
  mean 79 vs 86). The scene's render target matches PCSX2 up to the glow (both ~51 / 75 / 80 on those rows after the
  fog passes P#75 / 76); the difference appears in the glow chain P#84..98 (downsample of the frame into 0x1300 / 0xf00
  CT24 64..256 px ping-pong, composite P#98 1300 -> frame), i.e. the same glow as the title haze fix 1c89334, here
  giving less light than PCSX2. Next: RT dumps of fbp 152 / 120 per glow step (`GOW_GS_HW_RTDUMPFBP=152`) against the
  replay's `rt1` of P#84..98 (`runs/D_Pega50/rep`, `rep66`).
  **Found (gow2-fullcheck4, docs/fullcheck.md):** the glow downsample is Cs * FIX with FIX 254 (~2x); the port clamped
  the blend constant at 1. Fixed on ext gow2-full b699a26 (shader blend for FIX > 128): Pega50 mad 5.45 -> 2.75.

## Not compared (yet) and why
- Save menu: the prompt and the slot page are compared (gow2-cmp2: PCSX2 run V2 = load flow, PINE write 0x2D84C4 = 1
  in state 0xB, X; port run W2 = `GOW_DEBUG_SAVE=70`, X at 80 s; pairs 18-22 in pairs.txt, montages port/cmp2/shots/).
  The card dialogs after a slot choice (state 0x13 / 0x14, writing) were not.
- HUD alone: gameplay frames are timing-bound (wall-clock pad script vs posted keys), so the HUD was only checked by eye
  (health / magic bar, orb counter: same). The pause menu and its Options page are compared (table above; flow: Load,
  X, Start = Power Up, X = Athena's Blades page, Triangle twice back to gameplay, Select = pause, Down + X = Options;
  PCSX2 run P3 with GS dumps, port run `port/cmp/runs/c5`, montages `port/cmp/shots/c1/`). The "pause" / "save menu"
  shots of run P1 were not those screens (Start while the Power Up info box is open does not close it).
- Later levels: compared from their start positions (cards from cardlevel.py --start, results above); fights there were not reached.
- Frame-exact gameplay: timing differs (wall-clock pad script vs posted keys); menus and cutscene best-frame matches were
  used instead.
- Console: not used (another agent owns it).
