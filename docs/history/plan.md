> Setup-era plan (2026-11-08), moved here unchanged by gow2-tidy (2026-11-21); relative links below point into docs/.

# Plan: God of War II native port, reusing the God of War I pipeline

Reference project: `C:\Users\lovas\Claude\God Of War` (GoW1, USA SCUS-97399 port on `ext/PS2Recomp-kl`, branch
`gow-usa-kl`, plus the Switch work). That repo is **read-only** from here: copy what is needed, never edit it.

## What the survey says (details: [elf.md](elf.md), [disc.md](disc.md))
- **Same engine generation, same SDK.** Same SDK 3.0 libraries (libkernl, libcdvd, libdma, libipu + libmpeg,
  libpad2 + libdbc, libmc2 3010, libscf, libgraph), same Sony 989snd EE side, same IRX set (SIO2MAN, DBCMAN, SIO2D,
  MC2_S1, DS1O_S1, MC2_D, DS2U_D, LIBSD, 989NOMID) except the streamer, now `SMPD.IRX` (GoW1: `SMPD_IOP.IRX`).
  Same disc layout scheme (SYSTEM.CNF, IOPRP300.IMG, GODOFWAR.TOC, PART1.PAK on layer 0, PART2.PAK on layer 1).
- **Same ELF shape**: entry 0x100008, one RWX PT_LOAD at 0x100000, no symbols, `.data` WAX, 23 `.DVP.overlay.*`
  sections (zero-filled placeholders, the real VU microcode is streamed at run time) with nearly the same names/sizes
  as GoW1 (one VU program family, id 4126919515, was rebuilt).
- **SDK code is reusable by signature**: of the 406 named bindings in GoW1's `port/usa/recomp.toml`, 359 were found
  uniquely in GoW II by masked byte signature (immediates and jump targets masked), and the misses are game vfuncs /
  type_info (game code) plus ~20 small duplicated SDK helpers. Map: `port/sdk_map.csv`.
- **Game code is not**: only ~17 % of GoW1's game-code bytes reappear unchanged (986 of ~4200 non-trivial
  functions), so every game address, override, hook and struct offset from GoW1 has to be found again.

## Reuse directly (copy or new worktree, no change expected)
1. **PS2Recomp-kl** (recompiler, ps2xRuntime, ps2xIOP): cloned (not a worktree, so the GoW1 repo stays untouched)
   into `ext/PS2Recomp`; branch `gow2` starts from GoW1's `gow-usa-kl` plus a snapshot of the GoW1 Switch tree in
   WSL (`/root/src-mlang`, the most advanced runtime, which lived only as a patch stack outside git). Everything
   generic comes along: the recompiler bug fixes (64-bit
   branches, FPU/VU0 semantics, PMULTH, ...), HLE cdvdman + `DiscSource` (extracted disc, `.disc_layout`), native
   pad / memory card / SIF / IOP thread, native sound engine (LIBSD boundary + 989snd), libmpeg2 FMV, the native GS
   renderer, the deko3d Switch backend.
2. **Tools**: `iso_extract.py` (already used), `find_functions.py` (generalized here to read section bounds from the
   ELF), the EE differential tester / PCSX2 reference tools, trace and capture tools, Switch build env
   (`port/switch/env_setup.ps1`, WSL devkitPro), switch_bot / FTP test tooling.
3. **SDK bindings**: the 359 matched stubs/handlers of `port/sdk_map.csv` become the GoW II `recomp.toml` stub
   list (fill the ~20 ambiguous ones by hand: _waitIpuIdle, setD3/D4_CHCR, scePad2GetSide, kCopy, sceDeci2*, ...).
4. **MMIO table**: regenerate with ps2_analyzer (addresses move) rather than port.

## Must be redone for GoW II
1. **Function map**: `tools/find_functions.py` → `port/functions.csv` (first run: 6436 starts from scratch, GoW1
   USA got 6287 from scratch / 6415 final). Then iterate on `[guest-branch:missing-target]` at run time.
2. **recomp.toml**: one ps2_analyzer run for the skeleton, then hand edits as in GoW1 (empty `patches.instructions`
   — the analyzer's "self-modifying code" NOP patches are wrong for a WAX `.data`; keep sin/fabs/floor/rand native).
3. **Game overrides** (GoW1 USA: `ext/PS2Recomp-kl/ps2xRuntime/src/runner/gow_overrides.cpp` ~2200 lines and
   `port/overrides-usa/gow_overrides.cpp` ~3200 lines, ~100 game addresses each): every address re-found. The 2004 boot / loader / heap / SMPD protocol knowledge is the guide, but
   addresses, offsets and struct layouts are new. Port the hooks one by one, only when the GoW II run needs them.
4. **SMPD.IRX streaming protocol**: check whether it is the same RPC protocol as GoW1's SMPD_IOP (raw sector reads
   of PVD / root dir / TOC / PAK) before reusing the native IOP streamer.
5. **VU1**: the translated VU1 programs (`tools/vu1/vu1n_gen.py`, `generar_vu1`) are generated from microcode
   images captured at run time (GoW1 `port/vu1_micro`). GoW II needs its own captures; most programs are expected to
   be identical (overlay names/sizes match), the rebuilt family will differ. The exact interpreter path works without
   them, so this is a performance step, not a blocker.
6. **Game-specific tooling**: TOC/WAD/level/warp/movie/text tools (`gow_*.py`, `levels.py`, `movies.py`) depend on
   GoW1 asset formats; GoW II's TOC format changed (913 records of 36 bytes + a copies table, docs/disc.md), so
   each tool needs adapting.
7. **IOP natives**: 989NOMID, LIBSD and SMPD differ from GoW1 (the other 8 IOP images are identical): regenerate
   `iopn_*` with `tools/iop/iopn_gen.py` and recheck the 989snd / SMPD protocols.
8. **Settings / languages / saves**: USA disc only so far (English); no European GoW II disc found on this PC.

## Order of work (phase 2 on)
1. Clone PS2Recomp-kl (branch `gow2`), build recompiler + analyzer only (cheap, Release).
2. ps2_analyzer → `port/recomp.toml`; replace its stub list with the signature map; function map from
   find_functions.py.
3. Recompile → `port/output/`, build the runner with no game overrides; boot from `disc/` and get to the first
   `missing-target` / IOP stall; fix generically in PS2Recomp, game hooks only in a GoW II overrides file.
4. First milestone: Sony logo / title screen (needs IOP modules + SMPD + GS). Then intro movie, first level.
5. VU1 captures + native VU1 programs, performance, then the Switch build (same order as GoW1: PC first).

Space: the full GoW1-style tree (ISO 8.5 GB + extracted disc 8.5 GB + PS2Recomp build ~10-15 GB + generated code)
needs ~35 GB on C:, well within the ~146 GB free.
