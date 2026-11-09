# Movies (FMV) in God of War II

Status (2026-11-08, gow2-play2): **the intro movie plays on PC with its sound.** Pictures are decoded natively
(libmpeg2 in ext `ps2xRuntime/src/lib/Kernel/Stubs/MPEG.cpp`, as in GoW1, see GoW1 docs/fmv.md); the sound goes
through the game's own SPU2-voice path into the native SoundEngine. Speed: 30 pictures per wall second with the
sound in sync since the movie loop keeps guest time at the wall clock (`catchUpToWall` per loop iteration, 2026-11-09,
[play.md](play.md) "Movie in real time"; before: ~26 pictures/s, 0.85x, ~17 % audio underruns on the PC, 0.55x on the
Switch with the earlier one-field catch-up).

## How the game plays a movie (USA, SCUS-97481)
- Movie function 0x1910A8 (state machine, state word 0x2D8190, jump table 0x2EA840 for states 1..11): states 3..9
  open the file, create the decoder (0x191CA0 -> sceMpegCreate) and decode two pictures ahead (0x191AB0 called in
  states 6 and 8); **state 10 = loaded, waiting for the start flag 0x33757C**; state 11 = playing (loop 0x191620 ..
  0x191828: stream reads 0x187A58 / 0x187AC0 in 0x4000-byte blocks, picture 0x191AB0, end test 0x191BD0, sound drain
  0x191B58; pad skip when 0x2D8194 is set: the PCSX2 "skip cutscenes" patch writes 0x2D8194 = 1).
- The start flag is set by 0x190E88(1) (also sends SMPD command 0x1C), called by the level script 0x1DD6E0 when the
  in-engine scene before the movie is over. For the intro that scene runs ~170 s at the current PC speed;
  `GOW_MOVIE_NOW=1` (overrides, test only) sets the flag as soon as the movie waits in state 10.
- Movie struct = `sceMpeg` 0x337598 (pointer at 0x337700): +0x48 read buffer, +0x4C bytes in it, +0x60 read callback,
  +0x50/+0x54 picture counters, +0x58/+0x5C size (640x448), +0x94[] picture buffers, +0xE8/+0xEC video ES ring
  base/size, +0xF0 write, +0xF4/+0xF8 IPU send/read, +0xFC/+0x100/+0x104/+0x108 audio ring base/size/read/fill,
  +0x10C the 0x28-byte SShd+SSbd header, +0x134 audio-ring-full flag, +0x13C elementary-stream mode, +0x140 mode
  (2 = PSS), +0x144 audio type (1 PCM, 2 ADPCM, 3 = 512-byte units), +0x14C picture format, +0x154 error.
- Decoder callbacks: stream type 0 (M2V) 0x192870 copies the video ES into the ring at +0xE8; type 3 (ADPCM) 0x1929E0
  skips the 4-byte sub-stream header, keeps the 0x28-byte header and appends the rest to the audio ring (returns 0 and
  sets +0x134 when full); sceMpegCbNodata 0x192BA8 (feeds the IPU with toIPU DMA from the ES ring, demuxing more
  with 0x192D20 when less than 0x2000 bytes are left), background 0x192CE0, error 0x192D18. Picture: 0x192258 ->
  sceMpegGetPicture 0x2ABF48 (or GetPictureRAW8 for formats 0x102/0x103). `sceMpegDemuxPss` 0x2B01B8 is a guest
  wrapper of the stubbed sceMpegDemuxPssRing.

## Movie sound
- The PSS audio is private stream 1, sub-stream **0xA1**, `SShd` type **0x10 = SPU ADPCM**, 48000 Hz, 2 channels,
  interleave 0x20 (GoW1: sub-stream 0xA0, type 1 = PCM16). The game registers an ADPCM (type 3) callback; the stub now
  takes the codec from the SShd header instead of the sub-stream id (0xAn alone meant PCM).
- Sound path: 989snd RPC (sid 0x123456) fn 0x3B (setup: 0x400, 0x1000, ...; returns the IOP buffer 0x776A0), 0x3E
  (start: 0x776A0, 0x400, 0, 48000, 2 channels), then per 0x100-byte chunk and channel fn 0x5A(0x100, offset): the
  IOP copies the chunk with sceSdVoiceTrans into a 0x1000-byte SPU ring per channel (0x13D300 left, 0x13E300 right,
  played by core 1 voices 0/1 at pitch 0x1000); fn 0x5B returns the play position (from the voice NAX).
- EE side: drain 0x18FDA0 -> 0x190488 (ADPCM): free space = (0x5B position - 0x3374CC) & 0xFFF; each channel's chunk
  is deinterleaved by **0x1901E8 with a scratchpad DMA in interleave mode** (toSPR CHCR 0x108, D_SQWC = skip |
  transfer << 16, then fromSPR to 0x3373C0), flags set (first block 6/2, ring end 3), sent by SIF DMA (0x190190).
  The runtime lacked scratchpad interleave mode: the chunk buffer kept stale bytes (a sine table), the voices looped
  on random end flags, the position never moved and the audio ring stayed full. Fixed in ext ps2_memory.cpp
  (`tryProcessScratchpadDma`, MOD = 2).
- Check: `GOW_AUDIO_PCM` dump of the movie: RMS 2-8k per second, first-difference / RMS 0.1-0.4 (real audio; noise is
  1.3-1.4); `[MPEG:diag] audio packets queued=N taken=N refused=0`.

## Fixed on the way
- **sceIpuInit ran another game's code**: the upstream IPU stub invoked the guest's `setD4_CHCR` at a fixed address
  0x126428 (not a GoW address) as an HleCall. In GoW II that is the middle of the menu drawer 0x126148, so the movie
  start ran half a frame on a copy of the caller's registers and corrupted the display list (the "interleaved EE
  contexts" of the previous handoff). The invocation is gone (the IPU DMA is never used by the native decoder).

## Diagnostics
- `GOW_MPEG_DIAG=1`: pictures, callbacks, sync lines, audio queued/taken/refused; `GOW_MPEG_DIAG=<n>` (n > 1) also the
  first n `[MPEG:ring]` demux calls and `[MPEG:nodata]` callback results.
- `GOW_INV_LOG=<n>`: guest invocation push/pop (kind, pc, parent pc) except plain interrupts; `[gow2-inv] no function`
  marks an invocation that ended early.
- `PS2X_TRACE_RPC=123456` (989snd calls with short sends/replies), `GOW_SND_TRANSLOG=<n>` (sceSdVoiceTrans with the
  block flag nibbles), `GOW_SND_VOICEDUMP=2` (sounding voices every 5 s of output).
