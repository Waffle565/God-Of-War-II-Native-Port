# Dubbed voices and movies from the European disc

The USA disc (SCUS-97481) is English only. The European disc (SCES-54206, files in `disc_eu/`, [disc.md](disc.md))
holds the same game with French, German, Italian, Spanish and Russian dubbing. Texts come from it already
([texts.md](texts.md) "European languages"); this file is about the voices and the movie sound. The USA executable
stays the game; only data is taken from the European disc.

## How the European disc stores the languages (found 2026-11-15, gow2-lang3)
Language numbers are the same in both executables and in SMPD.IRX (byte-identical on both discs, as are 989NOMID and
LIBSD): **0 English, 1 French, 2 German, 3 Italian, 4 Japanese, 5 Korean, 6 Russian, 7 Spanish** (8 UK English on the
European disc). Evidence: the European ELF's letter string `AFGIJKRSU` at 0x1d90a1 (R_PLoc<letter>), SMPD's folder
name table at 0x8ddc (French/ German/ Italian/ Japanese/ Korean/ Russian/ Spanish/ English/, i.e. language - 1), and
the two dub tables below. The language global is [0x2d7a44] in the USA ELF (0, never set), [0x2d73c4] in the European.

### Voices (VAG streams, three VPKs)
- 167 of the 194 `<name>.VAG` files have dubs `<name>.VA1` .. `.VA5`, and `HD1002Q` / `H_BOG20A` / `H_BOG80A.VPK`
  have `.VP1` .. `.VP5`; the European `.VAG` / `.VPK` themselves are byte-identical to the USA ones (170 of 170
  compared). The other 27 VAGs (e.g. `MEDLAUGH`, `AL_G`, `16G*TR`) have no dub: sounds, not speech.
- The digit is SMPD's table at 0x8b44 (data): `digit = [0x8b44 + 4 * language]` = -1 1 2 3 -1 -1 5 4 for languages 0..7,
  so **VA1 French, VA2 German, VA3 Italian, VA4 Spanish, VA5 Russian**. SMPD 0x632c (`smpdOpenByName`'s CD file) replaces
  the extension's last character by that digit when it is > 0 and the file is in the TOC ([iop-native.md](iop-native.md)
  fn 00); the language reaches SMPD by fn 1d ([0xa1d8]).
- The dub files are VAGp like the English ones, often at another sample rate (e.g. 01GAA: English 44100 Hz, Italian
  22050 Hz, half the bytes). 989snd takes the rate from the header of the file it streams (989NOMID 0x15c3c: rate at
  +0x10, pitch = rate * 4096 / 48000), so a dub file can stand in for the English one under its name.
- Size per language: 9.5 - 10.4 MB (VA + VP, sector-aligned).

### Movies (PSS)
- Same 43 PSS names on both discs; the European disc has only 9 of the 39 PSW files (the 16:9 variants; the USA game
  picks PSW over PSS only with flag 0x80 from the EE, SMPD 0x632c). Video: **640x448 on both**, but 25 fps on the European
  disc (MPEG frame rate code 3) against 29.97 on the USA one (code 4): the European video cannot replace the USA one
  without changing the player's pacing.
- Sound: private stream 1 packets with the 4-byte header `ff a1 00 <track>`; the USA movies have track 0 only, the
  European ones **six tracks 0..5** in 31 of the 43 movies (12 movies without speech have track 0 only). The track
  played is the decoder's channel = mpeg struct +0x148 = movie request +0x9c = `[0x2d79c0 + 4 * language]` (USA;
  European 0x2d7340) = -1 1 2 3 -1 -1 5 4: **track 1 French, 2 German, 3 Italian, 4 Spanish, 5 Russian**, track 0
  English (channel -1 = the first). Path: 0x190c74 (`sw v0, 0x9c(s0)`) -> 0x191368 -> 0x191a28 -> create 0x191ca0
  (`t1` -> s7 -> +0x148, 0x191d94) -> 0x192790 (sceMpegAddStrCallback(type 3 ADPCM, channel +0x148, 0x1929e0)).
- Each track is the same SPU ADPCM stream format as the USA one (SShd type 0x10, 48000 Hz, 2 channels, same SShd /
  SSbd header). **The European track 0 is byte-identical to the USA track 0** in 42 of the 43 PSS (ATLASHAND.PSS: the
  USA PSS is 18 bytes shorter at the end; its PSW matches), so the tracks are aligned to the same movie start and
  length: a dubbed track can replace the USA track byte for byte and the USA video / pacing stay as they are. Tracks
  1..5 have the English length except in DEATHLASTSPARTAN (Italian 1856 bytes shorter) and INTROATROPOS (5440 shorter).
- Sound bytes per language: 146 MB over the 31 speaking PSS (the whole movies: ~2.2 GB).

### Movie pictures with text (checked 2026-11-15, gow2-lang4): nothing translated
- The European disc has **one picture stream per movie** for all languages: the TOC holds only the 43 `<name>.PSS`
  (+ 9 PSW), no per-language movie files, and every PSS has only packets of stream 0xE0 (video), 0xBD (the six
  sound tracks) and 0xBE (padding): no sub-picture or subtitle stream. So no movie picture can carry a translated text.
- `python -I tools/lang_audio/movie_frames.py scan disc disc_eu <out>` decoded all 43 movies of both discs (PyAV,
  offline) and compared the pictures every 0.2 s of movie time (grey 160x112, 10x8 blocks, a block counted when it
  differs by > 30 levels for >= 1.6 s; result `port/lang4/scan.tsv`). 26 movies show no lasting difference; the others
  were looked at side by side (`movie_frames.py shot`, USA left / European right, `port/lang4/frames/`, gitignored):
  the differences are another cut or timing of the same shot (BKDRAGINTRO, DEATHKRATOS, ATLASTITANWAR, ITEMLIGHTNING,
  TRANSLATOR2DEATH, ISLEKICKDOOR, RHODESRETURN, GAIAPEPTALK, DEATHATHENA, ENDMOVIE) or another picture size
  (ISLEHORSEPULL: 464 of the European pictures are 640x512). No text.
- The only text in the movies is **BONUSCREDITS** (staff credits): **English on both discs**; the European list has
  other names / timing (e.g. at 120 s: USA producers, European voice-over staff) but is not translated. ENDMOVIE ends
  on black, no title card.
- So the port keeps the USA video for every movie (with the language's sound track, below). Not needed but noted: the
  runtime's picture pacing already follows the stream's frame-rate code (ext `MPEG.cpp` `mpegPictureIntervalQ32`,
  25 fps = 2.4 fields per picture), untested with a 25 fps movie.

## How the port uses them
In the language overlay (`sdmc:/switch/gow2/lang/<l>_<l>_nx.layout`, chosen from the console language,
[texts.md](texts.md)):
- **Voices**: the language's `GODOFWAR_<l>_nx.toc` points every dubbed `<name>.VAG` / `.VPK` entry (all its copies) at
  the dub file's bytes, which lie past the end of the USA disc in PART2's range like the text WADs. The dubs of one
  language are one file (`VOICE_<l>_nx.bin`, each dub sector-aligned), so the layout gains one `file` line. The
  executable and SMPD open `<name>.VAG` as before (language 0) and get the dub. Nothing in the runtime changes.
- Russian (text only via `GOW_TEXT=ru` until the runtime's `SetLanguage_RU` line ships) gets the voices but no movie
  dubs (`--movie-langs it,fr,de,es`: 146 MB of SD saved).
- **Movies**: `dub <lsn> <size> <file>` lines (GoW1's dubbed-movie mechanism in ps2xIOP `disc_source.cpp`): reads of
  the movie's sectors get the sound bytes of its track-0 packets replaced by the language's track. GoW II's movie sound
  is already ADPCM, so the dub file (`GOWDUB2`) holds the raw track bytes and the runtime copies them (GoW1's `GOWDUB1`
  holds ADPCM decoded into the movie's PCM). Builds without `GOWDUB2` support skip such a dub ("not a dub file") and
  play English.

## Tools and checks
- `python -I tools/pad_icons/make_overlay.py disc <out> --eu disc_eu --movies [--psw] [--langs it,...]` writes the
  overlay with voices and movie dubs (`port/switch/out/lang_eu2/`, gitignored; ~4 min). English files and the language
  WADs are byte-identical to lang_eu1; only the language TOCs and layouts change, plus `VOICE_<l>_nx.bin` (9.5 - 10.4 MB)
  and `<l>_mov/` (31 dubs, 146 MB) per language. PSW dubs only with `--psw` (the game plays the PSS, below).
- `python -I tools/lang_audio/gow2_lang_audio.py overlay disc disc_eu <overlay> <l>`: every TOC file as the runtime
  serves it (layout files over the PAKs) against the expected bytes (the dub for the 170 dubbed VAG / VPK, the USA file
  otherwise) and every dub applied to its USA movie (video bytes unchanged, track 0 = the European track). 2026-11-15:
  fr de it es ru: 0 mismatches, 31 of 31 dubs good. `check <usa> <eu> <l> [MOVIE ...]` does the same from the discs.
- The runtime side (ext `ps2xIOP/src/disc_source.cpp` GOWDUB2) was checked with a stand-alone reader (disc_source.cpp
  + a 30-line main reading a movie in 16-sector reads, the read-ahead on): ATLASHAND, DEATHLASTSPARTAN and INTROHUD
  served through the it layout have the md5 of the Python `apply_dub` result.
- `python -I tools/lang_audio/pcm_match.py <GOW_AUDIO_PCM dump> disc_eu <movie> <track> ...`: decodes a track and
  finds it in a run's PCM dump (start / middle / end windows: offset, drift, correlation).
- PC run 2026-11-15 (gstex runner, silent, `tools/texts/run_pc.sh` NXLANG=it, New Game, 360 s; the movie dub as a
  whole dubbed INTROHUD copy at the movie's LSN since that runner predates GOWDUB2; same bytes as the GOWDUB2 result):
  `[disc] overlay read: ...VOICE_it_nx.bin` (dubbed voices streamed), the intro movie `served=3758 ended=1`, 0 `989
  ERROR` / OUT OF DATA / MISSING FILE, `missing_audible=0` in every window. pcm_match on the dump: the movie starts at
  33.6 s of the dump; at the speech windows the Italian track correlates 0.65-0.87 against 0.17-0.34 for English
  (equal at music-only windows), offsets within +-0.1 s (the output resampler's jitter) from the first window to the
  last (115 s: -2 ms): in sync to the end.
- Console 2026-11-15 (handheld, console language Italian, test update `update_lang3a` = ext gow2-lang3 3c113e2 on
  gow2-switch 71ed310, main md5 6bbbf901...; `port/lang3/console_lang3.sh`, logs `port/lang3/con1/`): M (New Game +
  intro movie at once): `language: system it, text it, voice it`, `[disc] dub read: .../it_mov/INTROHUD.PSS.dub`,
  `served=3758 ended=1`, 0 `989 ERROR` / OUT OF DATA / MISSING FILE, missing_audible 0 in every window, ACCEPT ok;
  ME (GOW_TEXT=en): `text en, voice en -> en_en_nx.layout`, no dub / VOICE read (English), movie ended, 0 errors;
  V (New Game, no skip, 330 s): `overlay read: VOICE_it_nx.bin` + the Italian dub, movie ended, 0 errors. The movie
  pacing is the USA one in both languages (frame 3750 at 125.2 s wall in M and ME). Default restored (md5 read-back).
  Overlay files on the SD: 149, sizes all equal to lang_eu3 (FTP tree listing), md5 read-back file by file in con2.
- Default since 2026-11-15: update_lang3b (gow2-switch 336e648 with GOWDUB2), full handheld check chk2 passed
  (status.md CURRENT_DEFAULT); the overlay above is installed (LANG_OVERLAY line, md5 read-back of all 149 files).
