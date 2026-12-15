#!/usr/bin/env bash
# SessionStart hook. Whatever this prints to stdout is added to the agent's context.
set -u
cat >/dev/null
root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$root" || exit 0
branch="$(git branch --show-current 2>/dev/null || echo 'no-git')"
dirty="$(git status --short 2>/dev/null | wc -l | tr -d ' ')"
echo "harness: branch=$branch dirty_files=$dirty"
if [ -f docs/PLAN.md ]; then
  status="$(sed -n 's/^Status: //p' docs/PLAN.md | head -1)"
  echo "harness: docs/PLAN.md status: ${status:-MISSING (add a 'Status:' line; it stays DRAFT until the owner approves)}"
fi
if [ -f harness/bin/install-githook.sh ]; then
  gate="$(bash harness/bin/install-githook.sh --check . 2>/dev/null | head -1)"
  case "$gate" in WARN*) echo "harness: $gate" ;; esac
fi
for open in "$(git rev-parse --git-path yoke-verify 2>/dev/null)"/M*; do
  if [ -d "$open" ]; then
    echo "harness: a verification of $(basename "$open") is still open. Finish it with: harness/bin/verify.sh close $(basename "$open")"
  fi
done
if [ ! -f docs/PLAN.md ]; then
  brief="$(ls docs/BRIEF.md docs/*brief*.md 2>/dev/null | head -1)"
  if [ -n "$brief" ]; then
    echo "harness: a brief exists ($brief) but docs/PLAN.md does not. Run the plan-project skill on it before writing code (Claude: /plan-project $brief, ideally in plan mode; Codex: \$plan-project $brief)."
  else
    echo "harness: no docs/PLAN.md yet. If this is a new project, put the brief at docs/BRIEF.md and run the plan-project skill."
  fi
fi
if [ -f docs/HANDOFF.md ]; then
  echo "harness: a handoff exists at docs/HANDOFF.md. Read it before doing anything else, and have the verifier re-check what it marks as done before starting new work."
  echo "--- docs/HANDOFF.md (first 60 lines) ---"
  head -60 docs/HANDOFF.md
fi
exit 0
