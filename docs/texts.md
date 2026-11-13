# Texts, languages and controls on the Switch

What the player reads on the Switch: which languages exist, how the language follows the console, the button
prompts, and the save / controller messages reworded for a console without memory cards. Button icons themselves
(the sprite letters) are in [switch.md](switch.md) "Button icons"; the save store in [saves.md](saves.md).

## Languages: English (USA disc) + French, German, Italian, Spanish, Russian (European disc)
- The game is always the USA executable on the USA disc (SCUS-97481). The European disc (SCES-54206, En Fr De Es It
  Ru, [disc.md](disc.md), extracted to `disc_eu/`) only supplies the other languages' texts and the Russian font.
- The USA executable builds its file names from a language letter (`R_PermX`, `R_ShellX`, `goHUDX`, `FLP_%s`), always
  `A`. The European build split R_PERMA into R_PERME (language-free) + R_PLOC<L> (message table, HUD, font) and has
  R_SHELL<L>, L = U F G I S R. It is a later build (other texture names, other FLP element counts), so its WADs are not
  loaded as they are. Instead `tools/texts/gow2_langs.py` makes, per language, a USA R_PERMA with
  - **the European message table** (MSGS_TXT of R_PLOC<L>): the USA message list (ids, order, T / H suffixes) with the
    European lines of each id. Differences: the European tables lack the USA-only 36-45 (an English web promotion,
    kept English) and add 4034 (unused, dropped); 121 / 518 have no T suffix there (the USA key is kept); a few
    free-text messages have other line counts (harmless: the indexed lists 4000, 4016, 4166 match). `MSGS_TXT` grows
    (up to 60 KB for Russian) and MSGS_COUNT / MSGS_LINES are set from the table.
  - fixed characters: the European tables write ™ as U+0099, which the USA font lacks (it has ® at U+00AE: used
    instead); Spanish opening question marks are U+FFFD in the European table (a broken conversion, `¿` put back);
    Spanish 911 has an en dash (no glyph: `-`).
  - **the Switch wording in every language** (the same messages as English, below): save data instead of memory card /
    slot, no format, connect a controller, + / - Buttons for START / SELECT, no "analog". Terms: FR "données de
    sauvegarde", "bouton + / -", "stick droit"; DE "Speicherdaten", "Plus-Knopf / Minus-Knopf", "rechter Stick";
    IT "dati di salvataggio", "pulsante + / -", "levetta destra"; ES "datos de guardado", "botón + / -", "joystick
    derecho"; RU "данные сохранения", "кнопка + / -" (the Russian table already says "правый джойстик"). The game
    name is written as the European tables do ("God of War II"). `check` lists PS2 words left (0 in all five).
  - **Russian font** (`ru_font()`): the USA font (FLP_HUDA / FLP_ShellA, one font each: 132 glyphs, a 256-entry byte
    map of Latin-1, flags 5) has no Cyrillic. The European Russian font (FLP_HUDR / FLP_ShellR) has 127 glyphs and a
    code-point list (flags 4): Russian text writes а в е м н о р с т х (and capitals) as Latin letters and the font
    draws b h m t as в н м т (`ru()` writes new Russian text that way). Transplanted into the USA WADs: the font record
    (chars, flags, glyph mesh refs, advances, code points), the glyph meshes (MDL_HUDA_0 parts 5-136 / MDL_ShellA_0
    parts 3-134, Russian glyphs in the first 127 slots, part number + 1 at part +8), the font atlas (GFX / PAL
    _GodOfWarRussian into _GodOfWarEurope, same sizes) and the FLP's static labels re-pointed to the Russian glyph
    numbers (lower-case Latin as capitals: "TOTAL PLAYTIME").
  - fonts of the other four: the USA font has every character their tables use (checked by `check`).
  - not used: HUD textures (identical in all European languages: no text in them), R_LANGSELECT (the boot language
    menu of the European disc), the dubbed voices (`<name>.VA1`-`.VA5` next to each `.VAG`) and European movies: the
    voices stay the USA disc's English ones.
- `tools/pad_icons/make_overlay.py disc <out> --eu disc_eu` writes English as before (byte-identical) plus, per
  language l: `R_PERMA_<l>_nx.WAD`, `GODOFWAR_<l>_nx.toc`, `<l>_<l>_nx.layout`; Russian also `R_SHELLA_ru_nx.WAD`
  (its font), the others share English's `R_SHELLA_nx.WAD`. All go to `sdmc:/switch/gow2/lang/`.
- **How the language follows the console** (runtime `ps2_switch_runtime.cpp` `systemLanguageCode()` /
  `pickLanguage()`, from GoW1): the console language picks `lang/<text>_<voice>_nx.layout` with voice = text, so
  Italian -> `it_it_nx`, French (also Canadian French) -> `fr_fr_nx`, German -> `de_de_nx`, Spanish (also Latin
  American) -> `es_es_nx`, everything else -> `en_en_nx`. Russian -> `ru_ru_nx` needs the runtime line
  `case SetLanguage_RU` (branch gow2-lang2 1fdfbdb on ca6ea3c, not built yet); builds without it show Russian
  consoles English. `GOW_TEXT=<l>` in env.txt forces a language (test runs). Log line: `language: system it, text
  it, voice it -> sdmc:/switch/gow2/lang/it_it_nx.layout`.

## Where the text lives
Every sentence on screen (menus, options, save / load / controller messages, hints, tutorials, move list, legends) is
in **one UTF-8 table, the `MSGS_TXT` record of R_PERMA.WAD** (50 569 bytes): `*<id>[T|H]` starts a message, its lines
follow, a NUL ends it; tag-0 records `MSGS_COUNT` = 807 messages and `MSGS_LINES` = 2034 lines. FLP_ShellA /
FLP_HUDA only place it (dynamic labels); their own static labels are "/10", "Total PlayTime", "3" and "R". `[XButton]`
style tags draw sprites (patched to Switch letters, switch.md); `[LB]` is a blank line; `[PS2_MemoryCard_CardSlot]`
etc. are filled in by the game. Scans (2026-11-13): no other of the 293 WADs and no ELF string has player-visible PS2
wording; R_SHELLA's "MemoryCard..." strings are Flash script names.

Rules learnt from the PC runs:
- Some messages are line lists the game indexes: 4000 (legends), 4016, 4166, the move list. **Each message keeps
  its line count**, so `MSGS_COUNT` / `MSGS_LINES` stay valid.
- The Load and Save screen header is line 1 of 4502 (Load) or 4503 (Save) **plus line 2 of 4503** (both USA line 2s
  were "Memory Card Slot N."): line 2 of both is now a blank `" "` (the USA table has no empty line, so none is used).
- The record keeps its size: the new table is 49 420 bytes, the rest is NUL padding. Nothing else in the WAD moves.

## Tools
- `tools/texts/gow2_texts.py`: the wording (`WORDING` whole messages, `LINES` single lines), `apply()` (used by
  `tools/pad_icons/make_overlay.py` on R_PERMA, after the icon patch), `list <wad> [regex]`, `check <wad>` (PS2 words
  left: 0 on the overlay, 59 lines on the USA table), `diff <wad>` (old / new of every changed message).
- `tools/texts/run_pc.sh <overlay dir> T|B|C <out dir>`: PC check run (silent, minimized, private disc folder with the
  overlay's TOC, since the PC runtime has no ioman overlay). T = title / Options / Controller Display, B = New Game +
  create save data on a missing store, C = Load slot 1 + overwrite it (CARD_FROM=<card>).
- The overlay is rebuilt with `python -I tools/pad_icons/make_overlay.py disc <out>` (R_PERMA_nx.WAD,
  R_SHELLA_nx.WAD, GODOFWAR_nx.toc, en_en_nx.layout); on the console the four files go to `sdmc:/switch/gow2/lang/`.

## Audit: every PS2-specific line and its Switch wording (English; the other languages reword the same ids)
Save messages: there is no card, no card slot (the `[PS2_MemoryCard_CardSlot]` tag is dropped), nothing to insert,
remove or format (a missing store is "created"). "Save data" is Nintendo's term. Where the saves physically are (SD
card) is not named. Seen = shown in a PC run with the new overlay (2026-11-13, screenshots `port/texts/shots/pc_*.png`,
not in git); the other error / out-of-space / no-card messages cannot be provoked with the native store (always
slot 1, always formatted after the first save, 8 MB of space) and were checked as text only.

| id | USA | Switch | seen |
|---|---|---|---|
| 4455 | Please insert a DUALSHOCK®2 / analog controller. | Please connect / a controller. | no (needs a pad removed) |
| 4456 | Please insert a DUALSHOCK®2 / analog controller into / controller port 1 to continue. | Please connect a controller / to continue. / (blank) | |
| 4457 | The DUALSHOCK®2 / analog controller has been removed. | The controller / has been disconnected. | |
| 4500, 4501 | MEMORY CARD / Slot 1 (2) | Save Data / (blank) | not reachable (no card select screen seen) |
| 4502 | Select Load file from / Memory Card Slot N. | Select save data to load. / (blank) | Load screen |
| 4503 | Select Save file from / Memory Card Slot N. | Select where to save your game. / (blank) | Save screen |
| 4504 | Saving Game to / MEMORY CARD (PS2) / in MEMORY CARD Slot N. | Saving / God of War® II / save data. | Saving |
| 4505 | Do not remove / MEMORY CARD (PS2)/controller / or reset/switch off the console. | Do not close the game / or turn off / the console. | Saving, Loading |
| 4506 | Create new God of War® II file on / MEMORY CARD (PS2) / found in MEMORY CARD Slot N? | Create new / God of War® II / save data? | |
| 4507 | Overwrite God of War® II file on / ... | Overwrite this / God of War® II / save data? | Save (used slot) |
| 4508 | No God of War® II Data found on / ... | No God of War® II / save data / was found. | Load on an empty store |
| 4509 | Error loading from / ... | Error loading / God of War® II / save data. | |
| 4510 | Error Saving to / ... | Error saving / God of War® II / save data. | |
| 4511 | Error formatting / ... | Error creating / God of War® II / save data. | no (error) |
| 4512 | Error reading from / ... | Error reading / God of War® II / save data. | |
| 4513 | Loading Game from / ... | Loading / God of War® II / save data. | Loading |
| 4514 | Load God of War® II file from / ... ? | Load this / God of War® II / save data? | |
| 4515, 4522 | Insufficient free space / for new save game file on / MEMORY CARD (PS2) / found in MEMORY CARD Slot 1 and 2 (N). | There is not enough / free space / to create new / save data. | |
| 4516 | Formatting / MEMORY CARD (PS2) / in MEMORY CARD Slot N. | Creating / God of War® II / save data. | |
| 4517 | MEMORY CARD (PS2) / in MEMORY CARD Slot N is unformatted. | No God of War® II / save data has been created yet. | first save on a new store (with 4527) |
| 4518, 4533 | No MEMORY CARD (PS2) / found in MEMORY CARD Slot 1 or 2 (N). | Save data / is not available. | |
| 4519 | MEMORY CARD (PS2 / found in MEMORY CARD Slot N. | Save data / found. | |
| 4520 | Insufficient free space for new save game file / on MEMORY CARD (PS2) / found in MEMORY CARD Slot N. | There is not enough free space / to create new / save data. | |
| 4521 | At least 525KB free space is required for / God of War® II Data. | At least 525 KB of free space is required for / God of War® II save data. | |
| 4523 | MEMORY CARD (PS2) / in MEMORY CARD Slot N contains / unlocked Treasures but no Saved Games. | The save data contains / unlocked Treasures / but no saved games. | |
| 4526 | Formatting Complete. | Save data created. | after 4527 Yes |
| 4527 | Do you want to format and create a save? | Do you want to create save data? | first save on a new store |

Controls (single lines inside tutorials / hints; Start = + Button, Select = - Button, `ps2_pad.cpp`):

| id | USA line | Switch line |
|---|---|---|
| 112T, 516, 523T | Press the Select Button to access it. | Press the - Button to access it. |
| 294T | Press the Start Button and then use [CircleButton] | Press the + Button and then use [CircleButton] |
| 518T | your Weapons. Press the Start Button to access the | your Weapons. Press the + Button to access the |
| 723 | Flick the right analog stick ([JoystickR]) | Flick the right stick ([JoystickR]) |

Kept as they are:
- 4450-4453 (insert / re-insert / incorrect / removed disc): cannot show, the disc is the RomFS.
- 4454 "Unsupported controller"; 4150 "Controller Display", 4160 "Vibration:", 4157-4159 Soften / Progressive Scan
  / Wide Screen (options of the game itself, no console names).
- `[L3]` / `[R3]`, `[JoystickL/R]`, `[DpadButton]` and the face / shoulder tags: sprites, already Switch letters (LS /
  RS, L / R / ZL / ZR, A / B / X / Y) through the icon patch.
- 912 "In-Game Movies - Story Format" (a movie order, not a card format).

Not changed (open):
- the **Controller Display** picture (Options): a PS2 pad drawn as FLP meshes with PlayStation symbol outlines and
  leader lines to the action names; a Switch drawing would need new meshes and moved leader lines.

## PC verification (2026-11-13, gow2-hw runner, private disc folder, silent)
`tools/texts/run_pc.sh` with the overlay from `make_overlay.py` (shots `port/texts/shots/`):
- T: title "A = Select" (`pc_title`), Options (`pc_options`), Controller Display (`pc_controller_display`, still the
  PS2 pad), Load on an empty store: "No God of War® II save data was found." (`pc_load_nosave`).
- C (CARD_FROM=port/hw/card_console.mcd, migrated to a store): Load screen "Select save data to load."
  (`pc_load_list`) -> "Loading God of War® II save data. / Do not close the game or turn off the console."
  (`pc_loading`) -> "Load Complete." -> gameplay; debug save menu -> "Select where to save your game."
  (`pc_save_list`) -> "Overwrite this God of War® II save data?" (`pc_overwrite`) -> "Saving ..." (`pc_saving`) ->
  "Save Complete." -> gameplay.
- B (no store): New Game -> save menu -> "No God of War® II save data has been created yet. Do you want to create save
  data?" (`pc_create_prompt`) -> "Save data created." (`pc_created`) -> "Saving ..." -> "Save Complete."; the store
  was created (entries.txt + files/).
- The game reads the patched table without problems in all three (no crash, the same flow as the USA table:
  port/hw runs, docs/play.md).
- Languages on the PC: the PC runtime has no console-language pick; the only table is English, so "forcing" Italian
  or French gives the same English screens (on the console the log shows the fallback, below).

## Console check (2026-11-13, handheld, `port/texts/console_texts.sh`, default update_nat19b untouched)
- The four lang files were backed up (`port/texts/con1/lang_before/`, = `port/switch/out/lang_nx/`) and the new ones
  put into `sdmc:/switch/gow2/lang/` (read back: R_PERMA_nx.WAD 5edcf418..., the other three unchanged). **Kept
  installed.**
- Log (console language Italian): `language: system it, text en, voice en -> sdmc:/switch/gow2/lang/en_en_nx.layout`,
  the TOC and both `_nx` WADs read from the overlay; both runs `ACCEPT ok`.
- Seen (shots `port/texts/shots/console_*.jpg`, not in git): title, Load screen "Select save data to load.",
  "Loading God of War® II save data. / Do not close the game or turn off the console.", gameplay, the save prompt;
  Options and Controller Display.
- Not seen on the console: the save screens after the prompt (the run's 40 shots ended there; the script now takes
  60); seen on the PC.

## European languages: checks (2026-11-13, gow2-lang2)
- PC (`NXLANG=<l> tools/texts/run_pc.sh port/switch/out/lang_eu1 T|B|C ...`, silent, shots `port/texts/shots/eu/`,
  not in git): every language's title, Options, Controller Display (it fr de es ru); Load list, loading, gameplay HUD,
  save prompt, Save screen, overwrite, saving, Save Complete (C: it fr de es ru); New Game -> create save data on a
  new store, in-game tutorial with Switch icons (B: it ru). Russian draws Cyrillic in menus, HUD and save screens.
  The save slot description "* Not A Save Point *" and the date stay English: they are not in the table (written by
  the executable).
- Console (handheld, `port/texts/console_langs.sh`, logs `port/texts/con2`, console language Italian): run1 (system
  language) `language: system it, text it, voice it -> .../it_it_nx.layout`: title, Load slot 1, gameplay, save prompt,
  overwrite, saving, Save Complete in Italian (also the ui1 open item: the save screens up to Save Complete on the
  console); run2 Options / Controller Display; run2fr / run2ru (`GOW_TEXT=fr` / `ru`) French and Russian title and
  menus. ACCEPT ok in all four; lang files read back 20 / 20 equal, restored afterwards.
- Installed as the lang overlay (LANG_OVERLAY line at the top of status.md, committed first), then the full handheld
  check on the installed default update_iopn24b with it (`port/hw/console_hw.sh update_iopn24b ... "U P M 1 2"`, logs
  `port/texts/con3/hw`): ACCEPT ok in every run, intro movie 3758 pictures ended=1, audio missing_audible=0, 0 989
  ERROR / OUT OF DATA; P: save into slot 1 ("Salvataggio completato") and fight 40.7 fps (iopn24b's own pairs 38.0 /
  39.7: not worse). run1's / run2's fixed pad scripts expect an empty slot 2 on the card copy (hw_test.mcd has slots 1
  and 2 used): run1 stayed in the overwrite prompt, run2 opened the empty slot 3; the Load of a used slot was checked in
  console_langs run1.
