# Atmosphere content override and the L key (proposal, NOT applied)

## Why this exists
Both ports run as an **exefs override**: `sdmc:/atmosphere/contents/<program id>/exefs/main` (+ `main.npdm`) replaces the
installed title's own code at launch. Atmosphere's default rule (no `atmosphere/config/override_config.ini` on our SD,
checked read-only 2026-12-27) is `override_key=!L`: **if L is held while the title starts, the override is skipped and the
installed title's own, old exefs runs.**

That happened on 2026-12-27: the PC blue-screened while a test script held L through the bot (sys-botbase virtual pad,
`port/bench1/bench_stay.sh`), L stayed held, and the next launch ran the old base build (79 deko3d shaders, no power
meter, old save code, rendering corruption). A user holding L (block) while picking the game would get the same.
Fixes already in place (no SD change): every launch path releases every bot button first (`tools/switch_bot.py release`,
called by `sw_ready` in the GoW 1 repo's `tools/switch_lib.sh`), and every run whose log shows the wrong build is marked
invalid (`port/hw/build_check.sh`). The file below would remove the cause; it needs the user's decision.

## Proposed files (one per title, not the global file)
Atmosphere reads a per-program override config from `atmosphere/contents/<program id>/config.ini`, so only our two titles
change; homebrew / album behaviour and every other title keep the defaults.

`sdmc:/atmosphere/contents/0100D0D0600C0000/config.ini` (GoW II) and `sdmc:/atmosphere/contents/0100D0D0600A0000/config.ini`
(GoW 1), same text:

```ini
[override_config]
override_key=!SR
cheat_enable_key=!SR
```

- **Effect**: the override is skipped only while **SR** is held at launch. SR is the Joy-Con side-rail button: not
  reachable with the Joy-Cons attached to the console (the fair / handheld setup) and never pressed by our bot scripts, so
  in practice the ports always start. Holding L no longer matters. `cheat_enable_key` is set to the same key only to keep
  the default's pairing (cheats are off by default on this SD: `dmnt_cheats_enabled_by_default = 0`).
- **Escape hatch kept**: to start the original title code on purpose, detach a Joy-Con and hold SR while starting the game.
- **Rollback**: delete the two `config.ini` files (nothing else changes); Atmosphere falls back to `!L` at the next launch,
  no reboot needed.
- **Verified 2026-12-28 (read-only) against this SD's Atmosphere**: `sdmc:/atmosphere/package3` header (FSS0 meta at 0x34 /
  0x38) = target HOS 20.5.0, **Atmosphere 1.9.5**. Atmosphere 1.9.5 source
  `libraries/libstratosphere/source/cfg/cfg_override.board.nintendo_nx.inc`: per-program file
  `"/atmosphere/contents/%016" PRIx64 "/config.ini"`, section `override_config`, keys `override_key` / `cheat_enable_key`
  (also `override_language` / `override_region`); a value's leading `!` = override by default (skipped while the combo is
  held); button names matched case-insensitively from `A B X Y LS RS L R ZL ZR PLUS MINUS DLEFT DUP DRIGHT DDOWN SL SR`;
  `SR` = `HidNpadButton_AnySR` (either Joy-Con's SR); an unknown name gives combo 0 without an error. The per-program file
  starts from the global defaults (`g_default_override_key` = L, override by default, i.e. `!L`; same for the cheat key)
  and replaces only the keys it sets. Both program folders exist on the SD (`0100D0D0600C0000`, `0100D0D0600A0000`), with
  `exefs` only, no `config.ini`; no `atmosphere/config/override_config.ini` (only `system_settings.ini`). **The proposed text
  above is correct for this version, unchanged.** Still to do after writing (with the user's go): one launch while the bot
  holds L must still show the current build (log: 19x deko3d shaders), then release.
- Alternative (global, broader): `atmosphere/config/override_config.ini` with `[default_config]` `override_key=!SR` —
  changes it for every title; not proposed.
