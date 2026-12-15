#!/usr/bin/env bash
# Shared by new-project.sh and adopt.sh. Sourced, not executed.
# The distribution is the set of files committed at HEAD of the source repo that
# harness/dist.manifest lists. Reading through `git archive` means untracked, ignored and
# uncommitted content can never be copied.

die() { echo "error: $*" >&2; exit 1; }

# dist_extract <src-repo> <empty-dir>: unpack HEAD of src into dir.
dist_extract() {
  local src="$1" stage="$2"
  git -C "$src" rev-parse --verify -q HEAD >/dev/null || die "$src has no commits; nothing to distribute"
  git -C "$src" archive --format=tar HEAD | tar -x -C "$stage" || die "git archive of $src failed"
  [ -f "$stage/harness/dist.manifest" ] || die "harness/dist.manifest is not committed in $src"
  if [ -n "$(git -C "$src" status --porcelain 2>/dev/null)" ]; then
    echo "note: distributing commit $(git -C "$src" rev-parse --short HEAD); uncommitted changes in $src are ignored" >&2
  fi
}

# dist_list <stage>: print "action<TAB>path" for every distributed file, directories expanded.
dist_list() {
  local stage="$1" path action f
  while read -r path action _ || [ -n "$path" ]; do
    case "$path" in '' | '#'*) continue ;; esac
    case "$action" in own | seed | json | block | skip) ;; *) die "dist.manifest: bad action '$action' for $path" ;; esac
    case "$path" in /* | *..*) die "dist.manifest: unsafe path $path" ;; esac
    if [ -d "$stage/$path" ] && [ ! -L "$stage/$path" ]; then
      (cd "$stage" && find "$path" \( -type f -o -type l \) | LC_ALL=C sort) |
        while IFS= read -r f; do printf '%s\t%s\n' "$action" "$f"; done
    elif [ -e "$stage/$path" ] || [ -L "$stage/$path" ]; then
      printf '%s\t%s\n' "$action" "$path"
    else
      die "dist.manifest lists $path, which is not committed"
    fi
  done <"$stage/harness/dist.manifest"
}
