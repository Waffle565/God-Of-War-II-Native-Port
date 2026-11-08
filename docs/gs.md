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
after_zsrc_fix; not in git). *Unverified*: a horizontal lighter band across the sea below the horizon (probably the
sea haze; needs a PCSX2 reference).

## Diagnostics
- `GOW_GS_HW_DUMPAT=<s> GOW_GS_HW_DUMPALL=1 GOW_GS_HW_DUMPMAX=20000`: every draw of three frames (`[gs-hw-dump]`),
  rejected shuffles / skipped draws as `[gs-hw-skip] ... why=<n>` (tryShuffle's reject reason).
- `GOW_GS_HW_RTDUMPAT=<s> GOW_GS_HW_RTDUMPFBP=8 GOW_GS_HW_RTDUMPRANGE=1-400`: the frame target after each batch
  (`gs_hw_rt8_p<present>_b<batch>.ppm` + alpha `.pgm` in the cwd; rows bottom-up, 1024x1024 at scale 2).
- Test runs from a private cwd keep the `gow_pad_test_*.ppm` captures apart from other agents' runs.
