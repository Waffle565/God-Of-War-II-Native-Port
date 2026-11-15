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
- Size per language: 8.2 - 8.4 MB (VA) + ~1.3 MB (VP).

### Movies (PSS)
- Same 43 PSS names on both discs; the European disc has only 9 of the 39 PSW files (the 16:9 variants; the USA game
  picks PSW over PSS only with flag 0x80 from the EE, SMPD 0x632c). Video: **640x448 on both**, but 25 fps on the European
  disc (MPEG frame rate code 3) against 29.97 on the USA one (code 4): the European video cannot replace the USA one
  without changing the player's pacing.
- Sound: private stream 1 packets with the 4-byte header `ff a1 00 <track>`; the USA movies have track 0 only, the
  European ones **six tracks 0..5** in 30 of the 43 movies (13 movies without speech have track 0 only). The track
  played is the decoder's channel = mpeg struct +0x148 = movie request +0x9c = `[0x2d79c0 + 4 * language]` (USA;
  European 0x2d7340) = -1 1 2 3 -1 -1 5 4: **track 1 French, 2 German, 3 Italian, 4 Spanish, 5 Russian**, track 0
  English (channel -1 = the first). Path: 0x190c74 (`sw v0, 0x9c(s0)`) -> 0x191368 -> 0x191a28 -> create 0x191ca0
  (`t1` -> s7 -> +0x148, 0x191d94) -> 0x192790 (sceMpegAddStrCallback(type 3 ADPCM, channel +0x148, 0x1929e0)).
- Each track is the same SPU ADPCM stream format as the USA one (SShd type 0x10, 48000 Hz, 2 channels, same SShd /
  SSbd header). **The European track 0 is byte-identical to the USA track 0** in 42 of the 43 PSS (ATLASHAND.PSS: the
  USA PSS is 18 bytes shorter at the end; its PSW matches), so the tracks are aligned to the same movie start and
  length: a dubbed track can replace the USA track byte for byte and the USA video / pacing stay as they are. Tracks
  1..5 have the English length except in DEATHLASTSPARTAN (Italian 1856 bytes shorter) and INTROATROPOS (5440 shorter).
- Sound bytes per language: ~150 MB over the 30 speaking PSS (the whole movies: ~2.2 GB).

## How the port uses them
In the language overlay (`sdmc:/switch/gow2/lang/<l>_<l>_nx.layout`, chosen from the console language,
[texts.md](texts.md)):
- **Voices**: the language's `GODOFWAR_<l>_nx.toc` points every dubbed `<name>.VAG` / `.VPK` entry (all its copies) at
  the dub file's bytes, which lie past the end of the USA disc in PART2's range like the text WADs. The dubs of one
  language are one file (`VOICE_<l>_nx.bin`, each dub sector-aligned), so the layout gains one `file` line. The
  executable and SMPD open `<name>.VAG` as before (language 0) and get the dub. Nothing in the runtime changes.
- **Movies**: `dub <lsn> <size> <file>` lines (GoW1's dubbed-movie mechanism in ps2xIOP `disc_source.cpp`): reads of
  the movie's sectors get the sound bytes of its track-0 packets replaced by the language's track. GoW II's movie sound
  is already ADPCM, so the dub file (`GOWDUB2`) holds the raw track bytes and the runtime copies them (GoW1's `GOWDUB1`
  holds ADPCM decoded into the movie's PCM). Builds without `GOWDUB2` support skip such a dub ("not a dub file") and
  play English.
