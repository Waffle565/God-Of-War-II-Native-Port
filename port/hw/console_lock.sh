#!/bin/bash
# The console lock (port/switch/console.lock), shared by every script that uses the console (gow2-gpu12, 2026-11-16).
# Acquire is one atomic create (bash noclobber = open with O_EXCL: of two sessions starting in the same second only one
# gets the file; the old check-then-write let both run, 2026-11-16 16:36). The file holds the owner's token (agent, time,
# what, pid); release removes it only while it still holds this session's token.
# usage: source port/hw/console_lock.sh
#        lock_take <lock file> "<agent> <date> (<what>)" || exit 1   # 0: taken; 1: held by someone else (holder printed)
#        lock_release <lock file>                                    # only if this session owns it
lock_take() {
  local f="$1" tok="$2 pid $$"
  if ( set -o noclobber; printf '%s\n' "$tok" > "$f" ) 2>/dev/null; then
    LOCK_TOKEN="$tok"
    return 0
  fi
  unset LOCK_TOKEN
  echo "console locked: $(cat "$f" 2>/dev/null)"
  return 1
}
lock_release() {
  local f="$1"
  [ -n "${LOCK_TOKEN:-}" ] && [ "$(cat "$f" 2>/dev/null)" = "$LOCK_TOKEN" ] && rm -f "$f"
  return 0
}
