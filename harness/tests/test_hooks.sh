#!/usr/bin/env bash
# Regression tests for audit finding H4: PreToolUse hooks must fail closed.

H="$REPO/harness/hooks"

hook_rc() { # hook_rc <hook> <stdin-file> [PATH]
  set +e
  PATH="${3:-$PATH}" "$H/$1" <"$2" >/dev/null 2>"$T/err"
  RC=$?
  set -e
}

test_hooks_block_dangerous_baseline() {
  payload 'rm -rf /' >"$T/p"
  hook_rc block-dangerous.sh "$T/p"
  assert_eq "$RC" 2 "root delete"
  payload 'ls -la' >"$T/p"
  hook_rc block-dangerous.sh "$T/p"
  assert_eq "$RC" 0 "harmless command"
}

test_hooks_fail_closed_without_jq() {
  local p
  p="$(nojq_path)"
  payload 'ls -la' >"$T/p"
  hook_rc block-dangerous.sh "$T/p" "$p"
  assert_eq "$RC" 2 "block-dangerous without jq"
  assert_grep 'jq is not installed' "$T/err"
  hook_rc commit-gate.sh "$T/p" "$p"
  assert_eq "$RC" 2 "commit-gate without jq"
  assert_grep 'jq is not installed' "$T/err"
}

test_hooks_fail_closed_on_unparseable_payload() {
  local h
  for h in block-dangerous.sh commit-gate.sh; do
    printf '{not json' >"$T/p"
    hook_rc "$h" "$T/p"
    assert_eq "$RC" 2 "$h malformed JSON"
    : >"$T/p"
    hook_rc "$h" "$T/p"
    assert_eq "$RC" 2 "$h empty payload"
    printf '"just a string"' >"$T/p"
    hook_rc "$h" "$T/p"
    assert_eq "$RC" 2 "$h non-object payload"
  done
}

test_hooks_payload_without_command_is_allowed() {
  printf '{"tool_name":"Bash","tool_input":{}}' >"$T/p"
  hook_rc block-dangerous.sh "$T/p"
  assert_eq "$RC" 0 "no command"
  hook_rc commit-gate.sh "$T/p"
  assert_eq "$RC" 0 "no command"
}

test_hooks_read_array_shaped_commands() {
  printf '{"tool_name":"shell","tool_input":{"command":["bash","-lc","git reset --hard"]}}' >"$T/p"
  hook_rc block-dangerous.sh "$T/p"
  assert_eq "$RC" 2 "array-shaped destructive command"
  git init -q -b main "$T/repo"
  printf '{"tool_name":"shell","tool_input":{"command":["bash","-lc","git commit -m \\"M1: x\\""]}}' >"$T/p"
  (cd "$T/repo" && hook_rc commit-gate.sh "$T/p" && assert_eq "$RC" 2 "array-shaped milestone commit")
}

test_hooks_commit_gate_baseline() {
  git init -q -b main "$T/repo"
  cd "$T/repo"
  payload 'git commit -m "fix typo"' >"$T/p"
  hook_rc commit-gate.sh "$T/p"
  assert_eq "$RC" 0 "ordinary commit"
  payload 'git commit -m "M1: bench works"' >"$T/p"
  hook_rc commit-gate.sh "$T/p"
  assert_eq "$RC" 2 "milestone commit without evidence"
}
