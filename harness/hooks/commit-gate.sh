#!/usr/bin/env bash
# PreToolUse hook on shell commands: a commit whose message names a milestone (M1, M2, ...)
# must stage docs/verification/MN.md and docs/walkthroughs/MN-*.md. Exit 2 blocks.
# Owner bypass: HARNESS_SKIP_GATE=1 in the environment (not for agents).
set -u
[ "${HARNESS_SKIP_GATE:-0}" = "1" ] && exit 0
# Fail closed: a command that cannot be read cannot be checked.
payload="$(cat)"
command -v jq >/dev/null 2>&1 ||
  { echo "BLOCKED by commit-gate: jq is not installed, so no command can be checked. Install it (macOS: brew install jq; Debian/Ubuntu: apt install jq)" >&2; exit 2; }
cmd="$(printf '%s' "$payload" | jq -er 'if type == "object" then (.tool_input.command // "" | if type == "array" then join(" ") else tostring end) else error("payload is not an object") end' 2>/dev/null)" ||
  { echo "BLOCKED by commit-gate: could not parse the hook payload, so the command was not checked" >&2; exit 2; }
echo "$cmd" | grep -Eq '(^|[;&| ])git[[:space:]]+commit' || exit 0
ms="$(printf '%s' "$cmd" | grep -oE '\bM[0-9]+\b' | sort -u)"
[ -z "$ms" ] && exit 0
root="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
staged="$(git -C "$root" diff --cached --name-only; git -C "$root" status --short | awk '{print $2}')"
for m in $ms; do
  echo "$staged" | grep -Eq "^docs/verification/${m}\.md$" || { echo "BLOCKED by commit-gate: $m commit needs docs/verification/${m}.md staged (run the verifier)" >&2; exit 2; }
  echo "$staged" | grep -Eq "^docs/walkthroughs/${m}-.*\.md$" || { echo "BLOCKED by commit-gate: $m commit needs docs/walkthroughs/${m}-*.md staged" >&2; exit 2; }
done
exit 0
