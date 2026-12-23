# WSL disk: size, cleanup, compaction

The Switch builds run in the WSL2 distro `Ubuntu` (sources, build trees and ELFs under `/root`, listed in
[storage.md](storage.md); setup in the GoW1 repo's docs/switch-env-setup.md). Its disk is one file on C::
`C:\Users\lovas\AppData\Local\wsl\{0e9e618b-9713-411e-97b8-f00308fbaa49}\ext4.vhdx` (path from the registry key
`HKCU\Software\Microsoft\Windows\CurrentVersion\Lxss`, `BasePath` + `VhdFileName`).

The VHDX only grows: deleting files inside WSL frees space in ext4 (`df /` inside WSL) but not on C:. C: gets it back
only when the VHDX is compacted, which needs `wsl --shutdown` (stops every agent using WSL) and admin rights. The
disk is sparse again since the last wsl_compact.ps1 run (2026-11-30 check): `fstrim -av` (root, inside WSL) then returns freed blocks to C: without a shutdown (storage.md "wsl-trim pass"); compaction still shrinks the logical size.

## port/hw/wsl_compact.ps1
Does the whole job, in this order:
1. Refuses to run while something is busy: game / emulator processes on Windows (`ps2EntryRunner*`, `pcsx2*`),
   any open `wsl.exe` session on Windows (an agent or a terminal using WSL), build tools inside WSL (make, ninja,
   cmake, clang, cc1plus, gcc, ld, ccache, rsync, tar, gzip, python). `-Force` skips the refusal.
2. `-Cleanup`: safe cleanup inside WSL only: `tools/switch/prune_elf.sh` (keeps the newest 4 ELFs + the default's),
   `/tmp` entries older than 2 days except `*.onnx` (the user's Piper voices), `apt-get clean`, then `fstrim`.
   Project trees are never deleted by the script: those are judged by hand (storage.md rules).
3. `wsl --shutdown`, waits until the VHDX is free.
4. `-MaxSize <size>` (e.g. `200GB`): `wsl --manage Ubuntu --resize <size>`, before compacting. No default: without
   it the maximum size is left as is (1 TB virtual as of 2026-11-28). A shrink fails if the data does not fit.
5. Compacts: `Optimize-VHD -Mode Full` if the Hyper-V PowerShell module is installed (it is not on this PC), else
   diskpart `select vdisk` / `attach vdisk readonly` / `compact vdisk` / `detach vdisk` from a temp script. A sparse
   VHDX is made non-sparse first.
6. `wsl --manage Ubuntu --set-sparse true` (skip with `-NoSparse`) if the installed WSL knows the option (WSL 3.0.3
   does). If WSL demands `--allow-unsafe` (it warns about corruption on sparse disks), it is skipped unless
   `-AllowUnsafe` is given. The next run of the script unsets it again before compacting.
7. Prints C: free and the VHDX size before / after.

It relaunches itself elevated (UAC prompt; the elevated window waits for Enter at the end). Run it only when no agent
is working (ask the user first: it stops WSL for everyone):

```
powershell -ExecutionPolicy Bypass -File "C:\Users\lovas\Claude\God Of War II\port\hw\wsl_compact.ps1" -WhatIf
powershell -ExecutionPolicy Bypass -File "C:\Users\lovas\Claude\God Of War II\port\hw\wsl_compact.ps1" -Cleanup -MaxSize 200GB
```

`-WhatIf` only does the busy check and prints the plan (no admin needed). `-Distro <name>` for another distro.
diskpart on a ~190 GB disk takes from several minutes to an hour (SSD).

## Measured (2026-11-28, agent disk-c2)
- VHDX 189.9 GB on C:, ext4 used inside 102 GB -> 78 GB after the cleanup (GoW1 repo docs/storage.md "disk-c2 pass"; C: free 58 -> 81 GB before compaction).
  Compaction should return about 110 GB to C: (C: had 58-60 GB free).
- Biggest `/root` entries left (as of 2026-11-28; the `src-mile` + `mile-switch-build`, `src-gpu20` + `gpu20-switch-build`
  pairs and `gow2-iop-build` were deleted in the disk-c4 pass 2026-12-23, docs/storage.md: the `src-comb9` +
  `comb9-switch-build` pair is the seed base now, `cp -a` it where an old script names the mile / gpu20 pair):
  `mile-switch-build` 17 GB (then the default's builder, port/mile/build_sw.sh, also used by
  the meshcpu agent), `gpu20-switch-build` 17 GB (status.md's build recipe), `gow2-iop-build` 9 GB
  (tools/switch/build_iop_sw.sh), `vu1h` ~6 GB (harness binaries), `piper-train` 9 GB + `.cache/uv` 6 GB (the
  user's, not GoW), `g2sw` 7 GB (build inputs), `gow2-switch-build` 5.5 GB (build_private.sh base), 4 ELFs ~1.1 GB
  each.
- Proposed `-MaxSize 200GB`: 78 GB used + ~120 GB for builds (a full Switch build tree is ~17 GB, each ELF ~1.1 GB).
  With ~170 GB free on C: after compaction, the disk can then never fill C: again (2026-11-12 it reached 331 GB).
