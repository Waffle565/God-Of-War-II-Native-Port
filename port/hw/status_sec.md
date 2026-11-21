## Native save store + direct hardware calls, new default update_hw3 (agent gow2-hw1, 2026-11-12) - handoff
Details: [saves.md](saves.md), [iop-native.md](iop-native.md) "Direct hardware calls".
- **THE console default now: update_hw3** (`port/switch/out/update_hw3/`, **main md5
  710afe5923064333c7e8251edd909e4d**, npdm f5ea5ffbe7ab9945d71c766be288024d) = **gow2-switch 3294847** (contains
  update_iopn14's 127a596 and ea9f73b; also gow2-nat15's 7ca22d0, first console-run here). Every agent restores
  **update_hw3** after a test. Before: update_iopn14 (main a3a8c8bbf602929d31e46552466b8799, gow2-switch 127a596).
- Native now (ext branch gow2-hw, worktree `ext/PS2Recomp-gstex`, merged into gow2-switch d3c4488 / a54fb81 / 3294847):
  - **Saves**: the game's libmc2 calls answered by C++ on a host save store `<card>.saves/` (plain files +
    `entries.txt`), per account on the Switch (`users/<uid>/play.saves/`); an existing card image is migrated once at
    start (read back + compared; the image is never changed). Session backup `<store>.bak` (file by file: fs::copy
    and directory iterators fail on the Switch). `GOW_NATIVE_MC2=0` = libmc2 + MC2_D on the image, `GOW_MC2_TRACE=1`.
  - **Direct hardware calls**: movie DMA helpers 0x2AAE50 / 0x2AAEC8 / 0x2AAE08, movie display 0x2AA880 / 0x2A8C78,
    scratchpad copy 0x1901E8, GS FINISH handler 0x18A278 + install 0x18A328 -> PS2Memory dmaDirect* /
    scratchpadDirect / gsDisplayStore / gsFinish* (`GOW_DIRECT_HW=0` = register path, `GOW_SPR_DIAG=1`).
- PC: save store = oracle (same calls / results, files byte-equal, migrated card loads); movie identical on both paths
  (26 870 scratchpad copies byte-equal), register-path IO 732k -> 200k / 180 s.
- **Console (handheld, max clocks, FTP; logs port/hw/con1..con4, not in git)**: users' folders hold no GoW II saves
  (only user.txt; backed up read only to port/hw/user_saves_backup/2026-11-12). update_hw3: intro movie 3758 pictures
  served + ended, picture correct, `missing_audible=0` in all 37 windows (update_hw1: all 26 870 scratchpad copies
  byte-equal to the PC oracle); migrated test card copy -> save into slot 2 Save Complete, session `.bak` written (all
  14 files); fresh boot -> Load slot 2 (same FNV as written) -> gameplay; a migrated console-written card copy loads
  slot 1 into gameplay (update_hw1). Fight **40.7 fps** avg (35.4-42.6) vs update_iopn14 **38.8** (33.2-58.2) in the
  same session (default first; the default's run uses the bot's clicks, the test's the guest pad script).
- Test tooling: `GOW_DEBUG_SAVE=<s1>,<s2>,...`, pad items `r<k>+<s>:button` (seconds after the k-th save request;
  console saves are driven this way, the bot's timed clicks missed the menu). Scripts (not in git): port/hw/ (run.sh with
  `GOW_AUDIO_OUT=0` + refuses a runner without it, pcbuild.sh, build_sw.sh + prune_elf, console_hw.sh (phase 1b = pad
  script save), ftp_tree.py (one LIST per connection: sys-ftpd), diskcheck.sh).
- Open: one VIF1 CHCR read + store at boot (0x14D130 / 0x14D140) still on the register path; the PC runner in
  ext/PS2Recomp-gstex lacks GOW_AUDIO_OUT (92639e9) until gow2-switch has it.
