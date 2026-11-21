## IOP: 989snd tick fallbacks + RPC side, new default update_iopn6c (agent gow2-iopn6, 2026-11-12) - handoff
Details: [iop-native.md](iop-native.md) "The tick's last fallbacks", "The batch 0x4d as one native call", "Remaining";
[switch.md](switch.md) "Default update_iopn6c".
- **THE console default now: update_iopn6c** (`port/switch/out/update_iopn6c/`, **main md5
  7194066c3fcef2523680b99096e5c981**, npdm f5ea5ffbe7ab9945d71c766be288024d, installed 2026-11-12 05:18 and read back)
  = **gow2-switch 765992f** (gow2-clip's 7ebed7f + gow2-iop 6095c38; update_iopn5's source 753ac8d is an ancestor).
  Every agent restores **update_iopn6c** after a test (`port/iopnat/console_snd6.sh` takes `DEFAULT_UPDATE=`). Before
  the install the console had update_iopn5.
- Native now (ext gow2-iop 537b3be, da8f4a1, 8827158, d04668a, 6095c38): 989snd's tick with all its former fallbacks
  (grains 5 / 8 / 9 / 24 / 39, 0x3f94 sound start, 0xf1d0 in general, 0x12a78 stream end, 0xf728, the effect change:
  0 tick declines in sndgp), the batch 0x177c as one native call (hand-over to the IRX loop at the first command not
  served), cmds 0x09 / 0x0a (`iopSnd989Command`), SMPD fn 0a (sound start via #114) and fn 13 (descriptor word).
- PC (sndgp 195 s): shadow v1 .. v9 **0 mismatches** in every path (v9 = 6095c38); native w5: batches 90.5 % whole,
  `interpreted=0` / `missing_audible=0` in all windows, compiled 989NOMID per 5 s 0.44 M (gow2-iopn5) -> **0.203 M**.
- Console (handheld, max clocks, test card copy): update_iopn6 (gow2-def11, up to 8827158) and **update_iopn6c** both
  passed (`port/iopnat/con_iopn6/`, `con_iopn6c/`): movie 3758 pictures with sound, Save Complete, fight 38.9 / **39.0
  fps** (update_iopn5 39.0 by the same measure, `port/iopnat/con_sum.py`), Load into gameplay, 0 interpreted, 0
  missing_audible; 6c: batches 93 % whole in the fight, compiled 989NOMID 0.178 M per 5 s there (update_iopn5 0.520).
- Merged gow2-iop 6095c38 into **gow2-switch 765992f** (the merge touches only ps2xIOP). `/root/g2sw/inputs/iopn`
  updated (old: `inputs/iopn.pre-gow2-iopn6`; 989nomid stubs 04ec / 0518 / 177c); `/root/g2sw/inputs-iopn6` holds
  the same content (used to keep the /root/gow2-iop-build VU1 pregen path). update_iopn6 / 6b are superseded.
- **Next (task order)**: the rest of task 3 - grain 7 (0x5b50, a plugin call from a grain) and grain 4 (0x4ef4, LFO
  start 0x22cc), the batch's remaining SMPD functions (0x4c fn 06 / 0c / 07 / 1f / 10 / 03 / 1c / 1d / 22, 0x68 fn 0f /
  0d, cmd 0x4e / 0x0e / 0x0f / 0x64 / 0x0b), boot commands 0x00 / 0x3b / 0x3c / 0x3e, the bank loader (server 0x1964,
  #9 0x80f0), the RPC servers, 989snd's stream loader and SMPD's threads, until 989NOMID and SMPD are not loaded; then
  task 4. List with sizes: iop-native.md "Remaining" item 0.
- Scripts (not in git, port/iopnat/): build_sw6.sh, inputs_iopn6.sh, cmp_inputs6.sh, console_snd6.sh (DEFAULT_UPDATE
  required), install6.sh, con_sum.py (console log summary), iopn6_section.md (this text). PC builds: `cmake --build
  out/build --config RelWithDebInfo --target ps2EntryRunner -- -m:2` in ext/PS2Recomp-iop, copies `port/iopnat/bin21..
  bin30`; regenerate the iopn files into a scratch folder and copy only the changed ones (all objects rebuild otherwise).
