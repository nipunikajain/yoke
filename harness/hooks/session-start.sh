#!/usr/bin/env bash
# SessionStart hook. Whatever this prints to stdout is added to the agent's context.
set -u
cat >/dev/null
root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$root" || exit 0
branch="$(git branch --show-current 2>/dev/null || echo 'no-git')"
dirty="$(git status --short 2>/dev/null | wc -l | tr -d ' ')"
echo "harness: branch=$branch dirty_files=$dirty"
if [ -f docs/HANDOFF.md ]; then
  echo "harness: a handoff exists at docs/HANDOFF.md. Read it before doing anything else."
  echo "--- docs/HANDOFF.md (first 60 lines) ---"
  head -60 docs/HANDOFF.md
fi
exit 0
