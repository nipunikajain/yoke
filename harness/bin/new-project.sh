#!/usr/bin/env bash
# Bootstrap a new project from this template.
#   harness/bin/new-project.sh <name> [dest-dir]     (default dest: sibling of this repo)
# Copies only what is committed at HEAD and listed in harness/dist.manifest, so untracked
# files (.env, local settings, caches) and project state can never reach the new project.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=harness/bin/lib-dist.sh
. "$here/lib-dist.sh"

name="${1:-}"
dest="${2:-}"
[ -n "$name" ] || { echo "usage: new-project.sh <name> [dest-dir]" >&2; exit 1; }
[[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] ||
  die "invalid name '$name': use letters, digits, '.', '_' and '-', starting with a letter or digit"
command -v jq >/dev/null 2>&1 || die "jq is required: the hooks block every shell command without it"

src="$(cd "$here/../.." && pwd)"
dest="${dest:-$(dirname "$src")}"
target="$dest/$name"
if [ -e "$target" ] || [ -L "$target" ]; then die "refusing: $target exists"; fi

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
dist_extract "$src" "$stage"
dist_list "$stage" >"$stage/.dist-list"

mkdir -p "$target"
while IFS=$'\t' read -r _ rel; do
  mkdir -p "$target/$(dirname "$rel")"
  cp -pP "$stage/$rel" "$target/$rel"
done <"$stage/.dist-list"
mkdir -p "$target/docs" "$target/experiments"
cp "$stage/harness/templates/decisions.md" "$target/docs/decisions.md"

# Name the project in AGENTS.md. The description line is recognised in two forms: the
# template's own sentence, and the line an earlier bootstrap wrote, because a generated
# project is a valid source too (its `make new` and its regression tests run this script).
# Only the first such line is rewritten. With neither, the description was written by a
# person: AGENTS.md stays as copied above and a note is printed below. $name is validated
# above, so it holds nothing awk's sub() treats specially.
custom_description=0
if awk -v named="Project: $name. (Replace this paragraph.)" '
    !done && sub(/^A project started from the `yoke` template\./, named) { done = 1 }
    !done && sub(/^Project: [A-Za-z0-9][A-Za-z0-9._-]*\. \(Replace this paragraph\.\)/, named) { done = 1 }
    { print }
    END { exit !done }
  ' "$stage/AGENTS.md" >"$stage/AGENTS.named"; then
  cat "$stage/AGENTS.named" >"$target/AGENTS.md"
else
  custom_description=1
fi

cd "$target"
git init -q -b main
chmod +x harness/hooks/*.sh harness/bin/*.sh harness/tests/run.sh harness/githooks/commit-msg
bash harness/bin/link-skills.sh . >/dev/null
bash harness/bin/install-githook.sh . >/dev/null
git add -A
if git commit -q -m "Bootstrap $name from yoke template"; then
  echo "created $target"
else
  echo "created $target, but the first commit failed (is git user.name/user.email set?). Commit it yourself." >&2
fi
if [ "$custom_description" = 1 ]; then
  echo "note: AGENTS.md has its own project description, so it was copied unchanged." >&2
  echo "      Edit $target/AGENTS.md to describe $name." >&2
fi
echo "next: cd $target && claude   (or: codex, then accept the trust prompt so .codex/ loads)"
