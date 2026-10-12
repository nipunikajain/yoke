#!/usr/bin/env bash
# SessionStart hook. Whatever this prints to stdout is added to the agent's context.
set -u
cat >/dev/null
root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$root" || exit 0
branch="$(git branch --show-current 2>/dev/null || echo 'no-git')"
dirty="$(git status --short 2>/dev/null | wc -l | tr -d ' ')"
echo "harness: branch=$branch dirty_files=$dirty"
if [ ! -f docs/PLAN.md ]; then
  brief="$(ls docs/BRIEF.md docs/*brief*.md 2>/dev/null | head -1)"
  if [ -n "$brief" ]; then
    echo "harness: a brief exists ($brief) but docs/PLAN.md does not. Run the plan-project skill on it before writing code (Claude: /plan-project $brief, ideally in plan mode; Codex: \$plan-project $brief)."
  else
    echo "harness: no docs/PLAN.md yet. If this is a new project, put the brief at docs/BRIEF.md and run the plan-project skill."
  fi
fi
if [ -f docs/HANDOFF.md ]; then
  echo "harness: a handoff exists at docs/HANDOFF.md. Read it before doing anything else."
  echo "--- docs/HANDOFF.md (first 60 lines) ---"
  head -60 docs/HANDOFF.md
fi
exit 0
