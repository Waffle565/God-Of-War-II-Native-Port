# GS (native renderer) for God of War II

GoW II uses GoW1's native GS renderer unchanged in design: `ext/PS2Recomp/ps2xRuntime/src/lib/gs/gpu/gs_hw_backend.cpp`
(render targets in GL textures, channel shuffles, shadow-volume counting, Z inversion; GoW1 repo
`docs/native-render-study.md`, `docs/status.md` "GS mask passes"). This file records what GoW II does differently.

## Gameplay frame (combat tutorial, fbp 8 = the 512x448 CT32 frame, Z at 0x78 = fbp 120)
1. fbp 232: copy of the previous frame (display), clear of fbp 8 and Z.
2. ~50-80 draws: the environment.
3. **Shadow pass** (as in GoW1, `docs/vu1-native-flags.md` there):
   - G := 127 over the whole frame (fullscreen sprite, fbmsk 0xFFFF00FF), Z inverted (CT24 `255 - Cd` at fbp 120);
   - the shadow volume batch (~5-7 k vertices, G += 1 / G += 255 mod 256, COLCLAMP 0, depth test GEQUAL);
   - per 64 px column, CT16 shuffles with fbmsk 0x3FFF (high byte of each halfword): FB -> the 64 px wide temp at
     fbp 344 (0x2B00), in place G <- A, temp -> FB (A): G gets its saved value back and A the count;
   - `Cd - 38 * As` gated by DATE (darken where the count was not zero), Z inverted back.
4. Characters, then `A <- Z[15:8]` (CT16 shuffle from the Z16 view of the Z buffer, tbp 0xF00), then the alpha-only passes (T8H of the frame through the CLUT at 0x2B00, fog / sky lerp by Ad),
   bloom chain (fbp 152 / 120 / 0, CT24), HUD.

## Shuffles on texel centres (the green layer, fixed 2026-11-08)
GoW II draws its shuffle sprites with texel-centre UVs (`u = x + 8.5`, `v = y + 0.5`) and a bottom edge at y = 895.4
(CT16 view of 448 rows), where GoW1 used whole numbers. `tryShuffle` only accepted whole coordinates (reject reason
9), so every shuffle of the shadow pass fell to the plain draw path: the in-place ones were skipped as a CT16 view of
a CT32 target and the copies to the temp were rasterised into a CT16 target at fbp 344, which the copies back could
not read (reason 8). G was never restored: the environment kept G = 127 (plus the darken), the flat green layer over
gameplay; characters and the HUD, drawn after the pass, were not tinted. Cutscenes without the shadow pass were clean.

Fix (`tryShuffle`): GS sprite coverage `ceil(x0) <= x < ceil(x1)`, each pixel samples texel `floor(u)` of its
interpolated u; the sprite is a shuffle when the texel offset is the same 8 px aligned value at the first and last
covered pixel of each axis and the slope is 1 (within 1 %). Whole-number sprites (GoW1) give the same result as
before.

## Z source of the A <- Z[15:8] shuffle (the flat polygon over the sky, fixed 2026-11-08)
The same texel-centre fix let the depth shuffle through, which then failed with reason 13 (unit outside the source):
every target drawn with ZBP 0x78 gets its own depth texture, and GoW II's bloom targets (fbp 152 / 120 / 0, 64-256 px)
are drawn with the frame's ZBP. `tryShuffle` took the last such target in the list, a small bloom target. It now
takes the one whose depth was written last (`lastDepthSeq`), the frame. With A <- Z missing, the light shafts and the
sky lerp (`(Cs - Cd) * Ad + Cd`) used a stale alpha: a large flat lighter polygon over the sky; now the shafts fade
with depth.

Result (combat tutorial, Skip Cutscenes pnach, native VU1, PC RelWithDebInfo): no rejected shuffles left in a dumped
gameplay frame; 45-48 fps (46-51 before, same scenes). Shots: `port/gs_fix/` (before_green, after_shuffle_fix,
after_zsrc_fix; not in git).

## The rest of the gameplay frame (dumped 2026-11-09, combat tutorial)
After the characters (batches #1-57 of a ~100-batch frame):
- **#58** T8H of the frame (tbp 0x100) through the CLUT at 0x2B00, alpha only (FBMSK 0xFFFFFF), 16 sprites of 32 px
  with texel-centre UVs: A := fog density of A (= Z[15:8] from the shuffle before it).
- **#59** fog: a triangle strip with ZTST GREATER (only where the scene is farther than the fog sheet), texture 0x38A0,
  `(Cs - Cd) * Ad + Cd`.
- #60-64 small glows; #65 / #66 A := 98 everywhere, then A := 254 where Z >= the sheet's depth (the bloom weight).
- **Bloom chain**, all CT24 with FBMSK 0xFF000000 and bilinear: #67 frame -> fbp 152 (256x256, `Cs * As`), #68 -> 120
  (128x128, in the Z buffer's memory: ZBP 0x78 = fbp 120), #69-77 ping-pong blur at 64x64 between 152 and 120 with
  u = x + 1 and u = x (each pass blends neighbours, the two directions cancel), #78 / #79 back up to 256, #80 / #81 two
  blur passes of 152 into itself, **#82** composite `Cs * 89 / 128 + Cd` over the frame, #83 / #84 frame -> 120 ->
  fbp 0 for the next frame.
- #85 on: HUD; #102 copy of the frame to fbp 232 (display); #103 clear.

## PCSX2's GoW II GS fixes, checked against this renderer (2026-11-09)
GameIndex SCUS-97481 (and the Colossus demo SCUS-97482): `halfPixelOffset: 5 # Fixes misaligned bloom`,
`alignSprite: 1 # Fixes water vertical lines`, `autoFlush: 1 # Fixes sun occlusion`, `nativeScaling: 1 # Fixes light
blooms` (plus `mvuFlag: 0`, a VU1 setting: vu1.md). halfPixelOffset, alignSprite and nativeScaling only matter when
upscaling: at `PS2X_GS_HW_SCALE=1` this renderer follows the GS and needs none of them. Ours runs at 2x by default.

| PCSX2 fix | What it is for | Here | State |
|---|---|---|---|
| halfPixelOffset 5 (align to native + texture offset) | upscaled reads of render targets land half a texel off | needed: the fog outlines and the bloom offset below | fixed |
| nativeScaling 1 (draw downscale passes at native resolution) | at 2x the bloom blur is half as wide | needed: the bloom chain now filters on GS texels | fixed |
| alignSprite 1 (extend sprites whose right edge is at x.5) | 1-host-pixel gaps between strip sprites at 2x | `GOW_GS_HW_SELFLOG` finds no sprite with a half-pixel right / bottom edge in the menus, the intro movie, the combat tutorial or the first fights; the water scenes are not reached yet | handled by `coverNative` (half-pixel sprite edges cover whole native pixels, below); diagnostic kept |
| autoFlush 1 (sprites only) | a sprite reads pixels an earlier sprite of the same draw wrote | the only such batches in the scenes reached are the two 152 self-blur passes (#80 / #81): each 32 px strip reads one column of its left neighbour through the bilinear tap (half weight, one column; no visible effect). The sun occlusion pass (PCSX2 issue 5427: the sun shows through walls as blocks) is in daytime scenes not reached yet | open (diagnostic in place) |

### Fog outlines: texel-centre point sampling at 2x (fixed)
The fog alpha (#58) is a point-sampled T8H read of the frame with u = x + 0.5. GS pixel x samples texel floor(u) = x;
at 2x, host pixel 2x + 1 interpolates u = x + 1.0 and took texel x + 1, and the reinterpreting fetch read the owner
pixel at its centre (always the odd host texel). The fog alpha came out one host row / column off the depth it was
made from, and the fog sheet (#59, Z-tested against the real depth) fogged the top / left host row of every silhouette
with the alpha of the object below it: **light blue outlines along all edges against the sea**. Now (`centreToHost`
in the sprite path of `submit`): for a point-sampled sprite axis with slope 1 whose coordinate at the first covered
GS sample is not whole and whose texture lives in a render target (`textureIsTarget`), u moves by
`-frac + 0.5 / scale`; each host pixel stays in texel floor(u) of its GS pixel and lands on host texel
`scale * floor(u) + k` of the target; the reinterpreting fetch reads that host texel inside the owner pixel
(`uHostSub`, `gRtSub`). Textures from memory and whole coordinates (GoW1's copies and shuffles) are left alone, so
GoW1's picture does not change.

### Bloom up-left of the lights and too narrow (fixed)
A render-target pixel x holds the GS sample at point x, which as a texel is centred at u = x + 0.5; at scale s that is
host texel s * x, centred at host coordinate s * x + 0.5, but the bilinear read used s * u: (s - 1) / (2 s) of a source
texel too far right / down on every pass (a quarter texel at 2x). With ~16 passes, most at 64 px, the glow sat
several PS2 pixels up-left of the lamps (A/B below), and every blur pass, which blends texels one GS texel apart on
the PS2, blended host texels half a GS texel apart (a narrower glow). Bilinear reads of CT24 render-target views now
filter on GS texels (`uRtNative`: four fetches of the texels' host-block means with the GS's weights): the GS's
result at native resolution, as PCSX2's nativeScaling draws such passes. The 2x frame is read only by the first
downsample (#67), and the composite adds the native-resolution bloom back with the GS's smooth filter.
`GOW_GS_HW_RTNATIVE`: unset = CT24 views only, 1 = every bilinear render-target read, 0 = off, 2 = on in even frames
only (A/B of consecutive frames of one run). The gate is the CT24 view because GoW II's whole chain samples CT24
targets and GoW1 is not known to read CT24 targets bilinearly (not tested on GoW1: no GoW1 runner is built now); mode 1
would also correct GoW1's filtered copies and should be checked there first.
Checked by eye on the lamps (`port/gs_fix2/bloom_before.png`: the glow blob up-left of the lamp;
`bloom_after.png`: centred on it) and against a `PS2X_GS_HW_SCALE=1` run (glow centred, as now at 2x). A numeric
A/B of consecutive frames (`GOW_GS_HW_RTNATIVE=2`) was inconclusive: frame and batch numbering of the RT dumps did
not line up two comparable composites.

### Upscaled sprites read the texel of their GS pixel (2026-11-09)
From ps2-web-recomp (snuri00, MIT) 98d3626 / 2ac268e, re-written for this renderer ([credits.md](credits.md)).
At 2x, host pixel k of a PS2 pixel interpolates the texture coordinate k / 2 of a pixel further on: a bilinear
texel-centre copy (u = x + 0.5) blends half of the next texel into every other host row and column, a point-sampled
one crosses into the next texel. The GS samples one point per pixel. Now:
- `uNativeTexel` (draw shader, = the scale, 0 off): every host pixel of a sprite axis that steps >= 1 texel per PS2
  pixel moves back to the GS sample point of its pixel (`uv -= k * dFdx/dFdy(uv)`, the derivative taken at the top
  of `main` before any discard). Set by `nativeTexelFor` for sprite batches with TME, integer scale > 1, a texture
  in GS memory (not a render target: those hold host detail, see centreToHost / uRtNative above), direct-colour or
  Z formats, or any format when point sampled.
- `coverNative` (sprite path of `submit`): a sprite edge at a half pixel moves to the covered pixels' bound
  (`ceil(x0) <= n < ceil(x1)`), the texture coordinates follow the slope. PCSX2's alignSprite case; none was found
  in the scenes reached so far (`GOW_GS_HW_SELFLOG`), so this is a no-op there.
- `GOW_GS_HW_NATIVETEXEL`: unset / 1 on, 0 off, 2 on even frames only.

Checked (PC RelWithDebInfo, combat tutorial with Skip Cutscenes, same pad script, `port/ntx_0` off vs `port/ntx_1`
on, not in git): shuffles (no green layer), the fog against the sea (no outlines) and the bloom look the same; the
HUD is unchanged. fps t 100-170 s: 46.9 mean off, 46.6 on (run-to-run spread ~5 fps). GoW1's measured effect (the
intro movie's darker last row): GoW1 docs/fmv.md.

### The lighter band across the sea (not a bug)
The far sea is one untextured triangle strip in a flat lavender (20, 19, 27), the first draw of the frame, ending at
the horizon where the sky textures start (y = 178). The lamps' light cones (#45-50, additive fans from the top of the
screen down to y ~265) brighten it to ~(42, 46, 62), and the bloom composite adds ~+20 to everything dark. The sea's
fog alpha is ~2 (almost no fog). So the band is the scene's own sea plane plus the light cones, not a rendering error;
what was wrong around it were the blue outlines (fog alpha) and the displaced glow, both fixed. The blocky outline of
the distant cliffs and city is already in the colour before any post pass (the backdrop's own geometry or texture),
*unverified* against PCSX2.

Shots (not in git): `port/gs_fix2/` (before / after crops and frames).

## Blue blocks over the sky on the Switch (fixed: integer division in reinterpretTexel, see below)
Console screenshots (port/switch/logs/console2 `s41.jpg`, `v01_game_ntx0.jpg`, not in git): in the combat tutorial a
large light-blue polygon covers part of the sky, cut into dark and light blocks of 4 x 8 PS2 pixels. What it is:
- The colour is the fog sheet's (#112 in a 1x PC dump of the frame: 34-vertex strip, col 76,102,255, ZTST GREATER,
  `(Cs - Cd) * Ad + Cd`, alpha masked). On the PC the sky gets Ad ~ 0 there and shows no fog; the light blocks are
  pixels with a high Ad.
- Ad comes from #111 (T8H of the frame through the CLUT at 0x2B00) of A = Z[15:8], written by the CT16 shuffle from the
  Z16 view of the Z buffer just before it (`tryShuffle` with a Z source).
- 4 x 8 frame pixels is one 8 x 8 CT16 unit of a shuffle (half a CT32 block): the A <- Z shuffle (or something feeding
  it) is wrong per unit on the console, right on the PC.

Ruled out on the PC with the Switch's settings (PC RelWithDebInfo, combat tutorial, Skip Cutscenes; port/sky_*, not in
git), all with a clean sky: `PS2X_GS_HW_SCALE=1` (the Switch renders at 1x), + `PS2X_GS_WORKER=1
GOW_GS_FINISH_ASINCRONO=1` (the Switch's GS worker / stage pipeline), + `GOW_VU1_HLE=1` (the Switch's plain-float VU1
kernels; the `scat*` kernels do run in GoW II gameplay). On the console run 4 / 5 ruled out ntx's sampling and the
native VU1 families.

The PC GS fixes on deko3d: the texel-centre shuffles and the Z source by last depth write are CPU-side decisions in
`gs_hw_backend.cpp`, which is identical on both branches (only the generated deko3d table differs); the RT copies on
texel centres (`centreToHost`), the bloom on GS texels (`uRtNative`) and ntx's `uNativeTexel` only act at a scale
above 1, so they are off on the Switch's 1x; their uniforms are in the deko3d table (regenerated in bfd503c). So the
difference is in the deko3d path itself. The one GL-undefined thing in that pass: the shuffle samples the depth image
that is still attached as the destination framebuffer's depth (a feedback loop: the PC driver tolerates it; on the
Tegra a bound depth target may still sit in the tiled renderer's caches; *unverified*). Candidate fix (ext `gow2` 4cd3890, `gow2-switch` 9d69d94):
`flushShuffle` detaches the depth from the destination for a Z-source pass and attaches it again after it.
`GOW_GS_HW_ZSHUF_DETACH=0` turns it off. PC: picture unchanged at 1x and 2x (port/skyd_s1, skyd_s2), fps unchanged.
Not verified on the console yet: if the blocks stay, a frame dump of the frame alpha around the
A <- Z shuffle on the console against the PC (`GOW_GS_HW_RTDUMPAT`, below) is the next step.

Console result (update 5, agent gow2-console3, logs port/switch/logs/console3, not in git): the blocks are unchanged
with the detach (default) and with `GOW_GS_HW_ZSHUF_DETACH=0`, so the depth feedback loop is not the cause. Draw dump
of the combat tutorial on the console (`GOW_GS_HW_DUMPAT`): the frame (fbp 8, 512x448) has ~40 scene batches, then
`T8H tbp=0x100 (the frame itself) cbp=0x2B00 fbmsk=0xFFFFFF` (sprites, 96 verts: A <- CLUT[frame alpha]) and the fog
sheet (34-vertex strip, col 76,102,255, alpha 0x54 = `(Cs - Cd) * Ad + Cd`, fbmsk 0xFF000000); the A <- Z shuffle is
not in the dump (tryShuffle takes it before the dump code), it runs from `flushShuffle` when the T8H batch arrives.
Frame dump (`GOW_GS_HW_RTDUMPFBP=8 GOW_GS_HW_RTDUMPRANGE=25-40`, rtdump3/): after every batch up to the one before
the T8H pass the frame alpha is uniform 0x80 (255 in the dump) in the sky; after shuffle + T8H it is 35-42 there,
constant 42 in some 4 x 8 px units and 35-39 with smooth vertical gradients inside others (example rows 40-55,
columns 200-231). On the PC the same region gets Ad ~ 0. So the wrong values come from the shuffle (Z[15:8] into A)
or the T8H read of the frame alpha through the CLUT, per 4 x 8 unit; each unit is one 8 x 8 CT16 shuffle quad.
Next: the same dump on the PC (1x, same view) for the two batches, and a dump between the shuffle and the T8H draw
(e.g. an RT dump at the end of `flushShuffle`) to tell which of the two passes is wrong on deko3d; the quads' flat
`aOff` (deko3d's provoking vertex) and the ZF32 texelFetch of the depth image are the deko3d-specific inputs of the
shuffle.

### Console dumps between the two passes (agent gow2-sky, 2026-11-09)
`GOW_GS_HW_ZSHUF_DUMP=1` with an RT dump window (`GOW_GS_HW_RTDUMPAT`, `RTDUMPFBP=8`) writes the frame alpha right after
the Z-source shuffle as `gs_hw_rt8_p<n>_b<batch>z_a.pgm` (same frame as the batch dumps; the T8H pass is batch + 1).
Logs and dumps: port/switch/logs/sky1, sky4 (not in git).
- **The shuffle is right on the console**: A = Z[15:8] is smooth in the sky (e.g. 206-224 over rows 40-48).
- **The T8H pass is wrong per 4 x 8 px unit**: on the PC its output is an exact function of the index
  (`out = 42 * (256 - A) / 256`, the fog CLUT times the vertex alpha 42, 0 pixels off); on the console only ~27 % of
  the pixels follow it, the rest come in 4 x 8 cells (aligned to the frame, 84 % pure) of 42 / 19 / 35 / 4 that match
  no shifted read of the index (checked +-4..32 px). 4 x 8 px is a fragment warp on Maxwell.
- Ruled out on the console: the shared reinterpret palette changed under the draw (a write-after-read barrier for
  uploads, `GOW_DK_UPLOADWAR`, never fired: `war=0`), Zcull (`GOW_DK_ZCULLINV=1/2`), a full barrier with every cache
  invalidated for the texture barrier (`GOW_DK_TEXBARRIER=1`), the uber shader instead of the variants
  (`GOW_GS_HW_UBER=1`), the native / HLE VU1 (`GOW_VU1_NATIVE=0 GOW_VU1_HLE=0`), stale caches (the dump's readback
  syncs the GPU before the T8H draw).
- **`texture()` -> `texelFetch` in `reinterpretTexel`** (same texel on the PC) changed the console picture but made it
  worse: more warps at 42 (= CLUT[0], i.e. a read of A = 0), fewer at the right 5-8; reverted (ext `gow2` 4619fc2,
  `gow2-switch` ab35b74). A texelFetch outside the image returns 0, so the failing warps most likely compute a wrong
  owner pixel (px, py) in `reinterpretTexel`: next suspects are its integer `/ B`, `% B` (B = 16 / 32: use shifts),
  `/ fbw`, `% fbw` and the `tab()` fetches (R16UI `uTables`). Test by writing px / py into the colour of a diagnostic
  draw, or by computing the T8H mapping on the CPU for the frame (T8H of a CT32 target is the identity). Dump again
  with the RT window on the T8H batch (`RTDUMPRANGE` must include it; do not set `GOW_GS_HW_DUMPAT`, it moves the
  frame counters).
- **The polygon itself is a second difference**: on the PC the same fog-sheet area has A = 0xFF after the shuffle
  (Ad 0, invisible fog: the black trapezoid in a PC T8H dump), on the console a smooth Z[15:8] of ~0xD0-0xE0 (Ad 5-8;
  42 where the warps fail). So the sky's depth under the fog sheet differs (views were not the same; to confirm, dump
  the same view on both). Correct Ad alone will not clear the sky.

### Fix: no integer division in reinterpretTexel (agent gow2-console4, 2026-11-09): blocks gone on the console
`reinterpretTexel` (the shared reinterpreting fetch of the draw and CLUT shaders) split the RT bit position with
`bitpos / B` and `bitpos % B` (B = bits per RT pixel from `uRtFmt.w`) and the RT page with `rpage / fbw`, `rpage % fbw`,
all integer divisions by uniforms. Maxwell has no integer divider (the compiler emits a float-reciprocal sequence),
and on the console the result was wrong for whole 4 x 8 warps. Now (ext `gow2-switch` 3f25bc1): B is always
`1 << unpackedShift`, so the CPU passes log2(B) in `uRtFmt2.w` (both setters: draw and CLUT) and the shader uses
`>>` / `& (B - 1)`; `fbw` uses `& (fbw - 1)` / `>> findLSB(fbw)` when it is a power of two (512-px frames: fbw 8) and
one division plus a multiply-subtract otherwise. deko3d table regenerated. Console (update sky5): the combat-tutorial
sky is clean in the views that showed the blocks. Not separated: whether the B or the fbw division was the faulty one
(both changed in one build). The PC GL path runs the same GLSL (the result is identical by construction).
The "second difference" above (sky depth 0xD0-0xE0 in the fog-sheet polygon) did not show as fog in these views.

## Native texture store: upload records, no GS memory image (agent gow2-gstex, 2026-11-12)
Until now the renderer kept a 4 MiB swizzled copy of GS memory (allocated by `PS2Memory`, every upload written into it
with the swizzle tables, textures and CLUTs decoded back out of it on the CPU), because the game uploads data in one
format and reads it in another. Measured with `GOW_GS_TEXSRC=1` (title, intro movie, combat tutorial + fight, save
menu): PSMT8 textures from CT32 uploads (~190 decodes per 2 min of gameplay), PSMT4 from CT32 and from PSMT4 uploads of
another layout, PSMT4 / CT32 in their own format; no texture from a local copy, no CLUT from a render target. The
image is gone (ext `gow2-gstex`, `gs_texture_store.*`):
- **Upload records**: each host->local transfer (and local->local copy) is one record: the bytes as the game sent
  them (transfer order, row-major in the TRXREG rectangle, packed at the PSM's width), plus BITBLTBUF / TRXPOS. A
  record is listed in every 256-byte GS block its rectangle touches (one block per cell of its format: 8x8 px for
  32 bit, 16x8 for 16 bit, 16x16 for PSMT8, 32x16 for PSMT4), newest last. When an upload finishes, the blocks it
  covers completely (every bit: not CT24 / PSMT8H / PSMT4HL / HH) drop their older records; blocks with more than four
  records drop the ones newer records fully overwrote. A record lives while a block lists it. The pixels of an
  unfinished transfer count as they arrive. In gameplay: ~370 records, 3.3 MB, at most 2-3 records per block.
  Allocation (gow2-nat28): a freed record keeps its pixel buffer (up to 16 MB over all free records) and a new record
  takes the free one whose buffer fits best; completeRecord / pruneBlock use member scratch lists. The uploads repeat
  every frame in the same sizes, so the store no longer mallocs / frees per upload (newlib's malloc has one lock,
  shared with the EE thread). Checked with tools/gs/storecheck.sh (records against the memory image).
- **Reads translated at use time**, one block cell at a time:
  - a block whose newest record was uploaded in the PSM being read and holds the texels asked for is copied from the
    record: the layout inside a block depends on the PSM only, so texel (i, j) of the cell is the record's pixel
    (i, j) of its cell, whatever the two bases and widths (textures in their own format, the movie's picture strips,
    CLUT entries). The record's cell for a block comes from the inverse address math of the block's first pixel;
  - a block nothing was uploaded to reads as zeros (textures declared larger than their picture);
  - anything else (the cross-format reads) is translated: the read format's address math gives each texel's block and
    bit position, and the block is resolved by painting its records in order with the upload format's inverse address
    math (GS pixel index -> page, page entry -> (x, y) through the inverted page table). At start-up the store checks
    that each format's page table is a permutation and linear in the block base. A record the inverse does not
    cover (rect wider than its buffer, a buffer narrower than a page spanning several page rows, a format whose
    table fails the check) is painted pixel by pixel forward instead (none in the scenes checked). Resolved blocks sit
    in a 512-entry direct-mapped cache that every upload drops.
  CLUT loads read the CSM1 square (16x16 / 8x2) as a small texture; `DecodeTextureRgba`, `ReadVram` and
  `SnapshotVram` (debug, backend hand-off) read pixel by pixel the same way.
- **Revalidation fingerprints** (a decoded texture is kept when its memory was uploaded again with the same bytes, the
  `sw-dips` block hashes): a block's fingerprint is made from its records in order, each as the hash of the whole
  record (computed once per record, over its packed bytes) and the cell's place in it. A change anywhere in the record
  also changes the fingerprint (a decode more), a change in the block always does; position independent like the old
  byte hash, so the parking cache still finds a texture uploaded elsewhere.
- `PS2Memory` no longer allocates GS memory (`getGSVRAM()` is null); `GS::init` / `GSHwBackend::Initialize` get no
  buffer. A local->local copy reads its whole source before writing; the GS copies pixel by pixel in TRXPOS.DIR
  order, which differs only for overlapping copies (none made by the game; `[gs-store]` logs one if it happens).
- **Oracle**: `GOW_GS_MEMIMAGE=1` = the former image instead of the records (same readers as before),
  `GOW_GS_MEMIMAGE=2` = both, every resolved block, cell copy and pixel read compared against the image
  (`[gs-store-check]` lines, the count in `[gs-store]`). `GOW_GS_STORE_STATS=1`: `[gs-store]` every 5 s (records and
  their KB, how many are painted pixel by pixel, the longest block list, texture cells copied / translated / empty,
  blocks resolved). `tools/gs/storecheck.sh <ext worktree>` (WSL g++): random uploads in all 13 PSMs (random bases,
  widths, rects, chunking, unfinished transfers), non-overlapping local copies and reads in every PSM, all in mode 2,
  plus a check that a block's fingerprint changes whenever its bytes change.
- **Render targets**: textures read from render targets were already GPU-only (the reinterpreting fetch). The CLUT
  pass that reads a CLUT out of a render target still returns its 1 KB to the CPU (`clutFromTarget`), but no CLUT came
  from a render target in any scene checked (`clut-from-rt` 0), as in GoW1: a safety path, left as it is.

Checked (PC RelWithDebInfo; `tools/gs/gstex_runs.sh` runs the same pad scripts: A title + New Game + intro movie, B
combat tutorial + fight, S debug save menu; shots and logs in port/gstex/, not in git):
- Oracle (`GOW_GS_MEMIMAGE=2`, all three scenes, after every change): **0 differences** (~36 M resolved blocks
  compared per round of A + B + S). storecheck: 13 seeds x 1000-2000 operations, 0 differences.
- Screenshots against the old build (`tools/gs/shotdiff.py`): title, movie and save-menu frames are **pixel-identical**
  to a second run of the old build (the old build against itself differs in the same frames by the same amounts:
  the title's animated background and the moment captured); gameplay frames differ between any two runs (timing of
  the wall-clock pad script), new vs old as much as old vs old; by eye the sky, HUD, button prompts, fog and bloom
  look the same (port/gstex/cmp_*.jpg).
- GS thread CPU, PC combat tutorial (`GOW_PERF_DIAG=1`, `[gs-hw-cpu]` per 5 s): tex_ms 90 with the image, 112 now
  (the first version, per-cell fingerprints over unpacked pixels, was 308); clut_ms 53 -> 57. PC fps t >= 50 s: old
  49.8 / 44.8 (two runs), new 45.9: inside the run-to-run spread.
- Console (handheld, max clocks): see [switch.md](switch.md) "Native texture store".

## Mipmapping (gow2-cmp5)
`GSHwBackend::draw` picks one mip level per draw from TEX1 / MIPTBP1-2 and the draw's vertex Q (`mipLevel()`, `[gs-hw-mip]` counters, `GOW_GS_HW_MIP=0` = level 0 only); per-pixel level changes and MTBA = 1 are not handled. Details and the case that needed it: [pcsx2-compare.md](pcsx2-compare.md) "Pega50".

## Native shuffle chains (gow2-shuf, `GOW_GS_SHUFNAT`, off: no gain)
The page path draws every channel-shuffle pass as GoW II sends it: one quad list per (source halfword, destination
halfword) of the CT16 view. Ext branch gow2-shuf (1b28e63, not merged, in no package) adds a native form behind
`GOW_GS_SHUFNAT=1`:
- **Chain**: the shuffle passes queued between two operations that are not shuffles. A TEXFLUSH, a CLUT load from memory
  that no target holds and a sprite the renderer skips anyway (a CT16 view of a CT32 target) close the pass but not the
  chain.
- **Composition** (CPU, `composeShuffleChain`, cached by a hash of the chain): per destination target and 8x8 owner
  block, every channel becomes one byte of a pre-chain target (colour channel or Z-word byte, owner offset, composed
  TEXA bit-7 map) or "kept". Blocks with the same sources are merged into rectangles. Outputs are ordered so a target is
  written after every output that reads it. AEM on, self-overlapping reads, cycles and moved targets fall back to the
  page path.
- **Native pass** (`kShufNatFs`, deko3d family `shufnat`): one draw per region, all channels of a fragment at once, the
  same arithmetic as `kShuffleFs`.

**Result: no saving in GoW II.** Every chain's passes write disjoint target / channel / pixel sets, so the composition
draws exactly the page path's fragments (PC fight census: 18 distinct chains, 100 % composed, 1.15 M owner-pixel
fragments and the same draw count per frame on both paths). The fight frame has three kinds:
- A <- Z[15:8], full frame (fog alpha);
- A <- G in place, full frame;
- the shadow pass's 8 columns of 64 px, each G -> temp.A (fbp 344), A -> G in place, then temp.A -> A.

The shadow columns are the only multi-pass effect. A real draw sits between their steps (a blended sprite writing G
that needs the moved alpha), so they cannot become one pass.

Tools:
- `GOW_GS_SHUFNAT=2` is check mode: page path and native from the same snapshot, every written target compared byte
  for byte (`check chains / bad`, `[gs-shufnat-chk] BAD` with the pre-chain pixel and source byte);
- `GOW_GS_SHUFNAT_TEE=1`, with `GOW_GPU_MESH_TEE`, keeps the tee's second renderer on the page path;
- `GOW_GS_SHUFNAT_LOG=<n>` logs the first n distinct chains and the primitive that ended a chain;
- every 10 s, `[gs-shufnat]` gives coverage, fragments, fallbacks and what ended the chains, and `[gs-shufnat-sig]` the
  largest chains.

The mode-1 tee showed 0 of 121 shots differing, but that route reached only one chain shape. The fight BAD lines were a
harness bug (incomplete snapshot textures), fixed in 1b28e63, and no fight check has been run since. Scripts:
`port/shuf/`. Inventory state: [native-inventory.md](native-inventory.md) #6.

## Diagnostics
- `GOW_GS_HW_DUMPAT=<s> GOW_GS_HW_DUMPALL=1 GOW_GS_HW_DUMPMAX=20000`: every draw of three frames (`[gs-hw-dump]`),
  rejected shuffles / skipped draws as `[gs-hw-skip] ... why=<n>` (tryShuffle's reject reason).
- `GOW_GS_HW_RTDUMPAT=<s> GOW_GS_HW_RTDUMPFBP=8 GOW_GS_HW_RTDUMPRANGE=1-400`: the frame target after each batch
  (`gs_hw_rt8_p<present>_b<batch>.ppm` + alpha `.pgm` in the cwd; rows top-down, 1024x1024 at scale 2 with the
  picture in the top 1024x896; the header `P6 w h 255 ` is on one line: read them with PIL, not tools/ppm2png.py).
- `GOW_GS_HW_ZSHUF_DUMP=1` (with the RT dump window): the frame alpha after each Z-source shuffle
  (`..._b<batch>z_a.pgm`) and `[gs-hw-selfread]` lines (which source each textured draw into the dumped target reads).
- deko3d diagnostics (gs_dk.cpp): `GOW_DK_ZCULLINV=1/2` (Zcull invalidation on depth changes / every draw),
  `GOW_DK_TEXBARRIER=1` (full barrier for texture barriers), `GOW_DK_UPLOADWAR=0` (no wait before a copy into an image
  still sampled; `war=` in `[gs-dk-binds]` counts the waits).
- `GOW_GS_HW_SELFLOG=<n>`: the first n sprite batches that read texels an earlier sprite of the same batch wrote
  (`[gs-hw-self]`, PCSX2's autoFlush case) and the first n sprites with a right / bottom edge at a half pixel
  (`[gs-hw-halfedge]`, PCSX2's alignSprite case).
- `GOW_GS_HW_RTNATIVE=2`: bloom filtering on GS texels in even frames only; two consecutive dumped frames are an A/B
  of the same scene.
- `GOW_GS_MEMIMAGE=1` / `=2` (the former 4 MiB GS memory image as the texture store / both, compared) and
  `GOW_GS_STORE_STATS=1`: see "Native texture store" above.
- Test runs from a private cwd keep the `gow_pad_test_*.ppm` captures apart from other agents' runs.
