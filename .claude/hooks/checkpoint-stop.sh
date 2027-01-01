#!/usr/bin/env bash
# Claude Code Stop hook: block finishing until CHECKPOINT.md has been
# updated in this session. Exit 2 blocks the stop and shows the message
# to Claude. It blocks once per stop, then lets the session end.
input=$(cat)

# Already blocked once for this stop: let it finish, to avoid a loop.
if printf '%s' "$input" | grep -Eq '"stop_hook_active"[[:space:]]*:[[:space:]]*true'; then
  exit 0
fi

root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
cd "$root" 2>/dev/null || exit 0

msg="CHECKPOINT.md was not updated in this session. Before finishing, update CHECKPOINT.md with what changed (date, machine and path, settings, what is live, what is broken, next step, owner tool) and commit it."

if [ ! -f CHECKPOINT.md ]; then
  echo "CHECKPOINT.md is missing at the repo root. Create it, then: $msg" >&2
  exit 2
fi

# Uncommitted edits to CHECKPOINT.md count as an update.
if [ -n "$(git status --porcelain -- CHECKPOINT.md 2>/dev/null)" ]; then
  exit 0
fi

# Session start = first timestamp in the session transcript.
transcript=$(printf '%s' "$input" | sed -n 's/.*"transcript_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed 's/\\\\/\//g')
start=""
if [ -n "$transcript" ] && [ -f "$transcript" ]; then
  ts=$(head -n 200 "$transcript" | grep -o '"timestamp"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n 1 | sed 's/.*"\([^"]*\)"$/\1/')
  [ -n "$ts" ] && start=$(date -d "$ts" +%s 2>/dev/null)
fi

if [ -n "$start" ]; then
  mtime=$(stat -c %Y CHECKPOINT.md 2>/dev/null || stat -f %m CHECKPOINT.md 2>/dev/null)
  commit=$(git log -1 --format=%ct -- CHECKPOINT.md 2>/dev/null)
  if [ "${mtime:-0}" -ge "$start" ] || [ "${commit:-0}" -ge "$start" ]; then
    exit 0
  fi
else
  # Session start unknown: accept a CHECKPOINT.md change in the latest commit.
  if git diff-tree --no-commit-id --name-only -r HEAD 2>/dev/null | grep -qx 'CHECKPOINT.md'; then
    exit 0
  fi
fi

echo "$msg" >&2
exit 2
