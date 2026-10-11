#!/usr/bin/env bash
# PostToolUse hook for file edits. Agent-agnostic: instead of parsing each tool's payload
# (Claude: tool_input.file_path, Codex: apply_patch), it formats whatever git says changed.
# Silent on success, never blocks.
set -u
cat >/dev/null  # drain stdin
root="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
cd "$root" || exit 0
files="$( { git diff --name-only; git ls-files --others --exclude-standard; } | sort -u )"
[ -z "$files" ] && exit 0

py=$(echo "$files" | grep -E '\.py$' || true)
js=$(echo "$files" | grep -E '\.(js|jsx|ts|tsx|json|md|css|yaml|yml)$' || true)

if [ -n "$py" ]; then
  if command -v ruff >/dev/null;  then echo "$py" | xargs ruff format -q 2>/dev/null; echo "$py" | xargs ruff check -q --fix 2>/dev/null
  elif command -v black >/dev/null; then echo "$py" | xargs black -q 2>/dev/null; fi
fi
if [ -n "$js" ] && [ -f package.json ] && command -v npx >/dev/null; then
  echo "$js" | xargs npx --no-install prettier --log-level silent --write 2>/dev/null
fi
exit 0
