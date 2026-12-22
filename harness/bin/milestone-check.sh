#!/usr/bin/env bash
# The milestone gate. Deterministic checks on what is being committed, not on command text.
#
#   harness/bin/milestone-check.sh commit-msg <message-file>   called by the git commit-msg hook
#   harness/bin/milestone-check.sh --audit [<rev>]              check history up to rev (default HEAD)
#
# A completion commit carries the trailer "Milestone: MN". It must contain valid evidence
# from harness/bin/verify.sh for a commit that is a parent or an ancestor, differ from that
# commit only under docs/ and in README.md, satisfy every claim at its required level, and
# include the walkthrough and the PLAN status "done". A commit that marks a milestone done or
# touches its evidence without the trailer is rejected, and so is a changed or removed claim
# row without a justified "Claim changes" entry.
#
# This is a consistency control, not a security boundary. `git commit --no-verify` skips a
# local hook, and the hook cannot tell an --amend from a new commit. The audit checks every
# commit made since the gate was introduced and finds those afterwards.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=harness/bin/lib-plan.sh
. "$here/lib-plan.sh"

bad=0
ctx=""
err() {
  echo "milestone gate: ${ctx}$*" >&2
  bad=1
}
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
EMPTY_TREE="$(git hash-object -t tree /dev/null)"
GATE=harness/bin/milestone-check.sh

# Paths are printed raw (no quoting of non-ASCII names) and renames are never folded, so a
# file that leaves its place always shows up under its old path.
G() { git -c core.quotePath=false "$@"; }
changed_paths() { G diff --no-renames --name-only "$@"; }

# show <tree-ish> <path>: print a file from a tree; fails if it is not there.
show() { git cat-file -p "$1:$2" 2>/dev/null; }
plan_of() { show "$1" docs/PLAN.md || true; }
tree_of() { if [ -n "$1" ]; then git rev-parse "$1^{tree}"; else echo "$EMPTY_TREE"; fi; }

# not_in <a> <b>: lines of b that are not lines of a. Correct when either file is empty.
not_in() {
  awk -v af="$1" 'BEGIN { while ((getline l < af) > 0) seen[l] = 1 } !($0 in seen)' "$2"
}

# trailers <message-file>: milestones named in the message's trailer block.
# Only the message's last paragraph is its trailer block, as git defines it.
trailers() {
  tr -d '\r' <"$1" | sed -e '/^# -\{8,\} >8 -\{8,\}/,$d' -e '/^#/d' >"$tmp/msg.clean"
  git interpret-trailers --parse --no-divider <"$tmp/msg.clean" >"$tmp/msg.trailers" 2>/dev/null ||
    die "milestone gate: 'git interpret-trailers --parse --no-divider' failed; git 2.17 or newer is required"
  sed -n 's/^Milestone:[ ]*\(M[0-9][0-9]*\)[ ]*$/\1/p' "$tmp/msg.trailers" | LC_ALL=C sort -u
}

# facts <parent-tree> <tree>: what this snapshot does relative to one parent, one per line.
#   trailer MN     marks MN done, or touches its evidence file in any way
#   badstatus MN   gives MN a status that starts with "done" but is neither allowed form
facts() {
  plan_of "$1" | plan_awk status >"$tmp/st.old"
  plan_of "$2" | plan_awk status >"$tmp/st.new"
  awk -F"$US" -v oldf="$tmp/st.old" '
    BEGIN { while ((getline l < oldf) > 0) { split(l, a, FS); old[a[1]] = a[2] } }
    $2 == old[$1] { next }
    $2 == "done" { print "trailer " $1; next }
    $2 ~ /^done/ && $2 != "done (pre-gate)" { print "badstatus " $1 }' "$tmp/st.new"
  changed_paths "$1" "$2" -- docs/verification |
    sed -n 's|^docs/verification/\(M[0-9][0-9]*\)\.md$|trailer \1|p'

}

# claim_facts <tree> <parent-tree>...: a claim row that differs from every parent needs a
# ledger row that is in no parent, naming it, with a reason and an approver.
#   claim ID    no such ledger row
#   ledger ID   such a row exists but lacks a reason or an approver
claim_facts() {
  local T="$1" pt id found np=0
  shift
  plan_of "$T" | plan_awk rows >"$tmp/rows.new"
  plan_of "$T" | plan_awk ledger >"$tmp/led.new"
  : >"$tmp/ids.all"
  : >"$tmp/led.union"
  for pt in "$@"; do
    np=$((np + 1))
    plan_of "$pt" | plan_awk rows >"$tmp/rows.old"
    not_in "$tmp/rows.new" "$tmp/rows.old" | awk -F'|' '{ gsub(/ /, "", $2); print $2 }' | LC_ALL=C sort -u >>"$tmp/ids.all"
    plan_of "$pt" | plan_awk ledger >>"$tmp/led.union"
  done
  LC_ALL=C sort "$tmp/ids.all" | uniq -c | awk -v n="$np" '$1 == n { print $2 }' >"$tmp/changed"
  not_in "$tmp/led.union" "$tmp/led.new" >"$tmp/led.added"
  while read -r id; do
    found="$(awk -F"$US" -v id="$id" '
      { n = split($2, w, /[^A-Za-z0-9-]+/); for (i = 1; i <= n; i++) if (w[i] == id) { if ($3 != "" && $4 != "") full = 1; else part = 1 } }
      END { print (full ? "full" : (part ? "part" : "none")) }' "$tmp/led.added")"
    case "$found" in
      none) echo "claim $id" ;;
      part) echo "ledger $id" ;;
    esac
  done <"$tmp/changed"
}

# check_completion <MN> <tree> <parent-commit>...: every requirement on a completion commit.
check_completion() {
  local ms="$1" T="$2" V id type req cmd prov res wt n outside p ok problems
  shift 2
  if ! show "$T" "docs/verification/$ms.md" >"$tmp/ev"; then
    err "$ms: docs/verification/$ms.md is not in this commit. Produce it with: harness/bin/verify.sh run $ms"
    return 0
  fi
  V="$(sed -n 's/^Verified-Commit: \([0-9a-f]\{40\}\)$/\1/p' "$tmp/ev" | head -1)"
  if [ -z "$V" ] || ! git cat-file -e "$V^{commit}" 2>/dev/null; then
    err "$ms: the evidence does not name a commit in this repository (Verified-Commit)"
    return 0
  fi
  ok=0
  for p in "$@"; do
    if git merge-base --is-ancestor "$V" "$p" 2>/dev/null; then ok=1; fi
  done
  if [ "$ok" = 0 ]; then
    err "$ms: the verified commit ${V:0:7} is not this commit's parent or an ancestor of it"
    return 0
  fi
  [ "$(sed -n 's/^Digest: //p' "$tmp/ev" | tail -1)" = "$(evidence_digest "$tmp/ev")" ] ||
    err "$ms: the evidence file was edited after harness/bin/verify.sh wrote it (digest mismatch). Run the verification again"
  [ "$(sed -n 's/^Verified-Tree: //p' "$tmp/ev")" = "$(git rev-parse "$V^{tree}")" ] ||
    err "$ms: the evidence names a tree that is not the verified commit's"
  if ! grep -qx 'Integrity-Before: ok' "$tmp/ev" || ! grep -qx 'Integrity-After: ok' "$tmp/ev"; then
    err "$ms: the evidence does not show both integrity checks as ok (is the verification still open? run: harness/bin/verify.sh close $ms)"
  fi

  outside="$(changed_paths "$V" "$T" | grep -vE '^(docs/|README\.md$)' || true)"
  if [ -n "$outside" ]; then
    n="$(printf '%s\n' "$outside" | wc -l | tr -d ' ')"
    err "$ms: $n file(s) outside docs/ and README.md differ from the verified commit ${V:0:7}, for example $(printf '%s\n' "$outside" | head -1). Commit implementation changes first, then verify that commit"
  fi

  plan_of "$T" | plan_awk claims "$ms" >"$tmp/claims"
  if [ ! -s "$tmp/claims" ]; then
    err "$ms: docs/PLAN.md defines no claims for it"
    return 0
  fi
  problems="$(plan_validate "$tmp/claims")"
  [ -z "$problems" ] || err "$ms: malformed claims in docs/PLAN.md: $(printf '%s' "$problems" | tr '\n' ';')"
  plan_of "$T" | plan_awk rows "$ms" >"$tmp/rows.T"
  plan_of "$V" | plan_awk rows "$ms" >"$tmp/rows.V"
  cmp -s "$tmp/rows.T" "$tmp/rows.V" ||
    err "$ms: its claims differ from those at the verified commit ${V:0:7}. Claims cannot change in a completion commit; verify again after changing them"

  while IFS="$US" read -r id type req cmd prov; do
    res="$(awk -F'|' -v id="$id" '{ c = $2; gsub(/ /, "", c) } c == id { r = $5; gsub(/ /, "", r); print r }' "$tmp/ev")"
    if [ -z "$res" ]; then
      err "$id: no evidence (requires $req)"
    elif [ "$(printf '%s\n' "$res" | wc -l | tr -d ' ')" != 1 ]; then
      err "$id: the evidence has more than one row for it"
    elif [ "$res" = FAILED ]; then
      err "$id: the evidence says FAILED"
    elif [ "$(level_rank "$res")" -lt "$(level_rank "$req")" ] || [ "$(level_rank "$req")" = 0 ]; then
      err "$id requires $req but the evidence is $res"
    fi
  done <"$tmp/claims"

  wt="$(G ls-tree -r --name-only "$T" -- docs/walkthroughs | grep -E "^docs/walkthroughs/$ms-.*\.md$" | head -1 || true)"
  if [ -z "$wt" ]; then
    err "$ms: no docs/walkthroughs/$ms-*.md in this commit"
  elif ! show "$T" "$wt" | grep -q '[^[:space:]]'; then
    err "$ms: $wt is empty"
  fi
  [ "$(plan_of "$T" | plan_awk status "$ms" | cut -d"$US" -f2)" = done ] ||
    err "$ms: docs/PLAN.md does not give it the status 'done'"
}

# check_snapshot <tree> <message-file> <parent-commit>...
# With several parents (a merge), only what differs from every parent belongs to this commit.
check_snapshot() {
  local T="$1" msg="$2" p pt kind what np=0 ptrees=""
  shift 2
  trailers "$msg" >"$tmp/trailers"
  for p in "$@"; do ptrees="$ptrees $(tree_of "$p")"; done
  [ -n "$ptrees" ] || ptrees="$EMPTY_TREE" # a root commit is compared with nothing
  : >"$tmp/facts.all"
  for pt in $ptrees; do
    np=$((np + 1))
    facts "$pt" "$T" | LC_ALL=C sort -u >>"$tmp/facts.all"
  done
  LC_ALL=C sort "$tmp/facts.all" | uniq -c | awk -v n="$np" '$1 == n { print $2, $3 }' >"$tmp/facts"
  # shellcheck disable=SC2086
  claim_facts "$T" $ptrees >>"$tmp/facts"
  while read -r kind what; do
    case "$kind" in
      trailer)
        grep -qx "$what" "$tmp/trailers" ||
          err "this commit marks $what done or touches docs/verification/$what.md, so its message needs the trailer line 'Milestone: $what' in its last paragraph, together with any other trailers. If this is not the completion commit, leave those out of it (git restore --staged docs/verification/$what.md). An evidence file is never deleted or replaced by hand"
        ;;
      badstatus) err "$what: a finished milestone's status in docs/PLAN.md must be exactly 'done' ('done (pre-gate)' only for one finished before the gate existed)" ;;
      claim) err "claim $what was changed or removed. Add a row to the 'Claim changes' table in docs/PLAN.md, in this commit, naming $what and saying what changed and why" ;;
      ledger) err "the 'Claim changes' row for $what needs both a reason ('What changed and why') and an approver ('Approved by')" ;;
    esac
  done <"$tmp/facts"
  while read -r what; do
    check_completion "$what" "$T" "$@"
  done <"$tmp/trailers"
}

has_gate() { git cat-file -e "$1:$GATE" 2>/dev/null; }

case "${1:-}" in
  commit-msg)
    msg="${2:?usage: milestone-check.sh commit-msg <message-file>}"
    T="$(git write-tree)" # the index being committed, including -a and pathspec commits
    parents=""
    if git rev-parse --verify -q HEAD >/dev/null; then parents="$(git rev-parse HEAD)"; fi
    mh="$(git rev-parse --git-path MERGE_HEAD)"
    if [ -f "$mh" ]; then parents="$parents $(tr '\n' ' ' <"$mh")"; fi
    # shellcheck disable=SC2086
    check_snapshot "$T" "$msg" $parents
    if [ "$bad" != 0 ]; then
      echo "milestone gate: commit rejected. See the milestone flow in AGENTS.md." >&2
      exit 1
    fi
    ;;

  --audit)
    end="${2:-HEAD}"
    if ! git rev-parse --verify -q "$end^{commit}" >/dev/null; then
      echo "audit: '$end' is not a commit in this repository" >&2
      exit 1
    fi
    if [ "$(git rev-parse --is-shallow-repository 2>/dev/null)" = true ]; then
      echo "audit: this is a shallow clone, so history cannot be checked. Fetch full history first (git fetch --unshallow)" >&2
      exit 1
    fi
    if ! has_gate "$end"; then
      echo "audit: the gate is not committed at $end; nothing to audit"
      exit 0
    fi
    checked=0
    completions=""
    # A commit is checked if the gate existed in one of its parents, which is when the hook
    # could have run. Commits from before the gate, and commits on merged branches that never
    # had it, are left alone; the merge that brings them in is checked.
    plan_of "$end" | plan_awk exceptions >"$tmp/exceptions"
    for c in $(git rev-list --reverse "$end"); do
      parents="$(git rev-list --parents -n 1 "$c" | cut -d' ' -f2-)"
      [ "$parents" != "$c" ] || parents=""
      gated=0
      for p in $parents; do
        if has_gate "$p"; then gated=1; fi
      done
      [ "$gated" = 1 ] || continue
      ctx="commit $(git rev-parse --short "$c"): "
      git log -1 --format=%B "$c" >"$tmp/msg"
      checked=$((checked + 1))
      # A commit the owner has listed under "Audit exceptions" is reported, not checked.
      why="$(awk -F"$US" -v c="$c" 'length($1) >= 7 && index(c, $1) == 1 && $2 != "" && $3 != "" { print $2 " (approved by " $3 ")"; exit }' "$tmp/exceptions")"
      if [ -n "$why" ]; then
        echo "audit: note: ${ctx}listed under 'Audit exceptions': $why; reported, not checked"
        trailers "$tmp/msg" >"$tmp/trailers"
      else
        has_gate "$c" || err "removes $GATE, which turns the gate off"
        # shellcheck disable=SC2086
        check_snapshot "$(git rev-parse "$c^{tree}")" "$tmp/msg" $parents
      fi
      completions="$completions $(tr '\n' ' ' <"$tmp/trailers")"
    done
    ctx=""
    plan_of "$end" | plan_awk status >"$tmp/st"
    if [ ! -s "$tmp/st" ] && [ -n "$(plan_of "$end" | plan_awk rows)" ]; then
      err "docs/PLAN.md has claims but no milestone table with 'ID' and 'Status' columns, so no status can be checked"
    fi
    while IFS="$US" read -r m st; do
      case "$st" in
        done)
          case " $completions " in
            *" $m "*) ;;
            *) err "$m is marked done in docs/PLAN.md but no commit made under the gate carries 'Milestone: $m'. (If it was finished before the gate existed, its status is 'done (pre-gate)'.)" ;;
          esac
          show "$end" "docs/verification/$m.md" >/dev/null || err "$m is marked done but docs/verification/$m.md no longer exists"
          ;;
        "done (pre-gate)") echo "audit: note: $m has status 'done (pre-gate)'; it is reported, not checked" ;;
        done*) err "$m: status '$st' is not allowed; a finished milestone's status is exactly 'done'" ;;
      esac
    done <"$tmp/st"
    if [ "$bad" != 0 ]; then
      echo "audit: FAILED ($checked commit(s) checked)" >&2
      exit 1
    fi
    echo "audit: ok ($checked commit(s) checked)"
    ;;

  *)
    sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//' >&2
    exit 1
    ;;
esac
