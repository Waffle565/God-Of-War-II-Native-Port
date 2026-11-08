# Storage

The project folder `C:\Users\lovas\Claude\God Of War II` (SSD) holds what current work needs. Archive material
lives on the slow HDD in `D:\Claude Archive\GoW-Archive` (shared with GoW1, see the GoW1 repo's docs/storage.md);
it is never moved or deleted from here, only copied.

| Path | Size | In git | What |
|---|---|---|---|
| `iso/God of War II (USA).iso` | 8.5 GB | no | copy of `D:\...\gamedata\ref\gow2\` (SHA1 in `port/iso_sha1.txt`) |
| `disc/` | 8.5 GB | no | extracted disc + `.disc_layout` / `.disc_meta` (runtime cwd later) |
| `ext/PS2Recomp/` | ~0.3 GB + builds | no (own git repo) | PS2Recomp clone, branches `gow1-usa-kl`, `gow1-switch`, `gow2` (status.md) |
| `ext/PS2Recomp/out/build-tools/` | small | no | Release build of ps2_recomp + ps2_analyzer only |
| `port/output/` | ~105 MB | no | generated C++ (regenerate: status.md) |
| `port/*.toml`, `functions.csv`, `sdk_map.csv` | < 1 MB | yes | recompiler config and maps |
| `port/*.log` | small | no | run logs |

Policy (same as GoW1): useless → delete; maybe needed, not urgent → `D:\Claude Archive\GoW-Archive`; game data is
never deleted, only moved; disc data and builds never go into git (`.gitignore`).
Free space on C: at setup: ~146 GB; this project uses ~18 GB now, a full PC + Switch build tree ~35–40 GB.
