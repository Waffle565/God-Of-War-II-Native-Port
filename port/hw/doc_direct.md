
### Direct hardware calls (gow2-hw1, ext gow2-hw, master gow2_overrides.cpp `installDirectHardware`)
The three register-path items of the inventory are game overrides that call the runtime's native services with the
values the code would have stored (new `PS2Memory` entry points, `PS2X_DIRECT_HW`): no channel, D_STAT, D_SQWC, CSR or
display register is written or read on these paths. `GOW_DIRECT_HW=0` = the recompiled helpers on the register path.
- Movie DMA helpers (Sony movie sample library, channel table 0x2D9340, mode table 0x33E9D8): 0x2AAEC8 send chain ->
  `dmaDirectChain` (VIF1 / GIF picture packets), 0x2AAE50 send normal -> `dmaDirectNormal` (IPU: nothing to move),
  0x2AAE08 set mode: D_SQWC not stored.
- Movie display: 0x2AA880 (per picture SMODE2 / DISPFB1 / DISPLAY1, left on the generic path by the recompiler) and
  0x2A8C78 (DISPFB2) -> `gsDisplayStore`.
- Scratchpad copy 0x1901E8 (movie sound ADPCM deinterleave) -> two `scratchpadDirect` calls (toSPR interleave, fromSPR).
- GS: 0x18A278 (FINISH handler) and 0x18A328 (its install, CSR = 6) -> `gsFinishPending` / `gsFinishAck`.
Overrides of game code are the recompiler's own output with only those accesses replaced (registered for the entry and
every resume pc; regenerate them if the recompiler changes); the pure helpers are C++.
Check (PC, intro movie at once, `port/hw/run.sh M`): movie 3758 pictures served and ended on both paths, audio missing
in 1 of 78 windows on both; `GOW_SPR_DIAG=1`: all 26 870 scratchpad copies with the same arguments and the same
destination bytes (FNV) on both paths; `GOW_IO_HIST`: register-path accesses 732k -> 200k per 180 s, the generic sites
in 0x2AAxxx / 0x1902xx / 0x18A314 / 0x18A35C / 0x2AA92C-0x2AA950 / 0x2A8D5C / 0x2AAE3C gone (left: one VIF1 CHCR read +
store at boot, 0x14D130 / 0x14D140, and the native services' own counters); save + load and gameplay unchanged.
