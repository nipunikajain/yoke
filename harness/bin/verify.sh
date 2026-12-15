#!/usr/bin/env bash
# Produce verification evidence for a milestone, against one exact commit.
#
#   harness/bin/verify.sh run <MN> [--keep] [<commit>]   default commit: HEAD
#   harness/bin/verify.sh note <MN> <claim-id> <text>    record an INSPECTED result for a read claim
#   harness/bin/verify.sh close <MN>                     final integrity check; delete the checkout
#
# `run` clones the repository into a temporary directory at the commit, runs every `run`
# claim and checks every `artifact` claim listed for the milestone in docs/PLAN.md at that
# commit, and writes docs/verification/<MN>.md. It stays open (for exploratory checks inside
# the clone and for notes) when the milestone has `read` claims or --keep is given; otherwise
# it closes itself.
#
# What this does not do: it does not stop a command or a shell user from modifying files.
# It detects changes to tracked files in the clone and to non-documentation files in the
# source checkout. The evidence file holds exit codes and durations, never command output.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=harness/bin/lib-plan.sh
. "$here/lib-plan.sh"

usage() {
  sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 1
}

sub="${1:-}"
ms="${2:-}"
[ -n "$sub" ] && [ -n "$ms" ] || usage
[[ "$ms" =~ ^M[0-9]+$ ]] || die "milestone must look like M2, got '$ms'"
shift 2
command -v jq >/dev/null 2>&1 || die "jq is required"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE # always act on the repository we are standing in
root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not inside a git repository"
cd "$root"
state="$(git rev-parse --absolute-git-dir)/yoke-verify/$ms"
ev="docs/verification/$ms.md"

# Non-documentation state of the source checkout relative to the verified commit.
source_fingerprint() {
  {
    git diff "$1" -- . ':(exclude)docs' ':(exclude)README.md'
    git status --porcelain -- . ':(exclude)docs' ':(exclude)README.md'
  } | git hash-object --stdin
}

# clone_integrity <checkout> <sha>: print "ok" or the reason it is not.
clone_integrity() {
  if [ ! -d "$1/.git" ]; then
    echo "FAILED (the checkout is gone)"
  elif [ "$(git -C "$1" rev-parse HEAD 2>/dev/null)" != "$2" ]; then
    echo "FAILED (the checkout no longer points at the verified commit)"
  elif ! git -C "$1" diff --quiet HEAD -- 2>/dev/null; then
    echo "FAILED (tracked files in the checkout were modified)"
  else
    echo "ok"
  fi
}

write_evidence() { # write_evidence <integrity-after>
  mkdir -p "$(dirname "$ev")"
  {
    echo "# $ms verification"
    echo
    echo "Written by harness/bin/verify.sh. Do not edit by hand: the gate checks the digest."
    echo
    cat "$state/head"
    echo "Integrity-After: $1"
    echo
    echo "| Claim | Type | Requires | Result | Detail |"
    echo "| :- | :- | :- | :- | :- |"
    LC_ALL=C sort -t'C' -k2,2n "$state/rows"
    echo
    echo "VERIFIED: executed here and validated. RECORDED: provenance and artifact hashes checked,"
    echo "execution not reproduced. INSPECTED: read, not executed. FAILED: the check did not pass."
    echo
    echo "Limits: commands ran in a temporary clone that was checked for changes to tracked files"
    echo "before and after; shell access was not technically prevented from modifying anything."
    echo "The digest detects accidental edits of this file, not a deliberate recomputation."
  } >"$ev.tmp"
  echo "Digest: $(evidence_digest "$ev.tmp")" >>"$ev.tmp"
  mv "$ev.tmp" "$ev"
}

set_row() { # set_row <id> <type> <requires> <result> <detail>
  grep -v "^| $1 |" "$state/rows" >"$state/rows.tmp" || true
  printf '| %s | %s | %s | %s | %s |\n' "$1" "$2" "$3" "$4" "$5" >>"$state/rows.tmp"
  mv "$state/rows.tmp" "$state/rows"
}

do_close() {
  local co sha after src
  co="$(cat "$state/checkout")"
  sha="$(cat "$state/sha")"
  after="$(clone_integrity "$co" "$sha")"
  src="$(source_fingerprint "$sha")"
  if [ "$after" = ok ] && [ "$src" != "$(cat "$state/source")" ]; then
    after="FAILED (non-documentation files in the source checkout changed during verification)"
  fi
  write_evidence "$after"
  case "$co" in */yoke-verify.*/checkout) rm -rf "$(dirname "$co")" ;; esac
  rm -rf "$state"
  echo "closed: $ev (integrity after: $after)"
  [ "$after" = ok ]
}

case "$sub" in
  run)
    keep=0
    rev=HEAD
    for a in "$@"; do
      case "$a" in
        --keep) keep=1 ;;
        -*) usage ;;
        *) rev="$a" ;;
      esac
    done
    [ ! -e "$state" ] || die "a verification of $ms is still open. Finish it with: harness/bin/verify.sh close $ms"
    sha="$(git rev-parse --verify -q "$rev^{commit}")" || die "'$rev' is not a commit"

    tmp="$(mktemp -d "${TMPDIR:-/tmp}/yoke-verify.XXXXXX")"
    opened=0 # until the state directory exists, a failure removes the temporary directory
    trap 'if [ "$opened" = 0 ]; then rm -rf "$tmp" "$state"; fi' EXIT
    if git ls-files --error-unmatch "$ev" >/dev/null 2>&1; then
      echo "note: $ev is committed and will be rewritten. If you are only re-checking a finished milestone, put it back afterwards with: git restore $ev" >&2
    fi
    git show "$sha:docs/PLAN.md" >"$tmp/plan" 2>/dev/null || { rm -rf "$tmp"; die "docs/PLAN.md does not exist at $sha"; }
    plan_awk claims "$ms" <"$tmp/plan" >"$tmp/claims"
    if [ ! -s "$tmp/claims" ]; then
      rm -rf "$tmp"
      die "docs/PLAN.md at $sha defines no claims for $ms. Claims are written before implementation"
    fi
    problems="$(plan_validate "$tmp/claims")"
    if [ -n "$problems" ]; then
      rm -rf "$tmp"
      die "malformed claims for $ms in docs/PLAN.md at $sha:
$problems"
    fi
    if [ -n "$(git status --porcelain -- . ':(exclude)docs' ':(exclude)README.md')" ]; then
      echo "note: verifying commit $(git rev-parse --short "$sha"); uncommitted changes are not part of it" >&2
    fi

    co="$tmp/checkout"
    git clone -q --no-hardlinks "$root" "$co"
    git -C "$co" checkout -q --detach "$sha" 2>/dev/null || { rm -rf "$tmp"; die "$sha is not reachable from a branch or HEAD, so it cannot be cloned"; }
    git -C "$co" remote remove origin
    before="$(clone_integrity "$co" "$sha")"
    if [ "$before" = ok ] && [ -n "$(git -C "$co" status --porcelain)" ]; then before="FAILED (the fresh checkout is not clean)"; fi
    [ "$before" = ok ] || { rm -rf "$tmp"; die "integrity before verification: $before"; }

    mkdir -p "$state"
    echo "$co" >"$state/checkout"
    echo "$sha" >"$state/sha"
    source_fingerprint "$sha" >"$state/source"
    cp "$tmp/claims" "$state/claims"
    : >"$state/rows"
    {
      echo "Verified-Commit: $sha"
      echo "Verified-Tree: $(git rev-parse "$sha^{tree}")"
      echo "Date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
      echo "Platform: $(uname -s) $(uname -m); bash ${BASH_VERSION%%(*}; $(git --version)"
      echo "Checkout: temporary clone detached at the commit, remote removed, deleted on close"
      echo "Integrity-Before: ok"
    } >"$state/head"
    opened=1

    run_in_clone() { # run_in_clone <command>; sets RC and SECS
      local t0
      t0="$(date +%s)"
      set +e
      (cd "$co" && bash -c "$1") >"$tmp/log" 2>&1 </dev/null
      RC=$?
      set -e
      SECS=$(($(date +%s) - t0))
    }

    check_artifact() { # sets RESULT and DETAIL
      local pf="$co/$prov" pc n path want file
      RESULT=FAILED
      case "$prov" in /* | *..*)
        DETAIL="unsafe provenance path"
        return
        ;;
      esac
      # It must be a regular file in the verified commit itself, not a link to somewhere else.
      case "$(git -C "$co" ls-tree "$sha" -- "$prov" | awk '{print $1}')" in 100644 | 100755) ;; *) pf="" ;; esac
      if [ -z "$pf" ] || [ ! -f "$pf" ]; then
        DETAIL="provenance file is not in the verified commit"
        return
      fi
      if ! jq -e --arg id "$id" '
          type == "object" and .claim == $id
          and (.command | type == "string" and length > 0)
          and (.commit | type == "string" and test("^[0-9a-f]{40}$"))
          and (.started | type == "string" and length > 0)
          and (.ended | type == "string" and length > 0)
          and .exit_code == 0
          and (.runner | type == "string" and length > 0)
          and (.artifacts | type == "array" and length > 0)
          and all(.artifacts[]; (.path | type == "string" and length > 0) and (.sha256 | type == "string" and test("^[0-9a-f]{64}$")))
        ' "$pf" >/dev/null 2>&1; then
        DETAIL="provenance is incomplete (needs claim, command, commit, started, ended, exit_code 0, runner, artifacts with sha256)"
        return
      fi
      pc="$(jq -r .commit "$pf")"
      if ! git -C "$co" merge-base --is-ancestor "$pc" "$sha" 2>/dev/null; then
        DETAIL="the run's commit is neither the verified commit nor an ancestor of it"
        return
      fi
      n=0
      while IFS=$'\t' read -r path want; do
        case "$path" in /* | *..*)
          DETAIL="unsafe artifact path"
          return
          ;;
        esac
        file="$co/$path"
        if [ ! -f "$file" ] && [ -f "$root/$path" ]; then
          # An untracked raw output: take it from the source checkout, after its hash matches.
          if [ "$(sha256_of "$root/$path")" != "$want" ]; then
            DETAIL="artifact hash mismatch"
            return
          fi
          mkdir -p "$(dirname "$file")"
          cp "$root/$path" "$file"
        fi
        if [ ! -f "$file" ] || [ -L "$file" ]; then
          DETAIL="an artifact is missing or is not a regular file"
          return
        fi
        if [ "$(sha256_of "$file")" != "$want" ]; then
          DETAIL="artifact hash mismatch"
          return
        fi
        n=$((n + 1))
      done <<EOF
$(jq -r '.artifacts[] | [.path, .sha256] | @tsv' "$pf")
EOF
      RESULT=RECORDED
      DETAIL="provenance complete and $n artifact hash(es) match; run at $(git -C "$co" rev-parse --short "$pc"), not re-executed here"
      if [ -n "$command" ]; then
        run_in_clone "$command"
        if [ "$RC" = 0 ]; then
          RESULT=VERIFIED
          DETAIL="$n artifact hash(es) match and the recomputation exited 0 in ${SECS}s; the original run was not repeated"
        else
          RESULT=FAILED
          DETAIL="artifact hashes match but the recomputation exited $RC"
          echo "claim $id: recomputation failed (exit $RC). Last lines:" >&2
          tail -20 "$tmp/log" >&2
        fi
      fi
    }

    failed=0
    reads=0
    while IFS="$US" read -r id type req command prov; do
      case "$type" in
        run)
          run_in_clone "$command"
          if [ "$RC" = 0 ]; then
            RESULT=VERIFIED
            DETAIL="exit 0 in ${SECS}s"
          else
            RESULT=FAILED
            DETAIL="exit $RC in ${SECS}s"
            echo "claim $id failed (exit $RC). Last lines:" >&2
            tail -20 "$tmp/log" >&2
          fi
          ;;
        artifact) check_artifact ;;
        read)
          reads=$((reads + 1))
          continue
          ;;
      esac
      [ "$RESULT" != FAILED ] || failed=$((failed + 1))
      set_row "$id" "$type" "$req" "$RESULT" "$DETAIL"
      echo "$RESULT  $id  $DETAIL"
    done <"$state/claims"
    rm -f "$tmp/log" "$tmp/plan" "$tmp/claims"

    if [ "$reads" = 0 ] && [ "$keep" = 0 ]; then
      do_close || failed=$((failed + 1))
    else
      write_evidence "pending (verification still open)"
      echo "open: $reads read claim(s) to record. Explore in $co"
      echo "  record each: harness/bin/verify.sh note $ms <claim-id> \"<what you checked>\""
      echo "  then:        harness/bin/verify.sh close $ms"
    fi
    [ "$failed" = 0 ]
    ;;

  note)
    id="${1:-}"
    text="${2:-}"
    [ -n "$id" ] && [ -n "$text" ] && [ $# -eq 2 ] || usage
    [ -d "$state" ] || die "no open verification of $ms. Start one with: harness/bin/verify.sh run $ms"
    [[ "$id" =~ ^M[0-9]+-C[0-9]+$ ]] || die "'$id' is not a claim ID (it looks like M2-C3)"
    line="$(awk -F"$US" -v id="$id" '$1 == id' "$state/claims")"
    [ -n "$line" ] || die "$id is not a claim of $ms in docs/PLAN.md at the verified commit"
    IFS="$US" read -r _ type req _ _ <<EOF
$line
EOF
    [ "$type" = read ] ||
      die "$id is a $type claim: its evidence comes only from execution, and a note cannot stand in for it"
    text="$(printf '%s' "$text" | tr '\n\r\t|' '   /' | cut -c1-300)"
    set_row "$id" "$type" "$req" INSPECTED "$text"
    write_evidence "pending (verification still open)"
    echo "INSPECTED  $id"
    ;;

  close)
    [ -d "$state" ] || die "no open verification of $ms"
    do_close
    ;;

  *) usage ;;
esac
