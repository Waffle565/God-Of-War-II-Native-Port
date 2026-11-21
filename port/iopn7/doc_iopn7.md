**Grain 4, SMPD fn 0c / 1c / 1d / 1f, cmds 0x0b / 0x64 / 0x4e (agent gow2-iopn7, ext gow2-iop 25108ac)**:
- grain 4 (0x4ef4, `grainLfo`): one of the sound's four LFO records (+0x5c + 0x30 * byte 0 of the grain's record =
  word 0 & 0xffffff in the bank's +0x34 table): kind (byte 1) 0 = off (0x23a4 `lfoUnlink`, +0 = 0); else +0 wave
  (byte 3), +2 kind, +3 target (byte 2), +4 flags (byte 8), +6 / +8 depth (+6), +0x10 / +0x14 rate (+0xc), +0x18 (wave
  2: +4), +0x1c / +0x24 0, phase +0xc = (flags & 2 ? rand & 0x7ff : +0xa) << 16, then 0x22cc (`lfoStart`: wave 5 = two
  random numbers for +0x18 / +0x1c, the scale 0x29c4, lock 0x100, 0x242c `lfoLink` into the running list [0x1e45c]
  (count [0x1e460], at most 10, appended at the end), its first step 0x24c8 with the result unused).
- grain 7 (0x5b50, `grainPlugin`): 0x18c(record +0 plugin id, +4 fn, the sound's handle, record + 8, sound, 0, 0);
  served when the SMPD function is one the Engine knows (`smpdFn`). In sndgp it calls **SMPD fn 00 (0x2b58: a stream
  / sound started by name, the record's +8.. a name such as "SOLDATK1")** and once fn 20 (0x2d6c, SMPD's 989snd
  callback): both not transcribed, so grain 7 still declines (L100007, 116 per 195 s; the calls are logged under
  `PS2X_IOP_NATIVE_STATS=1` as `[snd989] grain 7: plugin ... fn ...`).
- SMPD functions inside the Engine (`smpdFn`, `iopSnd989SmpdFn`: cmd 0x4c reaches them when iop_native_smpd.cpp's
  own list does not serve the function): fn 0c (0x32b0(handle, kill): -1 nothing; an SMPD object (0x4da8
  `smpdObject`) runs its stop method (vtable +0x18 / +0x1c): base class 0x4fcc (nothing), 0x7840 (the wrapped 989snd
  sound stopped through #29, +8 = 0, +0 = 0), the stream class 0x121c only while other users remain (+0x154 - 1 > 0;
  the last one ends the stream through 0x1f84 / 0x1764 / 0x16ec: declines); other handles: #32 (volume 0, when kill)
  and #29 (0xcd64 `stopHandle`: lock 0x500, 0xec28, 0xf1d0(sound, 1, 0, 0))), fn 1f (0x3f9c: [0x8ca4] / [0x8ca8]),
  fn 1c (0x72a8: swaps [0x8d14]), fn 1d (0x3520: swaps [0xa1d8]).
- cmd 0x0b (0x544 -> #18 0x1bba8: the pan mode [0x1f198]), cmd 0x64 (0x5bc -> 0xdb88: [0x1ee28] = on, core 1 param
  0x801 bits 0-1 set / cleared under CpuSuspendIntr), cmd 0x4e (0x5e0 -> 0x19a88(i, lo, hi): [0x1f038 + 4 i] =
  max(lo, 0), +2 = min(hi, 0x2f)): `iopSnd989Command`, no reply word, served in batches; new override stubs 989nomid
  0544 / 05bc / 05e0 (the iopn files must be regenerated).
- SMPD class vtables (GoW II .data): 0x8328 stream (0x117c params, 0x119c, 0x121c stop), 0x8350 table class (0x2694,
  0x26e4, 0x26ec stop), 0x8710 base (0x4fbc, 0x4fc4, 0x4fcc), 0x8ae8 wrapped sound (0x771c, 0x7804, 0x7840 stop);
  method slots at +0xc / +0x14 / +0x1c with their this-deltas at +8 / +0x10 / +0x18.
Verification (PC, sndgp 195 s, bin31 = ext 25108ac, runs `port/iopnat/x1_shadow` / `x1_nat`, script
`port/iopn7/pair.sh`): shadow **0 mismatches in every path** (tick 46 817 calls, 0 declined; 4c 22 250, 68 55 314,
0b 1, 64 1, 4e 6, 09 1398, 5a 888; reached grain4 36, smpdStop 50, grain5 32, grain8 231, soundStart 1300); native:
`interpreted=0` and `missing_audible=0` in all 38 windows, batches **92.5 % whole** (7397 of 8000; w5 90.5 %), 1.2 %
handed over (w5 2.9 %), compiled 989NOMID per 5 s window 0.203 M (w5) -> **0.191 M**. PCM RMS per 10 s vs the shadow run
-3.2 .. +3.2 %; trace compare without the getter lines (first 150 000 lines, `port/iopnat/x1_cmp_noget.txt`): RPC
segments with equal LIBSD calls **99.62 %**, differing calls 4.06 % (w5 vs u5 99.59 % / 3.74 %, two oracle runs 98.58 % /
7.27 %): within the noise.
