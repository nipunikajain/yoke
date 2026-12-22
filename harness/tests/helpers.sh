#!/usr/bin/env bash
# Helpers for harness/tests. Sourced by run.sh.

# Hermetic git: ignore the developer's global config, hooks and identity.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=tester@example.invalid
export GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=tester@example.invalid

fail() {
  echo "assertion failed: $*" >&2
  exit 1
}
assert_eq() { [ "$1" = "$2" ] || fail "${3:-values differ}: expected [$2], got [$1]"; }
assert_exists() { [ -e "$1" ] || [ -L "$1" ] || fail "expected $1 to exist"; }
assert_missing() { if [ -e "$1" ] || [ -L "$1" ]; then fail "expected $1 not to exist"; fi; }
assert_grep() { grep -q -- "$1" "$2" || fail "expected '$1' in $2: $(cat "$2")"; }

# run_rc <cmd...>: run without tripping `set -e`; exit code in $RC, output in $T/out and $T/err.
run_rc() {
  set +e
  "$@" >"$T/out" 2>"$T/err"
  RC=$?
  set -e
}

# A hook payload as Claude Code sends it for a shell command.
payload() { jq -cn --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c}}'; }

# Content fingerprint of a tree, ignoring .git: path plus blob hash or symlink target.
snapshot() {
  (cd "$1" && find . -path ./.git -prune -o \( -type f -o -type l -o -type d -empty \) -print | LC_ALL=C sort |
    while IFS= read -r f; do
      if [ -L "$f" ]; then
        printf '%s -> %s\n' "$f" "$(readlink "$f")"
      elif [ -d "$f" ]; then
        printf '%s (empty directory)\n' "$f"
      else
        printf '%s %s\n' "$f" "$(git hash-object "$f")"
      fi
    done)
}

# A PATH with everything from /bin and /usr/bin except jq, to prove fail-closed behaviour.
nojq_path() {
  local d="$T/nojq"
  mkdir -p "$d"
  ln -s /bin/* /usr/bin/* "$d/" 2>/dev/null || true
  ln -sf "$(command -v git)" "$d/git"
  ln -sf "$(command -v make)" "$d/make"
  rm -f "$d/jq"
  echo "$d"
}

# mk_source: a committed copy of the working tree (tracked and untracked, not ignored) at
# $T/src. The install scripts read HEAD, so tests exercise the code as it is on disk now.
mk_source() {
  local d="$T/src" f
  mkdir -p "$d"
  (cd "$REPO" && git ls-files -co --exclude-standard -z) |
    while IFS= read -r -d '' f; do
      if [ -e "$REPO/$f" ] || [ -L "$REPO/$f" ]; then
        mkdir -p "$d/$(dirname "$f")"
        cp -pP "$REPO/$f" "$d/$f"
      fi
    done
  git -C "$d" init -q -b main
  git -C "$d" add -A
  git -C "$d" commit -q -m "source snapshot"
}

# mk_target: an existing repository with its own instructions, settings, skill and Makefile.
mk_target() {
  local d="$T/target"
  mkdir -p "$d/.claude/skills/mine" "$d/src"
  printf '# My rules\n\nBe kind.\n' >"$d/AGENTS.md"
  printf '# mine\n' >"$d/README.md"
  printf 'all:\n\t@echo mine\n' >"$d/Makefile"
  printf 'node_modules/\n' >"$d/.gitignore"
  printf 'print("hi")\n' >"$d/src/app.py"
  printf -- '---\nname: mine\ndescription: my skill\n---\nhello\n' >"$d/.claude/skills/mine/SKILL.md"
  cat >"$d/.claude/settings.json" <<'JSON'
{"permissions":{"allow":["Bash(npm test)"]},
 "hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"./my-hook.sh"}]}]}}
JSON
  git -C "$d" init -q -b main
  git -C "$d" add -A
  git -C "$d" commit -q -m "existing project"
}

# mk_empty_target: a repository with one unrelated file and nothing agent-related.
mk_empty_target() {
  local d="$T/target"
  mkdir -p "$d"
  printf 'x\n' >"$d/file.txt"
  git -C "$d" init -q -b main
  git -C "$d" add -A
  git -C "$d" commit -q -m "existing project"
}

commit_all() {
  git -C "$1" add -A
  git -C "$1" commit -q -m "${2:-checkpoint}"
}

# ---- milestone flow helpers

# write_plan <repo> <M0-status> [extra claim rows...]: a PLAN.md with two milestones and
# claims for M0. Extra arguments are appended to the claims table as rows.
write_plan() {
  local d="$1" st="$2"
  shift 2
  mkdir -p "$d/docs"
  {
    printf '# Plan\n\nStatus: APPROVED by the owner\n\n## Milestones\n\n'
    printf '| ID | Name | Status | Done when |\n| :- | :- | :- | :- |\n'
    printf '| M0 | Foundation | %s | the tool runs |\n| M1 | Next | todo | later |\n\n' "$st"
    printf '### Claims: M0\n\n'
    printf '| Claim | Type | Requires | Acceptance criteria | Command | Provenance |\n| :- | :- | :- | :- | :- | :- |\n'
    printf '| M0-C1 | run | VERIFIED | the tool runs | `bash src/tool.sh` | — |\n'
    for row in "$@"; do printf '%s\n' "$row"; done
    printf '\n### Claim changes\n\n'
    printf '| Change | Date | Claim | What changed and why | Approved by |\n| :- | :- | :- | :- | :- |\n'
  } >"$d/docs/PLAN.md"
}

READ_CLAIM='| M0-C2 | read | INSPECTED | the docs are honest | — | — |'

set_status() { # set_status <repo> <MN> <status>
  awk -v m="$2" -v s="$3" -F'|' 'BEGIN { OFS = "|" } $2 == " " m " " { $4 = " " s " " } { print }' \
    "$1/docs/PLAN.md" >"$1/docs/PLAN.md.tmp"
  mv "$1/docs/PLAN.md.tmp" "$1/docs/PLAN.md"
}

# mk_project [extra claim rows...]: $P is a bootstrapped project with the gate installed,
# an approved plan and one committed implementation file.
mk_project() {
  mk_source
  "$T/src/harness/bin/new-project.sh" proj "$T" >/dev/null 2>&1
  P="$T/proj"
  write_plan "$P" "in progress" "$@"
  mkdir -p "$P/src"
  printf 'echo ok\n' >"$P/src/tool.sh"
  commit_all "$P" "Add the plan and the tool"
}

# verify_m0: run the verification of M0 at HEAD, note the read claim if there is one, close.
verify_m0() {
  (
    cd "$P"
    harness/bin/verify.sh run M0 >"$T/verify.out" 2>&1 || true
    if grep -q '^| M0-C2 | read ' docs/PLAN.md; then
      harness/bin/verify.sh note M0 M0-C2 "read the docs against the code" >/dev/null
    fi
    if [ -d "$(git rev-parse --git-path yoke-verify)/M0" ]; then
      harness/bin/verify.sh close M0 >>"$T/verify.out" 2>&1 || true
    fi
  )
}

# stage_completion: everything a completion commit of M0 needs except the commit itself.
stage_completion() {
  mkdir -p "$P/docs/walkthroughs"
  printf '# M0\n\nWhat was built.\n' >"$P/docs/walkthroughs/M0-foundation.md"
  set_status "$P" M0 done
  git -C "$P" add -A
}

# commit_rc <args...>: git commit in $P through the real hook; exit code in $RC.
commit_rc() { run_rc git -C "$P" commit -q "$@"; }
DONE_MSG="Complete the foundation

Milestone: M0"

# fake_evidence <result-for-C1> [more rows...]: a hand-made evidence file with a VALID digest,
# to test the gate independently of verify.sh.
fake_evidence() {
  local f="$P/docs/verification/M0.md" r="$1" sha
  shift
  sha="$(git -C "$P" rev-parse HEAD)"
  mkdir -p "$P/docs/verification"
  {
    printf 'Verified-Commit: %s\nVerified-Tree: %s\nIntegrity-Before: ok\nIntegrity-After: ok\n\n' "$sha" "$(git -C "$P" rev-parse 'HEAD^{tree}')"
    printf '| Claim | Type | Requires | Result | Detail |\n| :- | :- | :- | :- | :- |\n'
    printf '| M0-C1 | run | VERIFIED | %s | hand-made |\n' "$r"
    for row in "$@"; do printf '%s\n' "$row"; done
  } >"$f"
  (
    . "$T/src/harness/bin/lib-plan.sh"
    echo "Digest: $(evidence_digest "$f")" >>"$f"
  )
}
