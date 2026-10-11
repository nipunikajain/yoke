#!/usr/bin/env bash
# Bootstrap a new project from this template.
#   harness/bin/new-project.sh <name> [dest-dir]     (default dest: sibling of this repo)
# Copies the harness files (not .git, not experiments), re-inits git, runs make setup.
set -euo pipefail
name="${1:-}"; dest="${2:-}"
[ -z "$name" ] && { echo "usage: new-project.sh <name> [dest-dir]" >&2; exit 1; }
src="$(cd "$(dirname "$0")/../.." && pwd)"
dest="${dest:-$(dirname "$src")}"
target="$dest/$name"
[ -e "$target" ] && { echo "refusing: $target exists" >&2; exit 1; }

mkdir -p "$target"
rsync -a --exclude '.git' --exclude 'experiments/*/' --exclude 'docs/HANDOFF.md' \
      --exclude 'docs/decisions.md' --exclude '.claude/skills' "$src/" "$target/"
cd "$target"
mkdir -p experiments docs
printf '# Decisions\n\nDate | Problem | Approach and why | Alternatives rejected | Tradeoff\n' > docs/decisions.md
sed -i '' "s/^A project started from the \`proj_harness\` template\./Project: $name. (Replace this paragraph.)/" AGENTS.md 2>/dev/null || true
git init -q -b main
make setup >/dev/null
git add -A && git commit -q -m "Bootstrap $name from proj_harness template"
echo "created $target"
echo "next: cd $target && claude   (or: codex, then accept the trust prompt so .codex/ loads)"
