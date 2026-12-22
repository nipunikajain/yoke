#!/usr/bin/env bash
# Adopt the Yoke harness into an existing git repository without overwriting anything.
#
#   harness/bin/adopt.sh <repo>            dry run: print the plan, change nothing
#   harness/bin/adopt.sh <repo> --apply    apply the plan (needs a clean working tree)
#   harness/bin/adopt.sh <repo> --undo     revert the most recent --apply
#
#   --agents-block       also append Yoke's shared rules to an existing AGENTS.md, as a marked block
#   --with-permissions   also add Yoke's permission allow rules (lets more commands run unprompted)
#
# Everything is planned first. If any path conflicts, nothing is written (exit 3).
# What each path gets is decided by harness/dist.manifest. Nothing is committed for you.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=harness/bin/lib-dist.sh
. "$here/lib-dist.sh"

usage() {
  sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 1
}

target=""
mode=plan
agents_block=0
with_perms=false
for a in "$@"; do
  case "$a" in
    --apply) mode=apply ;;
    --undo) mode=undo ;;
    --agents-block) agents_block=1 ;;
    --with-permissions) with_perms=true ;;
    -h | --help)
      sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    -*)
      echo "unknown option: $a" >&2
      usage
      ;;
    *)
      [ -z "$target" ] || usage
      target="$a"
      ;;
  esac
done
[ -n "$target" ] || usage
[ -d "$target" ] || die "$target is not a directory"
target="$(cd "$target" && pwd -P)"
top="$(git -C "$target" rev-parse --show-toplevel 2>/dev/null)" ||
  die "$target is not a git repository (adoption needs git so every change is reviewable and revertible)"
[ "$(cd "$top" && pwd -P)" = "$target" ] || die "$target is not the repository root ($top)"
src="$(cd "$here/../.." && pwd -P)"
[ "$src" != "$target" ] || die "source and target are the same repository"
state="$(git -C "$target" rev-parse --absolute-git-dir)/yoke-adopt"
hash_of() { git hash-object "$1"; }

# ---------------------------------------------------------------- undo
if [ "$mode" = undo ]; then
  run=""
  for d in "$state"/*/; do # glob order is sorted, so the last match is the latest run
    if [ -f "$d/manifest" ]; then run="${d%/}"; fi
  done
  [ -n "$run" ] || die "nothing to undo in $target"
  kept=0
  awk '{a[NR]=$0} END{for(i=NR;i>0;i--)print a[i]}' "$run/manifest" >"$run/manifest.rev"
  while IFS=$'\t' read -r kind rel h; do
    t="$target/$rel"
    if [ "$kind" = created ]; then
      if [ "$h" = "-" ]; then
        if [ ! -L "$t" ]; then continue; fi
        case "$(readlink "$t")" in
          ../.agents/skills | ../../.agents/skills/*) rm -f "$t" ;;
          *)
            echo "kept      $rel (the link was changed since adoption)"
            kept=$((kept + 1))
            continue
            ;;
        esac
      elif [ ! -e "$t" ]; then
        continue
      elif [ "$(hash_of "$t")" = "$h" ]; then
        rm -f "$t"
      else
        echo "kept      $rel (changed since adoption)"
        kept=$((kept + 1))
        continue
      fi
      echo "removed   $rel"
      (cd "$target" && rmdir -p "$(dirname "$rel")" 2>/dev/null) || true
    elif [ "$kind" = modified ]; then
      if [ -f "$t" ] && [ "$(hash_of "$t")" = "$h" ]; then
        cat "$run/backup/$rel" >"$t"
        echo "restored  $rel"
      else
        echo "kept      $rel (changed since adoption; the original is at $run/backup/$rel)"
        kept=$((kept + 1))
      fi
    fi
  done <"$run/manifest.rev"
  if [ "$kept" = 0 ]; then
    rm -rf "$run"
    echo "Undone."
  else
    echo "Undone, except $kept file(s) you changed since adoption. Record kept at $run"
  fi
  exit 0
fi

# ---------------------------------------------------------------- plan (preflight)
command -v jq >/dev/null 2>&1 || die "jq is required"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
stage="$work/stage"
mkdir -p "$stage" "$work/new"
dist_extract "$src" "$stage"
dist_list "$stage" >"$work/list"
printf 'seed\tdocs/decisions.md\n' >>"$work/list"
mkdir -p "$stage/docs"
cp "$stage/harness/templates/decisions.md" "$stage/docs/decisions.md"

plan="$work/plan"
: >"$plan"
conflicts=0
add() { printf '%s\t%s\t%s\n' "$1" "$2" "${3:-}" >>"$plan"; } # op, path, detail
conflict() {
  add CONFLICT "$1" "$2"
  conflicts=$((conflicts + 1))
}
# path_problem <rel>: print why a file cannot safely be written at this path, or nothing.
path_problem() {
  local p="$1"
  if [ -L "$target/$p" ]; then
    echo "is a symlink; not written through"
    return
  fi
  p="$(dirname "$p")"
  while [ "$p" != "." ] && [ "$p" != "/" ]; do
    if [ -L "$target/$p" ]; then
      echo "$p is a symlink; not written through"
      return
    elif [ -e "$target/$p" ] && [ ! -d "$target/$p" ]; then
      echo "$p exists and is not a directory"
      return
    fi
    p="$(dirname "$p")"
  done
}

# Additive merge. Existing hooks, deny rules and allow rules are never removed or reordered.
# A Yoke hook is added unless a hook with the same command is already registered for the event.
merge_json() { # merge_json <existing.json> <yoke.json>
  jq -n --slurpfile t "$1" --slurpfile y "$2" --argjson perms "$with_perms" '
    $t[0] as $T | $y[0] as $Y
    | reduce (($Y.hooks // {}) | to_entries[]) as $e ($T;
        reduce $e.value[] as $g (.;
          [ (.hooks[$e.key] // [])[] | (.hooks // [])[] | .command ] as $have
          | [ $g.hooks[] | select(.command as $c | any($have[]; . == $c) | not) ] as $new
          | if ($new | length) > 0
            then .hooks[$e.key] = ((.hooks[$e.key] // []) + [ $g + {hooks: $new} ])
            else . end))
    | (($Y.permissions.deny // []) - (.permissions.deny // [])) as $d
    | if ($d | length) > 0 then .permissions.deny = ((.permissions.deny // []) + $d) else . end
    | if $perms
      then (($Y.permissions.allow // []) - (.permissions.allow // [])) as $a
        | if ($a | length) > 0 then .permissions.allow = ((.permissions.allow // []) + $a) else . end
      else . end'
}

plan_json() {
  local base="$t" out="$work/new/$rel" missing
  mkdir -p "$(dirname "$out")"
  if [ "$exists" = 0 ]; then
    base="$work/empty.json"
    echo '{}' >"$base"
  elif [ ! -f "$t" ] || ! jq -e 'type == "object"' "$t" >/dev/null 2>&1; then
    conflict "$rel" "not a JSON object; fix it or merge by hand"
    return
  fi
  if ! merge_json "$base" "$s" >"$out" 2>/dev/null; then
    rm -f "$out"
    conflict "$rel" "unexpected structure; merge by hand"
    return
  fi
  missing="$(jq -n --slurpfile t "$out" --slurpfile y "$s" \
    '(($y[0].permissions.allow // []) - ($t[0].permissions.allow // [])) | length' 2>/dev/null || echo 0)"
  if [ "$exists" = 0 ]; then
    add create "$rel" "hooks and deny rules"
  elif [ "$(jq -S . "$out")" = "$(jq -S . "$t")" ]; then
    rm -f "$out"
  else
    add merge "$rel" "adds Yoke hooks and deny rules; your entries are kept"
  fi
  if [ "$missing" != 0 ]; then
    add note "$rel" "$missing permission allow rule(s) NOT added, because they let commands run unprompted; pass --with-permissions to add them"
  fi
}

# A block is recognised only by whole marker lines: a line starting with the begin marker,
# then later a line equal to the end marker, each exactly once. Marker words that merely
# appear in the user's prose are not a block. Anything else that looks half-marked is a conflict.
plan_block() {
  local out="$work/new/$rel" bp b e shape
  case "$rel" in
    *.md)
      bp='<!-- yoke:begin'
      b="$bp (managed by harness/bin/adopt.sh; edits inside this block are replaced) -->"
      e='<!-- yoke:end -->'
      ;;
    *)
      bp='# yoke:begin'
      b="$bp (managed by harness/bin/adopt.sh; edits inside this block are replaced)"
      e='# yoke:end'
      ;;
  esac
  if [ "$exists" = 0 ]; then
    add create "$rel"
    return
  fi
  if [ ! -f "$t" ]; then
    conflict "$rel" "not a regular file"
    return
  fi
  if cmp -s "$s" "$t"; then return; fi
  mkdir -p "$(dirname "$out")"
  # A trailing carriage return is ignored, so a CRLF checkout still matches. The begin marker
  # must be followed by a space or the end of the line.
  shape="$(awk -v BP="$bp" -v E="$e" '
    { line = $0; sub(/\r$/, "", line) }
    index(line, BP) == 1 && (length(line) == length(BP) || substr(line, length(BP) + 1, 1) == " ") { nb++; lb = NR }
    line == E { ne++; le = NR }
    END { if (!nb && !ne) print "none"; else if (nb == 1 && ne == 1 && lb < le) print "block"; else print "broken" }' "$t")"
  if [ "$shape" = broken ]; then
    if [ "$rel" = AGENTS.md ] && [ "$agents_block" = 0 ]; then
      add note "$rel" "kept yours; it has unpaired yoke:begin / yoke:end marker lines, which --agents-block would refuse"
    else
      conflict "$rel" "has unpaired or repeated yoke:begin / yoke:end marker lines; repair them by hand"
    fi
    return
  fi
  if [ "$shape" = block ]; then
    # The classifier above guarantees exactly one begin line followed by one end line.
    SRC="$s" awk -v BP="$bp" -v B="$b" -v E="$e" '
      { line = $0; sub(/\r$/, "", line) }
      !skip && index(line, BP) == 1 && (length(line) == length(BP) || substr(line, length(BP) + 1, 1) == " ") {
        print B; while ((getline l < ENVIRON["SRC"]) > 0) print l; print E; skip = 1; next }
      skip == 1 { if (line == E) skip = 2; next }
      { print }' "$t" >"$out"
    if [ -n "$(tail -c1 "$t")" ]; then # keep a missing final newline missing
      printf '%s' "$(cat "$out")" >"$out.tmp"
      mv "$out.tmp" "$out"
    fi
    if cmp -s "$out" "$t"; then
      rm -f "$out"
    elif [ "$rel" = AGENTS.md ] && [ "$agents_block" = 0 ]; then
      rm -f "$out"
      add note "$rel" "kept as is; its Yoke block is older than this Yoke. Rerun with --agents-block to refresh it"
    else
      add block "$rel" "updates the marked Yoke block; the rest is kept"
    fi
  elif [ "$rel" = AGENTS.md ] && [ "$agents_block" = 0 ]; then
    add note "$rel" "kept yours; Yoke's shared rules were NOT added. Rerun with --agents-block to append them as a marked block, or merge by hand"
  else
    {
      cat "$t"
      if [ -n "$(tail -c1 "$t")" ]; then echo; fi
      echo
      echo "$b"
      cat "$s"
      echo "$e"
    } >"$out"
    add block "$rel" "appends a marked Yoke block; your content is kept"
  fi
}

while IFS=$'\t' read -r action rel; do
  s="$stage/$rel"
  t="$target/$rel"
  if [ "$action" = skip ]; then continue; fi
  exists=0
  if [ -e "$t" ] || [ -L "$t" ]; then exists=1; fi

  if [ "$action" = seed ] && [ "$exists" = 1 ]; then
    if [ ! -f "$t" ]; then
      add note "$rel" "exists but is not a regular file; Yoke's $rel was NOT installed"
      continue
    fi
    case "$rel" in
      CLAUDE.md)
        grep -q '@AGENTS.md' "$t" 2>/dev/null ||
          add note "$rel" "kept yours; add a line '@AGENTS.md' so Claude Code loads the shared rules"
        ;;
      Makefile)
        grep -q 'harness/yoke.mk' "$t" 2>/dev/null ||
          add note "$rel" "kept yours; add 'include harness/yoke.mk' at the END of it (so your default target stays first), or run: make -f harness/yoke.mk yoke-check"
        ;;
      *) cmp -s "$s" "$t" || add note "$rel" "kept yours (differs from the template)" ;;
    esac
    continue
  fi

  # AGENTS.md without --agents-block is never written, so its path needs no check.
  if [ "$action" = block ] && [ "$rel" = AGENTS.md ] && [ "$agents_block" = 0 ] && [ -f "$t" ]; then
    plan_block
    continue
  fi
  problem="$(path_problem "$rel")"
  if [ -n "$problem" ]; then
    conflict "$rel" "$problem"
    continue
  fi
  case "$action" in
    seed) add create "$rel" ;;
    own)
      if [ "$exists" = 0 ]; then
        add create "$rel"
      elif [ -f "$t" ] && cmp -s "$s" "$t"; then
        :
      else
        conflict "$rel" "exists and differs from Yoke's file"
      fi
      ;;
    json) plan_json ;;
    block) plan_block ;;
  esac
done <"$work/list"

bash "$here/link-skills.sh" --dry-run --names-from "$stage/.agents/skills" "$target" >"$work/links"
while read -r op p rest; do
  case "$op" in
    link) add link "$p" ;;
    keep) add note "$p" "$rest" ;;
  esac
done <"$work/links"

changes="$(grep -cvE '^(note|CONFLICT)' "$plan" || true)"
echo "Adopting Yoke $(git -C "$src" rev-parse --short HEAD) into $target"
awk -F'\t' '{ printf "  %-9s %s%s\n", $1, $2, ($3 != "" ? "  (" $3 ")" : "") }' "$plan"

if [ "$conflicts" -gt 0 ]; then
  echo "$conflicts conflict(s). Nothing was changed. Resolve them (rename or remove your file, or make it match) and rerun."
  exit 3
fi
if [ "$changes" = 0 ]; then
  echo "Already up to date: nothing to change."
  exit 0
fi
if [ "$mode" = plan ]; then
  echo "Dry run: nothing was changed. Rerun with --apply to make these $changes change(s)."
  exit 0
fi
[ -z "$(git -C "$target" status --porcelain)" ] ||
  die "$target has uncommitted changes. Commit or stash them first, so the adoption is one reviewable diff"

# ---------------------------------------------------------------- apply
# The record line is written before the file, so an interrupted run can still be undone.
run="$state/$(date -u +%Y%m%dT%H%M%SZ)-$$"
mkdir -p "$run/backup"
man="$run/manifest"
: >"$man"
while IFS=$'\t' read -r op rel _; do
  t="$target/$rel"
  c="$work/new/$rel"
  [ -f "$c" ] || c="$stage/$rel"
  case "$op" in
    create)
      printf 'created\t%s\t%s\n' "$rel" "$(hash_of "$c")" >>"$man"
      mkdir -p "$(dirname "$t")"
      cp -pP "$c" "$t"
      ;;
    merge | block)
      mkdir -p "$(dirname "$run/backup/$rel")"
      cp -p "$t" "$run/backup/$rel"
      printf 'modified\t%s\t%s\n' "$rel" "$(hash_of "$c")" >>"$man"
      cat "$c" >"$t"
      ;;
    link) printf 'created\t%s\t-\n' "$rel" >>"$man" ;;
  esac
done <"$plan"
bash "$here/link-skills.sh" --names-from "$stage/.agents/skills" "$target" >/dev/null

echo "Applied $changes change(s). Nothing was committed."
echo "Review:  git -C $target status && git -C $target diff"
echo "Undo:    $0 $target --undo"
echo "Then:    cd $target && make -f harness/yoke.mk yoke-setup   (turns on the milestone gate if you have no other git hooks)"
echo "Codex loads .codex/ only after you accept its trust prompt in that repository."
