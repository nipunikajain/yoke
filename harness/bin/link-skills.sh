#!/usr/bin/env bash
# Make the skills in .agents/skills visible to Claude Code under .claude/skills without ever
# deleting or replacing anything that is already there.
#   link-skills.sh [--dry-run] [--names-from <dir>] [repo-root]
# Nothing at .claude/skills      -> one directory symlink to ../.agents/skills
# A real .claude/skills directory -> one symlink per skill inside it; existing entries are kept
# Prints one line per path: "ok <path>", "link <path>" or "keep <path> (<reason>)".
# --names-from takes the skill names from another directory (adopt.sh plans before copying).
set -euo pipefail
dry=0
names=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry=1 ;;
    --names-from)
      names="${2:?--names-from needs a directory}"
      shift
      ;;
    *) break ;;
  esac
  shift
done
cd "${1:-.}"
names="${names:-.agents/skills}"
[ -d "$names" ] || { echo "link-skills: $names does not exist" >&2; exit 1; }

L=.claude/skills
link() { # link <symlink-target> <path>
  if [ "$dry" = 0 ]; then
    mkdir -p "$(dirname "$2")"
    ln -s "$1" "$2"
  fi
  echo "link $2"
}

if [ -L "$L" ]; then
  if [ "$(readlink "$L")" = "../.agents/skills" ]; then
    echo "ok $L"
  else
    echo "keep $L (symlink to $(readlink "$L"); not replaced)"
  fi
elif [ -d "$L" ]; then
  for d in "$names"/*/; do
    [ -d "$d" ] || continue
    n="$(basename "$d")"
    p="$L/$n"
    if [ -L "$p" ] && [ "$(readlink "$p")" = "../../.agents/skills/$n" ]; then
      echo "ok $p"
    elif [ -e "$p" ] || [ -L "$p" ]; then
      echo "keep $p (already exists; not replaced)"
    else
      link "../../.agents/skills/$n" "$p"
    fi
  done
elif [ -e "$L" ]; then
  echo "keep $L (neither a directory nor a symlink; not replaced)"
else
  link "../.agents/skills" "$L"
fi
