## IOP: grain 4, SMPD fn 0c / 1c / 1d / 1f, cmds 0x0b / 0x64 / 0x4e (agent gow2-iopn7, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "Grain 4, SMPD fn 0c / 1c / 1d / 1f, cmds 0x0b / 0x64 / 0x4e", "Remaining" item 0
(the new order a-d).
- DEFAULTLINE
- Native now (ext gow2-iop 25108ac): 989snd grain 4 (LFO set / start), SMPD fn 0c (stop: object stop methods and
  989snd #32 / #29), fn 1c / 1d / 1f through cmd 0x4c, cmds 0x0b / 0x64 / 0x4e (new 989nomid stubs 0544 / 05bc / 05e0
  in tools/iop/native_overrides.txt: regenerate the iopn files). Grain 7 was looked at: it calls SMPD fn 00 (start by
  name) / fn 20, both part of SMPD's stream core, still IRX.
- PC (sndgp 195 s, bin31): shadow x1 **0 mismatches** in every path; native x1 `interpreted=0` / `missing_audible=0`,
  batches 92.5 % whole (w5 90.5 %), compiled 989NOMID per 5 s 0.203 -> 0.191 M, trace compare 99.62 % / 4.06 % (noise
  98.58 % / 7.27 %), PCM RMS -3.2 .. +3.2 %.
- CONSOLELINE
- Merged gow2-iop 25108ac into **gow2-switch 88a7b01** (ps2xIOP only; 765992f is an ancestor). Switch inputs: new
  iopn_989nomid file in `/root/g2sw/inputs/iopn` (old: `inputs/iopn.pre-gow2-iopn7`) and in `/root/g2sw/inputs-iopn6/iopn`
  (old: `inputs-iopn6/iopn.pre-gow2-iopn7`; that folder is what /root/gow2-iop-build is configured with).
- `989 ERROR 55` explained (iop-native.md "Remaining"): 989snd's error 0x37 in the stream channel step 0x1324c (a
  stream out of data during the New Game load / the movie on the console); the native step declines on that path and
  the IRX code reports it, so it is not a native-code difference; PC runs never show it. Not fixed (CD / loader timing).
- **Next**: iop-native.md "Remaining" item 0 a-d: SMPD's streaming core with its threads first (fn 06 459 / grain 7's
  fn 00 116 / fn 07 16 / 0x68 fn 0f 16 per 195 s), then fn 10, the effect commands 0x0e / 0x0f (SPU RAM allocator),
  boot commands, the bank loader and 989snd's servers / stream loader thread; then task 4.
- Scripts (not in git, port/iopn7/): pair.sh (shadow + native sndgp runs of one binary), inputs_iopn7.sh, build_sw7.sh,
  console_snd7.sh (console_snd6.sh that reads the default to restore from this file at restore time), batchstat.py
  (batch sub-commands by fn from a sound trace).
