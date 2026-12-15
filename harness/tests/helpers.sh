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
