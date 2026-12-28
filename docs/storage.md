# Storage

The project folder `C:\Users\lovas\Claude\God Of War II` (SSD) holds what current work needs. Archive material
lives on the slow HDD under `D:\Claude Archive\GoW-Archive` (shared with GoW1, see the GoW1 repo's docs/storage.md):
GoW II's part is `gow2\port\` (repo paths under `port/` keep their relative path there, e.g. `port/gpu20/f1` →
`D:\Claude Archive\GoW-Archive\gow2\port\gpu20\f1`), the card images in `cards\gow2\`, the game data in
`gamedata\gow2\` (`iso\` = both ISOs + `files\SCUS_974.81`, `demo\` = the Colossus Battle demo, and the GoW II zips that have no loose ISO: Asia, Korea, Japan, the two demos; the
USA and Europe zips were deleted 2026-12-23, disk-d2),
WSL leftovers in `wsl\gow2\`. The archive root `README.md` lists the whole layout. Since 2026-11-21 (disk-d pass)
identical files in the archive are hard links of one copy. Paths written before that pass map as
`port\gow2\_cards\` -> `cards\gow2\`, `port\gow2\X` -> `gow2\port\X`, `gamedata\ref\gow2\` -> `gamedata\gow2\iso\`,
`gamedata\ref\gow2demo\` -> `gamedata\gow2\demo\`, `gamedata\gow2-regions\*.zip` and `gamedata\God of War II (USA).zip`
-> `gamedata\gow2\`.

Policy (user rule, same as GoW1): useless → delete; maybe needed, not urgent → the D: archive (keep the relative
path); game data and save / card data are never deleted, only moved; disc data and builds never go into git
(`.gitignore`). Agents clean their own run folders, bins and WSL copies when their branch is done (their handoff in
status.md lists them).

## PROTECTED: `D:\Claude Archive\GoW-Saves-Backup\` (since 2026-12-25)
Read-only copies of the users' real Switch saves (GoW 1 `switch/gow/users/*`, the old shared `switch/gow/play.mcd`,
GoW II `switch/gow2/users/*`) and of GoW 1's installed exefs / env.txt / lang (`gow1-installed\`). One folder per game
and per copy time (`<game>\<YYYY-MM-DD_HHMM>\`, each with manifest.txt: path, size, remote mtime, md5, downloaded
twice and compared). **No cleanup, archive move, dedup or prune script (prune_elf.sh included) may touch, move or
delete anything below it**; only the user decides. Made by agent sw-cpu2ab (port/cpu2ab/save_backup.py in the GoW II
repo, LIST / RETR only over FTP).

## Layout (after the gow2-tidy pass, 2026-11-21)
| Path | Size | In git | What |
|---|---|---|---|
| `disc/` | 8 GB | no | extracted USA disc + `.disc_layout` / `.disc_meta` (runtime data) |
| `disc_eu/` | 8 GB | no | extracted PAL disc: dubbed voices / movie sound for the language overlay (docs/lang-audio.md) |
| `iso/` | 0 | no | empty: both ISOs are in `D:\...\gamedata\ref\gow2\` (USA SHA1 in `port/iso_sha1.txt`); nothing reads them at run time |
| `docs/` | 2 MB | yes | this documentation; `docs/history/` = old handoffs and retired studies, moved unchanged |
| `tools/` | 1 MB | yes | build, Switch, VU1, texts, survey tools |
| `port/*.toml`, `functions.csv`, `sdk_map.csv`, `overrides/` | < 1 MB | yes | recompiler config, maps, game hooks |
| `port/output/` | ~100 MB | no | generated C++ (regenerate: status.md) |
| `port/iop_mods/` | 0.2 MB | no | **must keep**: GoW II IOP module dump (8 IRX + `modules.txt`, game data); `tools/iop/iopn_sync.sh` generates the iopn files from it in every Switch / PC build. Archived by mistake in the tidy pass, restored 2026-11-21 (sizes = modules.txt, generated files = the worktrees') |
| `port/vu1rec/` | 2.5 GB | no | VU1 recordings (replay harness inputs, game data) |
| `port/hw/` | 0.1 GB | scripts | console test fixtures: `con1/hw_test.mcd`, `con1/hw_mig.mcd`, `card_console.mcd` (read by the console scripts) |
| `port/<agent>/` | small | scripts | each agent's scripts (committed); run output is gitignored and removed when the agent is done |
| `port/gpu16` `gpu17` `gpu18` `gpu21` `gpu23` `gpu25` | ~1.3 GB | scripts | open GPU branches: bins / runs kept for the next agent (`port/gpu20`: scripts + the default's symbol map only) |
| `port/switch/out/update_gpu20m/` | 51 MB | no | the CURRENT_DEFAULT package (status.md line 4) |
| `port/switch/out/lang_eu3/` | 0.7 GB | no | the language overlay source (LANG_OVERLAY line in status.md) |
| `port/switch/out/God of War II*.nsp` | 8 GB | no | base NSP + control NSPs (install) |
| `port/switch/nsp/romfs/` | (8 GB) | no | hard links into `disc/` (no extra space) |
| `port/switch/saves_backup_g2/`, `port/texts/con*/user_saves_backup/` | small | no | user save backups: never delete |
| `ext/PS2Recomp/` | 6 GB | own repo | PS2Recomp clone (branches in status.md); `out/build` = the PC runner of `tools/run.sh`, `out/build-tools` = ps2_recomp / ps2_analyzer |
| `ext/PS2Recomp-<x>/` | 30 MB each + `out/` | worktrees | see below |

Worktrees kept (branch): `-switch` (gow2-switch, the default's source), `-gpu7` (gow2-gpu16), `-gpu17` (gow2-gpu17),
`-gpu20` (gow2-gpu25, WIP), `-iop` (gow2-iop; its `out/build` seeds every PC build), `-gstex` (gow2-hw; its runner is
`tools/texts/run_pc.sh`'s fallback), and the worktrees of branches not merged into gow2-switch (ee1, ee2, gpu, gpu12,
gpu4, gpu6, lang2, nat26, nat31, nat33, nat35, par1). Worktrees of merged branches were removed (`git worktree add
ext/PS2Recomp-<x> <branch>` recreates one; the branches stay).

WSL (`/root`, shared with GoW1; only GoW II's entries listed): `g2sw/` (Switch build inputs incl. `inputs-ee2`),
`src-gow2/` + `gow2-switch-build/` (base pair that `tools/switch/build_private.sh` bind-mounts over), `src-gpu20/` +
`gpu20-switch-build/` (gow2-gpu25's private copies: `BRANCH=gow2-gpu25 port/gpu20/build_sw.sh <name>`),
`src-mile/` + `mile-switch-build/` (the default's builder, `port/mile/build_sw.sh`; also used by gow2-meshcpu), `src-gpu13/` (gpu16 / gpu17 lineage; its build tree `gpu13-switch-build` was deleted 2026-11-28, both branches merged),
`src-gow2-iop/` + `gow2-iop-build/` (gow2-iop), `elf_update_gpu20m.elf` (the default's ELF, for symbolizing logs),
`nsp-tools/`, `gow2-nsp/`, small harness / recording dirs (`g2nat`, `g2fps`, `g2vu`, `g2vu_gen`, `g2pkd`, `g2rec`).
Deleting inside WSL frees space in its ext4 disk; `C:` only gets it back when the VHDX is compacted (needs
`wsl --shutdown`, i.e. with no agent running: ask the user): `port/hw/wsl_compact.ps1`, [wsl.md](wsl.md).

## gow2-tidy pass (2026-11-21): plan and what was done
Inventory before: repo 102 GB (iso 16, disc 8, disc_eu 8, ext 39, port 32 of which port/switch 20), WSL /root ~175 GB
used (GoW1 + GoW II), C: 106 GB free, D: 91 GB free.

| What | Action | Why |
|---|---|---|
| `iso/God of War II (USA).iso` | delete (C: copy) | identical copy (SHA1) already in `D:\...\gamedata\ref\gow2\` |
| `iso/... (Europe, Australia) ....iso` | move to `D:\...\gamedata\ref\gow2\` (SHA1 checked) | game data, only needed to re-extract `disc_eu/` |
| `ext/PS2Recomp-gpu20/out` (5.4 GB), `ext/PS2Recomp-gpu6/out` (4.2 GB) | delete | gpu25 handoff lists gpu20's PC build as pending cleanup; gpu6 (census) finished; rebuildable |
| 14 worktrees of merged branches (ee3, gpu11=gow2-gpu14, lang3, nat19=gow2-nat23, nat20, nat21, nat24, nat25, nat27, nat28, nat29, nat30, nat32, nat34) | `git worktree remove` (clean, merged) | branches kept, recreate with `git worktree add` |
| `port/switch/out/update_*` except update_gpu20m | delete; `update_iopn42c` (previous default) → archive | superseded packages; update_gpu20a = same md5 as update_gpu20m |
| `port/switch/out/lang_eu1`, `lang_nx`, `lang_nx_texts1`, `lang3_runs`, `update/` | archive | superseded overlays / scratch, small |
| `port/switch/logs/*` (non-script files) | archive | old console logs |
| `port/**` `.exe` copies (bin*/, b0-b10, bin_vu1, bin_play, skyz_pc_run) outside the open GPU dirs | delete | rebuildable |
| `port/**` card images (`.mcd`, `.ps2`) outside `port/hw`, `port/texts`, the open GPU dirs | one copy per md5 to `cards\gow2\<md5>.<ext>` + `index.txt` (original path → md5), then delete | card data is never lost; 776 files were 83 distinct images |
| `port/**` recordings / game-data copies / work sources (`.rec .vifr .wad .toc .bin .glsl .inc .cpp .h .csv .lst ...`) and loose files directly in `port/<agent>/` | move to the archive | maybe needed |
| `port/**` run output in agent subfolders (logs, shots, traces, dumps, `.out`), `syms_update_*.txt.gz` of deleted ELFs, `port/boot*.png` | delete | junk; results are in the docs |
| `port/gpu20/{c1,f1,f2,runs}` | archive | the full check of the default (evidence) |
| untracked agent scripts (`.sh .py .md .ps1 .toml` in `port/`) | commit in place | docs reference them by path (e.g. `port/hw/build_sw.sh`) |
| WSL `/root/elf_update_*.elf` except `elf_update_gpu20m.elf` | delete | ELFs of superseded packages |
| WSL private copies of finished agents: `src-ee3` + `ee3-switch-build`, `src-gpu2` + `gpu2-switch-build`, `src-gstx` + `gstx-switch-build`, `src-hw` + `hw-switch-build`, `src-clip` + `clip-switch-build`, `src-gow2-gpu4` + `gow2-gpu4-build` + `g2gpu4`, `ee2-out-plain` / `ee2-out-rl3`, `g2pk*` harness copies (not `g2pkd`) | delete | branches merged or superseded; recreate with `cp -a` from the base pair |
| `tools/switch/dk_shaders.py` (uncommitted) | committed (d2c6861) | gow2-gpu20's pulled-run stage, matches ext gow2-gpu20 17435db in gow2-switch 734b420 |

Result: repo 102 GB -> ~59 GB (iso 16 -> 0, port 32 -> 21, ext 39 -> 29); port run output: 10.4 GB deleted, 6.6 GB of card images (776 files) kept as 83 distinct images in the archive, 0.2 GB archived; WSL /root used 172 -> 105 GB (inside the VHDX: not yet returned to C:); C: free 106 -> 150 GB, D: free 91 -> 81 GB (PAL ISO 8 GB + 1.6 GB under port\gow2). Docs: status.md cut to the current state, handoffs in docs/history/.

Left in place (not GoW II's or unclear): WSL `/root` dumps / logs at top level (`x_*`, `y_*`, `aq_*`, `hb_*`, `vg_*`,
`vu1h`, `vu1pregen-*`, `nrs`, `vrec`, `piper-train`, `dips*`, `src-*` of GoW1, ...), referenced by GoW1 or by nobody;
handled by the disk-d pass below.

## disk-d pass (2026-11-21): WSL leftovers, D: archive layout
See the GoW1 repo's docs/storage.md "disk-d pass" for the full list. GoW II-relevant: `/root/vrec` (8 VU1 recordings
of 2026-11-09, named by no doc) is archived as `wsl\gow2\root-vrec-20261109.tar.gz` and deleted from WSL; `/root/vu1h`
(harness outputs of `tools/vu1/harness/build.sh`) keeps every entry from 2026-11 on, older (GoW1) entries were deleted.
Untouched: everything listed above as GoW II's, `/root/piper-train` and `/root/.cache/uv` (not GoW, the user's).

## wsl-trim pass (2026-11-30): C: was full (0.03 GB free)
The VHDX is sparse again (set by wsl_compact.ps1 after its compaction), so `fstrim -av` inside WSL returns freed
blocks to C: at once, no `wsl --shutdown` needed. ext4 used 81 -> 72 GB; VHDX allocated on C: 82.4 GB (logical size
100.6 GB); C: free 0.03 -> 8.9 GB (a download was filling C: at the same time). Deleted / moved:
- `/root/g2sw/stage.*` (15 dirs, 2.3 GB): mktemp leftovers of killed `tools/switch/build_switch.sh` runs (its trap
  removes them on a normal exit). Any left while no build runs can go.
- The in-tree link outputs `ps2xRuntime/ps2EntryRunner.elf` of `mile-`, `gpu20-`, `gow2-switch-`, `gow2-iop-build`
  (4.5 GB): every build script relinks and then copies it to `/root/elf_<name>.elf`; the kept ELFs are those.
- `/root/g2sw/inputs-{gpu2,iopn5,snd,snd2,nat18,nat19,nat23,nat24,nat25,nat27,nat28,nat29}` (2.2 GB, read only by
  finished agents' own build_sw.sh) -> `D:\Claude Archive\GoW-Archive\wsl\gow2\g2sw-inputs-old-20261130.tar.gz`
  (209 MB). Kept: `inputs`, `inputs-ee2`, `-hw`, `-iop`, `-iopn6` (tools/switch scripts) and `-nat26/30/31/33/34/35`
  (unmerged nat branches and their bases).
- apt cache, /tmp older than 2 days (nothing but the `*.onnx` voices was there), rotated /var/log files.
Kept unchanged: all six `/root/elf_update_*.elf` (comb3, sh24, sh20, gpu25b, mip2, ram2), the four build trees,
`vu1h` (5.2 GB, 2026-11 harness outputs), `g2rec`, `piper-train`.

## disk-c3 pass (2026-12-22, agent gow2-lock2): C: 64.7 -> 105.2 GB free
Live agents' trees left alone (gow2-comb4: ext `-gen`, port/comb4, the comb7 build in `/root/mile-switch-build`;
gow2-partgpu: ext `-pg`, port/partgpu; gow2-rz: port/c3, ext `-c3` / `-rz`, its WSL copies), the kept packages in
`port/switch/out` (comb3 = CURRENT_DEFAULT, sh24, sh20, gpu25b, comb5, comb7, c3c, rz1, pgc1, lang_eu3), port/fullcheck,
the disc images, the oracle / reference runners (`ext/PS2Recomp/out`, `-iop/out` seed, `-gstex/out` = run_pc.sh fallback,
`-gpu20/out` = open gow2-gpu25). Deleted / moved:
- ext worktree build output (34.7 GB, nothing newer than 2026-12-01 inside): `-part/out` (gow2-part, merged), `-wk/out`
  (gow2-wk, merged), `-gpu17/out` (gow2-gpuk, merged), `-part2/out` (gow2-part2, parked; sprites went in via gow2-spr),
  `-cmp/out` (gow2-ram 318391f, merged into gow2-comb4; PC copies in port/fullcheck). Worktrees and branches kept;
  each runner exe archived first as `D:\Claude Archive\GoW-Archive\gow2\ext-bins\PS2Recomp-<x>\ps2EntryRunner.exe`
  (+ README.txt = branch / head).
- port exe copies of finished agents (rebuildable, ~4.6 GB): `port/cmp3/bin1..bin14` (bin15 kept), `port/sh/bin`,
  `bin6`, `bin7`, `bin10`, `bin12` (bin13 kept), `port/pcsx2cmp/bin_{sh13,sh16,cmp3,cmp4,spra,c5,c5a,s3m,s3sprz,mcpu,
  mipmc}` (kept: `bin`, the live `bin_c4a`, `bin_c3a`, `bin_pgce`).
- tee shots (ppm, ~6.5 GB; results are in the docs): `port/gen/shots/*` older than 2026-12-01 (49 dirs; the 10 newer
  ones = live agents kept), every `.ppm` under `port/cmp` and `port/wk` (logs kept).
- WSL: nothing deleted. `prune_elf.sh` NOT run: with KEEP=4 it would delete kept ELFs (sh20 / sh24 / gpu25b / comb3);
  the nine `/root/elf_update_*.elf` are all kept or live (c3c, rz1 = gow2-rz; pgc1 = gow2-partgpu; comb5 / comb7 =
  gow2-comb4). `fstrim -v /` trimmed, but the VHDX stays 100 GB (ext4 95 GB used). Next candidates if C: runs low:
  `/root/gow2-iop-build` (7.9 GB, gow2-iop idle since 2026-11-17, rebuildable from src-gow2-iop), `ext/PS2Recomp-iop/
  out/build-noirx` (4.9 GB), `ext/PS2Recomp-gpu20/out` (4.5 GB) once gow2-gpu25 closes.

## gow2-comb9 (2026-12-23): default switch to update_comb8, tex / comb5 removed
- Deleted: `/root/src-tex` + `/root/tex-switch-build` (17 GB) and `port/switch/out/update_tex2` (gow2-tex: tie, its work
  stays on ext `gow2-tex` only; `/root/elf_update_tex2.elf` kept for now), `port/switch/out/update_comb5` +
  `/root/elf_update_comb5.elf`.
- Moved: `/root/src-comb8` + `/root/comb8-switch-build` -> `/root/src-comb9` + `/root/comb9-switch-build` (comb9's
  incremental Switch build, `port/comb9/build_bg.sh`). New: `ext/PS2Recomp-comb9/out/build` (7.3 GB, seeded from
  `-comb8/out/build`, PC exe `port/comb9/bin`).
- Packages in `port/switch/out`: update_comb8 = CURRENT_DEFAULT, update_comb3 (previous default, fallback), update_comb7
  (gow2-pgo2's m3 tie-break needs it), update_comb9 (candidate), plus the others listed in disk-c3.

## gow2-shuf (2026-12-23)
Deleted with the coordinator's approval (regenerable PC build outputs, no process using them): `ext/PS2Recomp-c3/out`
(~8 GB, gow2-c3 done) and `ext/PS2Recomp-gpu20/out` (~5 GB). Kept: `ext/PS2Recomp-gen/out` (seed source of other PC builds).
New: worktree `ext/PS2Recomp-shuf` (ext branch gow2-shuf), its `out/build` seeded from ext/PS2Recomp-comb9 (~8 GB; delete when
gow2-shuf is merged).
WSL: `/root/src-rz` + `/root/rz-switch-build` (gow2-rz done) renamed to `/root/src-shuf` + `/root/shuf-switch-build` (coordinator-approved), gow2-shuf's Switch build pair.
Cleaned at the end (gow2-shuf stopped, no gain): `/root/src-shuf`, `/root/shuf-switch-build` (16 GB), `/root/elf_update_shuf1.elf`,
`ext/PS2Recomp-shuf/out` (17 GB), `port/switch/out/update_shuf1`, the runner copies `port/shuf/bin`, `port/pcsx2cmp/bin_shuf`,
`port/fullcheck/bin_shuf`. Kept: the worktree sources `ext/PS2Recomp-shuf` (176 MB, branch gow2-shuf) and the small run logs.

## disk-c4 pass (2026-12-23): C: 39 -> 167 GB free
Checked first: running processes (Windows + WSL), mtimes, script / doc references; live agents' trees left alone (gow2-snd,
gow2-pgo2, gow2-shuf incl. `/root/src-shuf` + `shuf-switch-build`, gow2-vifnat, gow2-pcq3 incl. `ext/PS2Recomp-comb8/out`
(its `build_noirx` was rebuilt today), `-comb9/out`, `-gen/out`, `-ppart/out`, `-snd/out`, port/comb4/runs (the shared PC run
folder, written today), port/fullcheck, the GoW1 `-g1pb` worktree). Deleted / moved:
- WSL (ext4 used 152 -> 90 GB; the VHDX is sparse, `fstrim -v /` returned the blocks to C: at once, no compaction needed):
  `/root/src-mile` + `mile-switch-build` (17 GB, comb4 / comb7 line, superseded as the seed base by `src-comb9` +
  `comb9-switch-build`; the old build_bg.sh / seed.sh scripts that `cp -a` from mile need that base now),
  `/root/src-gpu20` + `gpu20-switch-build` (15.5 GB, last used 2026-11-21; status.md's "Console default: build" recipe still
  names them: recreate with `cp -a` of the comb9 pair), `/root/gow2-iop-build` (8 GB, gow2-iop idle since 2026-11-17,
  rebuildable from `src-gow2-iop`), `/root/src-gpu13` (0.2 GB, gpu16 / gpu17 merged), and the ELFs of superseded packages
  `elf_update_{tex2,rz4,rz5,c3c,pgc1,gpu25b,sh20,sh24,ppart2,pgouse}.elf` (10 x 1.1 GB; their small packages stay in
  port/switch/out). Kept ELFs: comb3, comb7, comb8, comb9, iopnat3, pgow1, snd1, g1pb1, g1base.
- `ext/PS2Recomp-iop/out/build-noirx` (4.7 GB, 2026-11-16, aggressive-log build, no script uses it); its runner exe archived as
  `D:\Claude Archive\GoW-Archive\gow2\ext-bins\PS2Recomp-iop-build-noirx\` (+ README.txt). `-iop/out/build` (seed) kept.
- `port/pcsx2cmp/runs`: the 120 run folders from before 2026-12-01 (4.4 GB). The five that docs name (`afa1`, `D_Pega50`,
  `mcen_m`, `spr_m1`, `ZR_Pega50`, 1.8 GB) moved whole to `D:\...\gow2\port\pcsx2cmp\runs\`; from the other 115 the card
  images went to `cards\gow2\<md5>.<ext>` (+ `index.txt` lines), `.p2s` / `.gs` / `.bin` dumps to the same relative path in
  the archive, the rest (png / bmp / ppm / pgm / txt shots and logs, ~2.4 GB) deleted.
- Windows TEMP: 2.4 GB, all recent (claude, RdClient traces): nothing deleted.
The WSL listing in "Layout" above is out of date for the pairs removed here.
Largest left: `port/switch/out` 9.7 GB (base NSP 8 GB + kept packages + lang_eu3), `ext/PS2Recomp-comb8/out` 12 GB and the
other live `out/` trees (~8 GB each), WSL build pairs of live agents (pgo, shuf, comb9, snd: ~16 GB each), `/root/vu1h`
(5.2 GB, harness outputs, gow2-vifnat builds into it), `/root/jarvis-piper` (11 GB, not GoW).

## disk-d1 pass (2026-12-23): finished agents' run material to D:, D: archive review
C: free 164 -> 171 GB, D: free 78 -> 71 GB (other agents were building / running at the same time, so the C: figure is
noisy; 10.5 GB left C:). Checked first: running processes (gow2-pgo2's console m3 on update_pgow1, the GoW1 g1pb MSVC
build), mtimes (nothing moved was written in the last 6 hours), script references (no live script names a moved exe:
port/comb4/checks.sh uses `port/pcsx2cmp/bin_c4`, port/mile/checks.sh `port/gen/bin`, both kept).
- **Moved to D:** (17,319 files, untracked only, same relative path under `D:\Claude Archive\GoW-Archive\gow2\port\`,
  size-checked, md5-checked for files > 20 MB; git-tracked files and untracked `.sh .py .ps1 .md .toml` left in place):
  every untracked file of the finished agents' folders `port/{cmp, cmp2, cmp3, cmp5, sh, sh6, sh7, sh8, sh9, sh10, sh11,
  sh14, sh16, sh17, sh18, sh23, sh24, mipmesh, spr, spr2, spr3, gpu16, gpu17, gpu21, gpu25, comb, wk, meshcpu, part, part2,
  glow, af, fam, ram}` (Nov.) and of the December agents that are done: `port/c3` (gow2-c3), `port/rz` (gow2-rz),
  `port/iopnat` (gow2-iopnat, merged into comb8), `port/tex` (gow2-tex, tie), `port/partgpu`. Also the PC exes
  `port/pcsx2cmp/bin_c3a`, `bin_pgce` (kept: `bin`, `bin_c4`, `bin_c4a`, `bin_c4c8`, `bin_c4c9`), the tee shots
  `port/gen/shots/tee_{c4a3,c4a6,c3a3,c3a6,c4f3,c4f6,pgce3,pgce6}` (2026-12-22; the 12-23 ones kept), and the superseded
  Switch packages `port/switch/out/update_{c3c, gpu25b, pgc1, pgouse, ppart2, rz4, rz5, sh20, sh24}` (their ELFs went in
  disk-c4) -> `gow2\port\switch\out\`. So a doc path like `port/comb/d1_montage.jpg` or `port/sh24/crop_text*.png` is now
  `D:\Claude Archive\GoW-Archive\gow2\port\comb\d1_montage.jpg` etc. The 409 card images among them went to
  `cards\gow2\<md5>.<ext>` (31 distinct images; `index.txt` lines appended, original path -> md5).
- Kept on C: the packages update_comb8 (CURRENT_DEFAULT), comb3, comb7, comb9, pgow1, snd1, iopnat3, shuf1, the base /
  control NSPs, lang_eu3; port/{comb4, comb8, comb9, pgo, wprof, shuf, snd, iopnat3, ppart, pcq3, fullcheck, mile, gen
  (bin = seed / checks), hw, texts, vu1rec, vu1vis, opt, lang3, output}; every ext `out/` (all live or oracle / seed:
  -shuf 16 GB, -comb8 12, -snd 8, -comb9 8, -ppart 7.4, -gen 6.8, main 5.8, -iop 3.6, -gstex 3.6).
- GoW1 repo: nothing moved. `iso-usa/` (8 GB) is read by tools/zones.py and perf_run.sh (g1pb is live), `dist/` and
  `port/switch/nsp/romfs` are hard-link views of `disc-usa/`, `port/switch/sweep` is mostly git-tracked, the four
  packages in `port/switch/nsp/out` are small (dips40s = GoW1 default, g1pb1 / g1base live).
- **D: review** (`D:\Claude Archive\GoW-Archive`, files > 30 MB; game data 133 GB, gow1 work 19 GB, gow2 work 5 GB, wsl
  tars 2 GB; `D:\wsl-backup\ubuntu-20261023.tar` 9.2 GB). Done: `gow2\port\part2\bin\ps2EntryRunner.exe` was a byte copy
  (md5 035e52b1) of `gow2\ext-bins\PS2Recomp-part2\ps2EntryRunner.exe`: now a hard link of it (-152 MB). The other
  same-size exe groups differ (md5). Listed, left (might be useful, or not clearly reproducible):
  | What | Size | Why it could go | Why left |
  |---|---|---|---|
  | `gow1\port\switch\nsp\...\base_20261018_v0.nsp` | 8.2 GB | GoW1's first base NSP, superseded | install image; not reproducible without the build of that day |
  | `gow1\port\natiop2..9\*` (gate runs, `zone_slot*/mix.raw` audio captures) | ~5 GB | GoW1 native-IOP gates of 2026-10-24/26, finished | gate evidence; GoW1 paused, its docs cite natiop runs |
  | `gow1\natvu1-2026-10-24\`, `natvu1-2026-10-25\` (`nat-vu1k/q/rec` VU1 recordings) | 2.7 GB | old VU1 recordings | recordings are game data for replays |
  | `gow2\ext-bins\*` runner exes | 0.9 GB | rebuildable from their branches | the cheapest way to rerun an old branch |
  | `gow2\port\switch\out\update_*` (old packages) | 0.6 GB | superseded | small; console A/B against old builds |
  | `D:\wsl-backup\ubuntu-20261023.tar` | 9.2 GB | old (2026-10-23) | the only distro backup (= the newest) |
  Not GoW, not touched: `D:\Claude Archive\gta6`, `D:\Games`, `D:\3uTools9`.

## disk-list phase 1 (2026-12-23): C: / D: part of docs/cleanup-list-2026-12-23.md (manager-approved)
Re-checked first (grep of port/comb10, port/trim, port/fullcheck, port/pcq3, port/snd, port/comb9, tools): no live, queued or
suspended script uses what was deleted; the comb10 MSVC build was running meanwhile. Measured free space: C: 207.5 -> 222.5 GB
(+15.0, noisy: the comb10 build writes at the same time), D: 72.3 -> 73.0 GB (+0.76), WSL untouched (off; phase 2 waits for
the coordinator's go). Deleted:
- `ext/PS2Recomp-gen/out` (seed of the comb4 / comb8 line; only port/comb4, port/gen and port/comb8 seed / pcbuild scripts name
  it, all done), `ext/PS2Recomp-comb8/out/build_noirx` (exe copy in port/comb8/bin_noirx; `out/build` kept for the suspended
  fullcheck).
- Tee shots of finished checks: `port/gen/shots/{shuf_tee, shuf_tee1, tee_c4c83, tee_c4c86, tee_c4c93, tee_c4c96, tee_c4pp3,
  tee_c4pp6, tee_pq2a, tee_pq2b}` and every `port/pcsx2cmp/shots/tee_mc_bin_*` (menucheck.sh output; `af/`, `more/`, the png
  and scores.md kept).
- Exe copies: `port/pcsx2cmp/bin_c4a`, `bin_c4c8`, `bin_c4c9` (kept: `bin`), `port/ppart/bin`, `port/iopnat3/bin` (both in
  comb10; rebuild with their seed.sh + pcbuild.sh after `git worktree add`).
- Worktrees (`git worktree remove`, no --force, all clean, branches kept): `ext/PS2Recomp-{c3, rz, tex, part, wk, iopnat,
  iopnat3, vu1vis, pgo, ppart, pg, af}`. Not removed: `-shuf` (1 uncommitted change), `-cmp` (port/fullcheck/pcbuild.sh's
  default WT).
- D: `gow2\ext-bins\PS2Recomp-{cmp, gpu17, iop-build-noirx, part, wk}` (runner exes of merged branches; `-part2` kept).
Then, after comb10 passed its PC checks (coordinator's go): `ext/PS2Recomp-comb9/out` deleted (no build running; only
port/comb10/seed.sh and the stopped port/shuf/seed.sh seed from it), C: 214.7 -> 222.6 GB free (+7.9). `port/comb9/bin` kept.

## disk-list phase 2 (2026-12-23, coordinator's go): WSL part of docs/cleanup-list-2026-12-23.md
Re-checked first: no build running in WSL, `/root/src-gow2` / `gow2-switch-build` not mounted. Kept as told: `/root/jarvis-*`,
`.cache`, `trim-ov`, the comb9 / pgo pairs, `pgo-data`, `pgo-data-c7`, ELFs of update_comb8 / comb10 / comb10a / comb10gen /
trim1, g1pb1, g1base. WSL ext4 used 104.0 -> 87.9 GB (-16.1 GB; the VHDX is sparse).
- Deleted: `/root/elf_update_{comb3,comb7,pgow1,comb9,iopnat3,snd1}.elf`; the 165 top-level files > 20 MB in `/root/vu1h`
  (harness binaries; `tools/vu1/harness/build.sh` / `tools/vu1/pkt/build.sh` rebuild them; logs / txt kept); the CONTENTS of
  `/root/src-gow2` and `/root/gow2-switch-build` (the empty dirs stay: they are the bind-mount targets of
  tools/switch/build_private.sh, and comb10's PGO .gcda names carry that path; a build without BASE_SRC / BASE_BUILD copies
  needs `cp -a` of the comb9 pair first); `/root/src-gow2-iop` (tools/switch/build_iop_sw.sh needs it re-created);
  `/root/g2sw/stage.nLJzhO`.
- Moved (copy, md5 checked, then deleted): `port/switch/out/update_{comb3,comb7,comb9,iopnat3,pgow1,snd1}` ->
  `D:\Claude Archive\GoW-Archive\gow2\port\switch\out\` (per-file md5 equal); `/root/g2sw/inputs-nat{26,30,31,33,34,35}` ->
  `wsl\gow2\g2sw-inputs-nat-20261223.tar.gz` (107 MB, md5 5764a2c5..., `tar -d` against the originals clean) and `/root/g2rec`
  -> `wsl\gow2\root-g2rec-20261109.tar.gz` (153 MB, md5 ebbd1976..., `tar -d` clean).
- Second go (coordinator, after comb10 shipped): deleted `/root/src-pgo` + `/root/pgo-switch-build` (comb10 and trim build
  on overlays over the comb9 pair), `/root/pgo-data-c7` (comb7 profile), `/root/elf_update_comb10gen.elf`, `/root/comb10g-ov` +
  its empty mount points `/root/src-comb10g`, `/root/comb10g-switch-build` (gow2-comb10 handoff's leftover list); no mount or
  process used them. Kept: `/root/pgo-data` (comb10's profile), `comb10-ov`, `trim-ov`, the comb9 pair, the empty
  `src-gow2` / `gow2-switch-build` mount points, ELFs comb8 / comb10 / comb10a / trim1 / g1pb1 / g1base. WSL ext4 used
  87.9 -> 68.9 GB (-19.1 GB); `fstrim -v /` run after.
- Moved to D: (per-file copy, md5 + size checked, then deleted; script in the agent's scratchpad): the 1457 untracked
  non-script files of `port/mile` and `port/pgo` (0.74 GB: run folders, console save stores, logs) -> same relative path
  under `D:\Claude Archive\GoW-Archive\gow2\port\`; GoW1 `port/switch/nsp/out/update_dips40`, `update_dips41` (0.06 GB)
  -> `gow1\port\switch\nsp\out\`. 0 mismatches. Tracked files and `.sh .py .ps1 .md .toml` stay.
Phase 2 total: WSL -35.2 GB (104.0 -> 68.9 GB used).
C: free 214.0 -> 237.0 GB over the whole phase (+23.0, noisy: other agents write to C:), D: free 73.0 -> 71.7 GB (-1.3).

## disk-list phase 3 (2026-12-23, manager-approved for the user, coordinator's start)
Checked first per item: branch exists, `git status` clean (gow2-comb8, gow2-iop, gow2-hw, GoW1 gow-usa-kl), no runner / compiler
process running, no live script reads it (tools/texts/run_pc.sh, port/comb10, port/trim, port/trim2, port/fc10: fc10 copies its
runner from port/comb10/bin). Measured C: free 236.9 -> 254.8 GB (+18.0), D: 71.7 -> 68.4 GB (-3.4, the kl move).
- Deleted: `ext/PS2Recomp-comb8/out/build` (7.4 GB; the fullcheck / pcq exes are copies in port/fullcheck and port/comb8/bin),
  `ext/PS2Recomp-iop/out` (3.6 GB; only comments still name it as a seed), `ext/PS2Recomp-gstex/out` (3.6 GB) after pointing
  `tools/texts/run_pc.sh`'s fallback runner at `port/comb10/bin/ps2EntryRunner.exe` (has the GOW_AUDIO_OUT mute it checks).
  The status.md note "every PC build is seeded from ext/PS2Recomp-iop/out/build" is history now: PC builds seed from the
  previous comb worktree (port/<agent>/seed.sh).
- GoW1 `ext/PS2Recomp-kl/out/build-pc` (3.4 GB, 2120 files) -> `D:\Claude Archive\GoW-Archive\gow1\ext\PS2Recomp-kl\out\build-pc`
  (per-file copy, md5 + size checked, then deleted; GoW1's docs/storage.md has the line). Its runner is also in
  `God Of War/port/g1pb/bin_kl` (port/g1pb/pcrun_kl.sh copies from build-pc: copy it back from D: if that is rerun).
Untouched: the rest of the Dubbio list, update_comb8, everything else on D:.

## disk-d2 pass (2026-12-23): D: archive duplicates and old GoW1 material (user-approved via the PC manager)
D: free 71.7 -> 147.8 GB (+76.1 GB). Low CPU / background I/O priority, one sequential read at a time (a gow2-trim2 PC build
ran meanwhile); before each delete a process command-line check and a rename lock test. Scripts in the agent's scratchpad
(`d2tool.py`: zip central directory, CRC32 / md5, ISO9660 table compare; layer 1 through `tools/iso_extract.py` of the GoW1
repo). Deleted, all in `D:\Claude Archive\GoW-Archive`:
- Zips whose one ISO has the CRC32 + size of the loose ISO: `gamedata\gow2\God of War II (USA).zip` (e271930d, loose ISO md5
  46fa5dfa...), `God of War II (Europe Australia) (EnFrDeEsItRu).zip` (e685fce4, md5 0cb4033a...), `gamedata\gow1\God of War
  (Asia).zip` (535a8dbb), `(Japan).zip` (deb57fa0), `- Yeonghonui Banyeokja (Korea).zip` (80b78078). 36.5 GB.
- `gamedata\gow1\disc-asia\`, `disc-jpn\`, `disc-kor\` (~25.7 GB): all 16 files of each (PART2.PAK through the layer-1
  descriptor) size + md5 equal to the ISO, `.disc_layout` / `.disc_meta` regenerated byte-equal.
- `gow1\port\natiop`, `natiop2..9` (11.6 GB of GoW1 IOP gate output, no script reads them, results in GoW1 sound.md /
  memory-card.md) and the 42 `.vifrec` files of `gow1\natvu1-2026-10-24\` / `-25\` (2.8 GB) that are md5-equal to
  recordings in `wsl\gow1\root-gow1-recs-20261121.tar.gz`.
- 12 archived GoW1 worktrees `gow1\ext\PS2Recomp-kl-*` whose tracked files equal their `agent/*` branch tip and that have no
  untracked non-ignored file (natspd, natvu1d/e/f/h/i/k/m/q, swpresent, swstall, swvu1; ~1.2 GB).
Kept: all ISOs; the GoW II Asia / Korea / Japan / demo zips and the GoW1 prototype .7z (no loose ISO); GoW1
`base_20261018_v0.nsp` (the installed title's program + REUSE_NSP, manager decision); `natiop-20261024\` (57 MB oracle trace
GoW1 memory-card.md cites); the natvu1 scripts / logs and 34 small dumps not in the tar; 19 archived worktrees with
uncommitted edits (16 change only the generated-looking `register_functions.cpp`, natiop-pc / natpc / swee real source
edits); `wsl-backup`, `cards\`, `gow1\ext\PS2Recomp-kl\out\build-pc` (phase 3). Details: GoW1 docs/storage.md "disk-d2 pass".

## gow2-disk (2026-12-24 ~09:15)
- Deleted: `port/eenat/cap/c0.bin`, `c0menu.bin`, `c1.bin` (441 MB; cap.md marks them superseded by c0b / c1b; no
  running process (capture batch c17..c25 writes c2x.bin only) or script reads them; `port/eenat/c0.sh` / capn.sh
  recreate them). C: free 213 GB before and after (rounded; the running capture batch writes new cap files meanwhile).
- Kept (checked, NOT deleted): WSL `/root/comb9-switch-build` (16 GB). It is only regenerable build output (ninja / CMake
  dir of source `/root/src-comb9`: .o, unity .cxx, pch, libps2_runtime.a, ps2EntryRunner.elf / .nro; no hand-written
  source), no process or cwd uses it, and the package is on `D:\Claude Archive\GoW-Archive\gow2\port\switch\out\update_comb9`;
  but it is the read-only overlay lower layer of `/root/comb10-ov` (the default comb10's incremental build,
  port/comb10/build_bg.sh), `gsl1-ov` (port/gsl1/build_sw.sh), trim (port/trim/build_bg.sh) and the `cp -a` seed of
  port/snd / port/iopnat3 builds: deleting it breaks those upper layers. Drop it only together with them (or after
  comb10's tree is flattened into a new base).
- Reported only: `ext/PS2Recomp-snd` (7.9 GB `out/` + 173 MB tree): branch gow2-snd (8a2d5ea), clean, no commit missing
  from other branches (contained in gow2-comb10 / trim / switch / gsw/lot1), merged into the default comb10; PC exe copied
  to port/snd/bin; only port/snd/{seed,pcbuild,pcq}.sh name it; no process uses it. `out/` is safe to drop (regenerable
  via port/snd/seed.sh + pcbuild.sh); the worktree itself can go with `git worktree remove` (branch stays).
- PS2Recomp-snd worktree removal (approved by the PC manager) STOPPED at step 1: `git status --porcelain --ignored` lists
  7051 ignored paths outside `out/` (6588 in ps2xRuntime/src/runner = generated recompiler output, 452 in
  ps2xRuntime/src/lib/gs/gpu/dk_work, 9 in ps2xIOP/src/native = iopn_sync.sh copies, 2 in ps2xRuntime/include). Most
  likely all regenerable, but nothing removed; needs a decision on these before `git worktree remove`.
- PS2Recomp-snd worktree REMOVED after the check (coordinator / PC manager): the 7051 ignored paths were all generated:
  `ps2xRuntime/src/runner` (.gitignore:21; recompiler output + gow2_overrides.cpp = port/overrides copy by pcbuild.sh;
  all 6588 md5-equal to ext/PS2Recomp-comb10's, which is a superset), `dk_work/*.dksh.log` (.gitignore:11 `*.log`,
  shader-compiler logs), `ps2xIOP/src/native/iopn_*.cpp` (native/.gitignore:1, tools/iop/iopn_sync.sh copies; md5-equal
  to comb10), `ps2xRuntime/include/ps2_recompiled_{functions,stubs}.h` (.gitignore:16-17; md5-equal to comb10). Deleted
  out/ + those files, then `git worktree remove` without --force (left the empty dir, removed with rmdir). Branch gow2-snd
  (8a2d5ea) kept; recreate with `git -C ext/PS2Recomp worktree add ../PS2Recomp-snd gow2-snd` (note at the top of
  port/snd/seed.sh). C: free 228.3 -> 236.8 GB (+8.5 GB).

(Same section as in the GoW1 repo's docs/storage.md; paths "GoW II ..." are in this repo.)
## disk-c audit 2026-12-25 (read-only, PROPOSAL ONLY: nothing deleted or moved)
Why: C: free ~220 GB (PC manager, 24/12) -> 173-176 GB (25/12 07:xx). Measured during the running cpu2 GEN build
(`/root/src-cpu2g` + `cpu2g-switch-build` over `irxfix-ov` + the comb9 pair, inputs `g2sw/inputs-ee2`) with `du -sh` on named
folders at nice 19, `wsl df -h /`, and the VHDX allocated size via `GetCompressedFileSizeW`; the GoW1 repo and every path
below untouched. Growth found in the GoW folders since 24/12 ~09:15 (after the gow2-disk pass, GoW II docs/storage.md):

| Where | Growth | What |
|---|---|---|
| GoW II `ext/PS2Recomp-pwr/out/build` (created 24/12 18:37) | 7.4 GB | MSVC PC build of update_pwr1 |
| GoW II `ext/PS2Recomp-cpu2/out/build` (25/12 04:07) | 7.4 GB | MSVC PC build of the cpu2 line |
| GoW II `port/*` (files written since 24/12 09:15) | 4.8 GB | eenat captures, fc10 / fullcheck runs + cards, bins, tee shots |
| WSL VHDX allocated on C: | +3.2 GB | 97.7 GB (24/12, manager's dischi.md) -> 100.9 GB; ext4 used 70 -> 77 GB of 196 |
| GoW II other worktrees, `C:\Users\lovas\Claude\gow2-wt` | ~0.7 GB | small edits / build logs |
| (`ext/PS2Recomp-lot1/out/build`, 24/12 04:00) | (7.2 GB) | counts only if the "~220" figure predates 04:00 |

GoW share of the ~47 GB: **~23.5 GB** (up to ~30.7 with lot1). The GoW1 repo did not change since 23/12. The other ~17-24 GB
are outside the GoW folders (Windows `%TEMP%` and other projects not measured: a full scan was stopped to spare the build).
The VHDX holds ~24 GB of blocks freed inside ext4 but not returned (100.9 allocated vs 77 used); they come back only with
`wsl --shutdown` / compaction after the build chain ends (manager: up to ~28 GB, not urgent). Deletions inside WSL may likewise
not show on C: until then.

Candidates (sizes measured 25/12):

| Path | Size | Content / regenerable | Pending work | Class |
|---|---|---|---|---|
| GoW II `ext/PS2Recomp-lot1/out/build` | 7.2 GB | PC build of gsw/lot1 (branch clean, kept); exe copy in `port/gsl1/bin`; rebuild `port/gsl1/pcbuild.sh` (seeds from comb10) | lot 1 closed, not merged (gs-worker-lots.md) | **delete-safe** |
| GoW II `ext/PS2Recomp-pwr/out/build` | 7.4 GB | PC build of gow2-pwr (clean); exe in `port/pwr/bin`; tee_pwr1 121 shots nonzero 0; rebuild `port/pwr/seed.sh` + `pcbuild.sh` | none on PC; a pwr code fix would rebuild from seed | **delete-safe** |
| WSL `/root/cpu1-ov` + `/root/elf_update_cpu1.elf` | 1.2 + 0.8 GB | overlay upper of update_cpu1 (lower comb10-ov) + its ELF; package `port/switch/out/update_cpu1` stays | GOW_GS_DRAWCACHE is inside gow2-cpu2; cpu1 never run alone | **delete-safe** |
| WSL `/root/gsl1-ov` | 1.2 GB | overlay upper of update_gl1a (lot 1); `port/gsl1/build_sw.sh` recreates it | lot 1 closed | **delete-safe** |
| WSL `/tmp/eperf_dbg.log`, `/tmp/ccd1i7rO.s` | 1.26 + 0.24 GB | debug log of 24/12 10:52; gcc temp left by an interrupted build (24/12 13:06) | none | **delete-safe** |
| GoW II `port/switch/out/God of War II.nsp` | 8.1 GB | base NSP (11-09), installed title; `REUSE_NSP` input of control-only packages (switch.md); rebuild `port/switch/nsp/build_nsp.sh <prod.keys>` | only a new icon / name or reinstall | **move to D** (`gow2\port\switch\out\`) |
| GoW II `port/vu1rec` | 2.3 GB | VU1 recordings (11-11) | kept 23/12 with the suspended comb8 fullcheck | **move to D** if that fullcheck stays suspended |
| GoW II `port/comb4/runs` | 1.7 GB | comb4 run output (22/12) | same as above | **move to D** (same condition) |
| GoW II `port/fullcheck/bin_{c3,fix,fix3,fx,rc2,snd,comb8n}` | ~1.05 GB | runner exe copies of finished / merged lines (151 MB each) | `bin_comb8`, `bin_comb9`, `bin_eenat` stay (fullcheck / fc10) | **move to D** |
| WSL `/root/{een2,pwr,stg1}-ov` + their ELFs | 1.8+1.0, 1.2+0.8, 1.2+0.8 GB | overlay uppers (lower comb10-ov or comb9) + ELFs of update_een2 / pwr1 / stg1; packages stay | measurement lines (sw-clk3 stg1, pwr items #0/#1, een2 holds in fc10) | keep until the coordinator closes them, then delete (6.8 GB) |
| GoW II `port/eenat/cap` | 6.8 GB | EE-native capture files c10..c26 (cap.md; superseded ones already deleted) | EE native rewrite (active) | keep |
| GoW II `ext/PS2Recomp-comb10/out/build` | 7.4 GB | PC build of the rollback line | seed of `port/cpu2/seed.sh`, eenat, cpu1 | keep |
| GoW II `ext/PS2Recomp-cpu2/out/build`, WSL `cpu2g-ov`, `irxfix-ov`, `comb10-ov`, `comb9-switch-build` (16 GB), `src-comb9`, `g2sw/inputs-ee2`, ELFs irxfix / cpu2gen | - | running cpu2 GEN build and its lower layers / inputs; comb10 rollback base | cpu2 PGO chain | keep |
| Packages `port/switch/out/update_*` (38-42 MB each), `lang_eu3` | 0.4 + 0.66 GB | small | irxfix, comb10, cpu2* named keep | keep |
| GoW II `disc/`, `disc_eu/`; `port/switch/nsp/romfs` | 8.0 + 7.9 GB; 0 extra | game data; romfs files are hard links of `disc/` (link count 3) | builds | keep (game data: move only) |
| WSL `/root/.cache` | 7.8 GB | the user's (uv / piper) | - | keep |
| GoW1 `ext/PS2Recomp-g1pb/out`, `port/switch/nsp/out` | 3.8, 1.3 GB | g1pb PC build (23/12), GoW1 packages | GoW1 port-back later | keep |

Totals: **delete-safe 19.3 GB** (14.6 on NTFS, 4.7 inside WSL), **move to D 13.2 GB** (D: has ~133 GB free), later
6.8 GB more once the een2 / pwr / stg1 lines close. Not counted: the ~24 GB of untrimmed VHDX blocks (shutdown / compaction).

### Step 1 done (2026-12-25, manager-approved): the two PC build trees deleted
Deleted `ext/PS2Recomp-lot1/out/build` and `ext/PS2Recomp-pwr/out/build` (GoW II repo; the empty `out/` dirs stay).
Checked right before: (a) exe copies present, PE32+ x64 headers valid (MZ / PE, machine 0x8664), md5 equal to the tree's
`out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe`: `port/gsl1/bin` a89190b540c99746163c9703beff6948 (= its
`bin.md5`), `port/pwr/bin` d2cbb06217c26fcef2947eafef660437 (no recorded md5 file); no launch needed. (b) worktrees clean
(no tracked change, no untracked non-ignored file): `gsw/lot1` cbc6d54, `gow2-pwr` ad96bcc; branches kept. (c) no Windows
process (command line / exe path) and no WSL process or cwd uses them, rename lock test passed on both; only
`port/gsl1/pcbuild.sh`, `port/pwr/seed.sh` + `pcbuild.sh` name them (rebuild: rerun those). The WSL cpu2 GEN build was not
touched. C: free (df, GiB) 177.3 -> 191.7 (+14.4). Still open: the WSL leftovers and the D: moves (after the GEN build).

### Step 2 done (2026-12-25, after the cpu2 GEN + USE builds; manager-approved)
No build running (no WSL compiler, no overlay mounted under /root); before each delete no Windows process command line and
no WSL process cwd / fd named the path.
- **Deleted in WSL** (explicit paths, not via prune_elf): `/root/cpu1-ov` (1.2 GB), `/root/gsl1-ov` (1.2 GB),
  `/root/cpu2g-ov` (1.4 GB, the GEN overlay; `cpu2-ov` = USE is not layered on it), `/root/elf_update_cpu1.elf` (0.77 GB),
  `/root/elf_update_cpu2gen.elf` (0.77 GB), `/tmp/eperf_dbg.log` (1.2 GB), `/tmp/ccd1i7rO.s` (0.23 GB), plus the empty
  mount points `src-{cpu1,gsl1,cpu2g}` / `{cpu1,gsl1,cpu2g}-switch-build` (the build scripts `mkdir -p` them). Kept:
  `cpu2-ov`, `pgo-data`, `pgo-data-cpu2`, `elf_update_cpu2.elf`, `elf_update_irxfix.elf`, comb10-ov, irxfix-ov, the comb9
  pair, een2 / pwr / stg1 overlays + ELFs. WSL ext4 used 79 -> 72 GB.
- **Deleted on C:** GoW II `port/switch/out/update_cpu2gen` (40 MB, the GEN package; session done, profile merged into
  `/root/pgo-data-cpu2`).
- **Moved to `D:\Claude Archive\GoW-Archive\gow2\`** (same relative path; one at a time: `cp -a`, md5 of every file equal,
  then the original deleted; 0 mismatches in all):
  - `port/switch/out/God of War II.nsp` (8.1 GB, 1 file, 8 599 198 936 bytes): the base NSP. `REUSE_NSP` for a control-only
    package now points there (docs/switch.md, comment in `port/switch/nsp/build_nsp.sh`; its default OUT still writes a new
    build to port/switch/out).
  - `port/vu1rec`: the 13 recordings only (`*.rec`, `*.vifr`, `par_f1.mask`; 2.4 GB). `skip.pnach` (read by
    tools/texts/run_pc.sh, tools/gs/gstex_runs.sh, port/bin_vu1/sw2/run.sh), `par_f1.info` and the small scripts stay in
    port/vu1rec. `REC=` / `D=` in tools/vu1/harness/{gpos_run,natcheck,natkind}.sh and tools/vu1/pkt/{checkall,deps,paths,
    reccheck}.sh now point at `/mnt/d/Claude Archive/GoW-Archive/gow2/port/vu1rec`; `REC_SRC` in port/pgo/con3.sh and the
    comment in port/comb10/console_hw_c10.sh likewise.
  - `port/comb4/runs` (1.7 GB, 816 files). No script reads old runs (the comb4 / comb8 / comb10 checkers read the runs
    they write themselves, on C:).
  - `port/fullcheck/bin_{c3,fix,fix3,fx,rc2,snd,comb8n}` (1.05 GB, one exe each). Readers repointed to the D: copies:
    port/comb4/{fixchk,seq2,seq3,seq4}.sh, port/hw/ctee.sh, port/fullcheck/fxverify.sh, port/ram/seq2.sh (paths quoted:
    the archive path has spaces). port/c3/seq2.sh and port/comb8/pcq.sh re-create bin_c3 / bin_comb8n on C: themselves.
- Measured after: **C: free 204 GB** (190.8 after step 1), D: free 133 -> 120 GB, WSL 115 GB free of 196 (72 used), VHDX
  allocated 100.9 -> 98.7 GB. No `wsl --shutdown` / compaction (the ~26 GB of freed-but-held VHDX blocks stay until then).

### prune_elf.sh fixed (2026-12-25, manager order)
The old `tools/switch/prune_elf.sh` (GoW II repo) kept the newest 4 `/root/elf_*.elf` of ANY line and deleted the rest:
during the cpu2 GEN build it deleted GoW1's `elf_g1base.elf` and `elf_g1pb1.elf`. Now: it deletes only names the caller
lists (`prune_elf.sh [--execute] <tag|elf_file>...`), dry run by default (prints the list, deletes nothing), refuses GoW1
ELFs (`elf_g1*`, `elf_update_g1*`, `*gow1*`), the CURRENT_DEFAULT's ELF and every name in `PROTECT`, and with no names it
only lists /root/elf_*.elf. The ~20 build scripts that call it without names therefore delete nothing any more; a line
that wants its own old ELFs gone lists them with --execute.

### GoW1 g1base / g1pb1 ELFs (deleted by the old prune_elf, not rebuilt)
- What they were: the unstripped ELFs of the GoW1 port-back test packages `update_g1pb1` (ext gow1-pb 18a8f24 = pb1.patch)
  and `update_g1base` (its A/B base, same tree without pb1.patch), docs/gow2-port-back.md "Build". Kept "for symbols":
  to turn crash / profile addresses of those two packages into function names. Neither package was ever run on the
  console, and neither is the installed GoW1 default (update_dips40s), so no crash of the installed game needs them.
- The packages are intact in GoW1 `port/switch/nsp/out/update_g1pb1` (exefs main md5 f4ceb4598721deeea95a744f61549332) and
  `update_g1base` (0cf082381a2d6eea04005746bd56530e); the A/B queued in gow2-port-back.md needs only those.
- Saved: source = `/root/src-mlang` (still present) + `port/switch/pb1.patch` (in git, = gow1-pb 18a8f24), VU1 blocks
  `/root/vu1pregen-t4` from `D:\...\wsl\gow1\root-gow1-20261121.tar.gz`; all CMake options are in `port/g1pb/build_g1pb.sh`
  and `build_base.sh` (Release, devkitA64, -j1).
- Regenerate (only if a g1pb1 / g1base run crashes and needs symbols): `wsl -u root bash port/g1pb/build_g1pb.sh g1pb1`, then
  `build_base.sh`. Heavy: a full GoW1 Switch build at -j1 (4.7 GB tree, hours), so not done now. Check: the NSO header
  of each package holds the ELF's GNU build-id as ModuleId (g1pb1 66299943b0b2c6dcf0e284244f5b2bbb28d29b5c, g1base
  17d4137ba4440ef7d70bfc0c9fd51f558977f9db); a rebuilt ELF is the same binary when its `.note.gnu.build-id` equals that
  (the exefs md5 equal too). Same toolchain + same inputs should reproduce it, not verified.

## irx test-package cleanup (2026-12-26, agent cleanup)
Superseded test packages update_irxpwr1 / update_irxpwr2 / update_irxwarp1: their source is all inside update_irxp1's ext
branch gow2-irxwarp-p1 ef35a63 (gow2-irxpwr 448be2a, gow2-irxpwr2 0fe51e6 and gow2-irxwarp are ancestors; irxp1 = irxwarp1
+ the GOW_PAD_P1_ONLY change, docs/fullcheck.md). No WSL process or mount used the paths.
- **Deleted in WSL:** `/root/elf_update_irxpwr1.elf`, `elf_update_irxpwr2.elf`, `elf_update_irxwarp1.elf` (0.77 GB each;
  never needed for a crash) and the empty mount points `src-irxpwr`, `irxpwr-switch-build`, `src-irxwarp`,
  `irxwarp-switch-build`.
- **Archived to D, then deleted:** `/root/irxpwr-ov` (1.2 GB) + `/root/irxwarp-ov` (0.9 GB) ->
  `D:\Claude Archive\GoW-Archive\wsl\gow2\root-irxpwr-irxwarp-ov-20261226.tar` (+ `.list.txt`; uncompressed, 317 entries,
  `tar -d` against the tree clean before the delete). They are the middle lower layers of `port/irxp1/build_sw.sh`
  (irxp1 over irxwarp over irxpwr over irxfix over comb9): **before rebuilding update_irxp1, untar it in `/root`**
  (`cd /root && tar -xf "/mnt/d/Claude Archive/GoW-Archive/wsl/gow2/root-irxpwr-irxwarp-ov-20261226.tar"`), or rerun
  port/irxpwr then port/irxwarp first.
- **Moved to D:** 1289 untracked raw shots (165 MB) of the console runs `port/cpu2ab/r01..r43` that have a
  `<run>_montage.jpg` -> `D:\Claude Archive\GoW-Archive\gow2\port\cpu2ab\` (same relative paths, each file compared after
  the copy). Kept on C: the montages, every log / summary / .mcd / .out, git-tracked shots, and the shots of the runs the
  docs cite or that have no montage (r14, r18/run3, r20/run1, r24, r36, r37, r44, r45, r46).
- Kept: the packages `port/switch/out/update_irxpwr1`, `update_irxpwr2`, `update_irxwarp1` (39 MB each; arms of
  port/cpu2ab/sess_walk*.sh / console_hw_walk.sh), update_irxp1 + its ELF, irxfix-ov, the comb9 pair, src-mlang,
  g2sw/inputs-ee2.
- Not touched (named keep in the 2026-12-25 audit until their lines close): `/root/{cpu2,een2,pwr,stg1,comb10}-ov` and the
  ELFs of cpu2 / een2 / pwr1 / stg1 (~10 GB together).

## c11d (2026-12-28): default update_comb11d, update_irxfix the fallback
- **Default package**: `port/switch/out/update_comb11d` (main b6136cfe8e40f0ee8e93358a01a28e66, ELF
  `/root/elf_update_comb11d.elf`), built by `MODE=USE port/comb11/build_sw_locked.sh update_comb11d` on the overlay
  `/root/comb11-ov` (over cullsoa / gswwk / gswb / irxwarp / irxpwr / irxfix uppers, comb9) and the profile
  `/root/pgo-data-comb11`: **keep all of them** (the default's incremental build tree and its PGO data).
- **Fallback package (keep)**: `port/switch/out/update_irxfix` (main 61d8e6a8b52b548b1a7a4ed4e1b94b2c, the previous
  default) + `/root/elf_update_irxfix.elf` + `irxfix-ov`. Rollback: put its CURRENT_DEFAULT line back (text in
  `port/c11d/line_irxfix.txt`, the c11d chain's `setline irxfix`) and run any session script (its restore installs it and
  reads the md5 back), e.g. `EXPECT_INSTALLED=b6136cfe8e40f0ee8e93358a01a28e66 NPK=update_irxfix NSH=193 bash
  port/c11d/sess_c11d.sh N` (tested 2026-12-28, docs/performance.md "comb11d").
- **Archive copies** (md5 checked): `D:\Claude Archive\GoW-Archive\gow2\port\switch\out\update_irxfix\` and
  `...\update_comb11d\` (exefs main + main.npdm). The exefs read from the SD before each install step:
  `port/c11d/exefs_bak/<stamp>/` (gitignored).
- Test package `port/switch/out/update_comb11` (39e31506, the four flags off by default) + `/root/elf_update_comb11.elf`:
  kept while the comb11 line is open (the X arm of port/c11d/sess_c11d.sh).
- PC: `port/c11d/bin` (exe e45bd48d of ext tmp-comb11d-pc), `port/comb11/bin` (bcd847de): replay oracles, small.

## comb12-inst (2026-12-28 evening): default update_comb12, update_comb11d the fallback, update_irxfix the older fallback
- **Default package**: `port/switch/out/update_comb12` (main a1b7785a4175ed3639305cb5bca8ebef, 196 deko3d shaders, ELF
  `/root/elf_update_comb12.elf`), built by `bash port/comb12/build_sw_locked.sh update_comb12` on `/root/comb12-ov`
  (upper over `/root/comb11-ov`, which is over cullsoa / gswwk / gswb / irxwarp / irxpwr / irxfix uppers, comb9) with the
  profile `/root/pgo-data-comb11`: **keep all of them** (gswwk-ov is a lower layer of the default's stack).
- **Fallback (keep)**: `port/switch/out/update_comb11d` (b6136cfe, 195 shaders) + `/root/elf_update_comb11d.elf`; rollback
  text `port/comb12/line_comb11d.txt`, recipe in docs/performance.md "comb12 install" (tested as its i2).
  **Older fallback (keep)**: update_irxfix (61d8e6a8) as in "c11d" above.
- **Archive copies** (md5 checked 2026-12-28): `D:\Claude Archive\GoW-Archive\gow2\port\switch\out\update_comb12\` next to
  `...\update_comb11d\` and `...\update_irxfix\`. SD exefs backups of the install steps: `port/comb12/exefs_bak/<stamp>/`
  (gitignored).
- **Deleted** (superseded by comb12, which carries gpucut's / gpualpha's cuts and gswwk's work): `/root/elf_update_gpualpha1.elf`,
  `/root/elf_update_gpucut1.elf`, `/root/elf_update_gswwk1.elf` (2.43 GB freed in WSL).
- **Not deleted, on purpose**: `/root/gpualpha-ov` and `/root/gpucut-ov` are lower layers of `/root/shufuse-ov`
  (port/shufuse/build_sw.sh; SHUFFUSE is an open flag-off test line), `/root/gswwk-ov` is a lower layer of comb11-ov /
  comb12-ov / runedge-ov / texself (the default's own stack). Delete gpualpha-ov + gpucut-ov together with shufuse-ov once
  the SHUFFUSE line closes (1.2 GB each).
