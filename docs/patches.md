# PCSX2 patches (pnach) in the native port

`GOW_PNACH=<file.pnach>` with optional `GOW_PNACH_SECTIONS="Skip Cutscenes,Widescreen 16:9"` loads a PCSX2 patch file
(`port/overrides/gow2_overrides.cpp`, `loadPnach` / `applyPnach`, called from the vid VSync wait hook 0x186D38). The
rules follow PCSX2 and ps2-web-recomp ([credits.md](credits.md)):
- lines before the first `[section]` always apply; a section applies only when named in `GOW_PNACH_SECTIONS`;
- `patch=<place>,EE,<addr>,<type>,<value>`: types byte / short / word / double and extended 0xxxxxxx / 1xxxxxxx /
  2xxxxxxx (8/16/32-bit writes); place 0 is written once (first game frame), place 1 every game frame;
- IOP patches and other code types are skipped with a `[gow2-pnach]` line;
- **patches inside `.text` (0x100000-0x2D7724) are refused**: the game code is recompiled ahead of time, so writing the
  instruction into RAM changes nothing. Such patches belong in `port/recomp.toml` (`patches.instructions`) followed by a
  recompile of `port/output`.

The USA file is `SCUS-97481_2F123FD8.pnach` in PCSX2's `resources/patches.zip` (GoW1 repo copy:
`God Of War/ref/pcsx2/resources/patches.zip`). Its sections and how they map here:

| Section | Lines | Status here |
|---|---|---|
| Skip Cutscenes | `202D8194 = 01` (byte, every frame) | data patch, verified: with X pressed every 10 s the intro movie and in-engine scenes are skipped and the combat tutorial starts at ~60 s instead of ~240 s (port/web1 vs port/web0) |
| Widescreen 16:9 | flag byte 0x2D86D8 = 1, aspect floats 16/9 at 0x32F300 / 0x32F338 / 0x363810 | data, applied when the section is selected (not tested) |
|  | `00234A48 = 46000406` (Hor+ zoom, a `mov.s`) | code: refused, needs recomp.toml; also the presenter must output 16:9 |
| High-Res Mode | NOPs at 0x25A258..0x25A278 (place 0) | code: refused, needs recomp.toml |

Example (test run): `tools/pad_run.sh 420 name GOW_PNACH="C:\\...\\SCUS-97481_2F123FD8.pnach" "GOW_PNACH_SECTIONS=Skip Cutscenes"`.
