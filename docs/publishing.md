# Publishing (GitHub)

What of this repo is public, where, and what is kept out.

## Where

- Public repo: https://github.com/Waffle565/God-Of-War-II-Native-Port (first published 2026-12-28).
- Only the main working branch `master` is published. Work branches (`eenat/*`, `perf/*`, the ext/ PS2Recomp
  clones and their branches) are not.
- Commit identity: Waffle565 <lovascodaniele@gmail.com> (the chosen public identity).

## What the repo holds

Docs, scripts, tools and measurement output (console / PC run logs, fps summaries, PGO .gcda profiles, run
montages and screenshots). The recompiler and runtime sources live in `ext/` (not in this repo). No game data:
the disc, ISO, ELF, IRX and PAK files are ignored (`.gitignore`), the game is owned by the user and read from
`disc/` at run time.

## Kept out, and why

| What | Why | How |
|---|---|---|
| Switch account / profile folder ids (32 hex, under `users/` and in session summaries) | personal data of the console's accounts | replaced by `<uid>` in the whole published history (git filter-repo `--replace-text`); new files write `<uid>` |
| Native save stores of runs (`port/**/store/`, `port/**/store_after/`: `BASCUS-97481GOWII` save, `icon.sys`, `static.ico`) | game save data and the game's save icon | removed from the whole published history, ignored |
| Switch title icons (`port/switch/icons/`) | made from game artwork | removed from the published history, ignored (same rule as GoW1) |
| GS chain bench captures (`*.gswb`, `port/gswb/cap/`) | captured game frames / textures | never committed, ignored |
| Switch packages (`port/switch/nsp/romfs/`, `exefs_bak/`, built NSP / exefs) | game data and builds | ignored |
| Console address and FTP login | network credentials | never committed: scripts read them from GoW1's local, ignored `port/switch/ftp_cred.txt` / `bot_ip.txt` |

## Audit before a push

The 2026-12-28 publish was audited over the full history (every blob and commit message): console / LAN
addresses, FTP login, tokens and keys, account ids, game-data paths and extensions, files over 50 / 100 MB, e-mail
addresses and home paths. Result after the clean: none left (the only home path is the devkitPro build path inside
libnx debug info; the only e-mail in file contents is the commit identity in install scripts). Re-run the same
checks before every later push; files over 50 MB must not be committed (GitHub's hard limit is 100 MB).

## Local repo vs published history

The published history is a filtered copy, so its commit ids differ from the local repo's history before
2026-12-28. The local `master` is re-based on the published history once no agent is committing into it (plan in
the publish report: back up as a bundle, replay the commits made after the snapshot onto the published tip, move
`master` with an old-value check, keep the removed files on disk as ignored files). Until then, do not push the
local `master` to the public repo: it still holds the unfiltered history.
