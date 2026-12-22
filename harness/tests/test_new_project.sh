#!/usr/bin/env bash
# Regression tests for audit findings P1, P3 and I4: bootstrap of a new project.

new_project() { "$T/src/harness/bin/new-project.sh" "$@"; }

test_new_copies_only_committed_allowlisted_files() {
  mk_source
  # Committed project state that is not on the allowlist:
  printf 'handoff\n' >"$T/src/docs/HANDOFF.md"
  printf 'log\n' >"$T/src/docs/LOG.md"
  mkdir -p "$T/src/experiments/2026-01-x"
  printf 'cfg\n' >"$T/src/experiments/2026-01-x/config.yaml"
  commit_all "$T/src"
  # Untracked, ignored and uncommitted content:
  printf 'API_KEY=not-a-real-key\n' >"$T/src/.env"
  printf '{}\n' >"$T/src/.claude/settings.local.json"
  printf 'echo untracked\n' >"$T/src/harness/hooks/untracked.sh"
  printf '\nUNCOMMITTED EDIT\n' >>"$T/src/harness/hooks/session-start.sh"

  mkdir "$T/dest"
  new_project proj "$T/dest" >/dev/null 2>&1
  local p="$T/dest/proj"
  assert_missing "$p/.env"
  assert_missing "$p/.claude/settings.local.json"
  assert_missing "$p/harness/hooks/untracked.sh"
  assert_missing "$p/docs/HANDOFF.md"
  assert_missing "$p/docs/LOG.md"
  assert_missing "$p/docs/PLAN.md"
  assert_missing "$p/experiments/2026-01-x"
  if grep -q 'UNCOMMITTED EDIT' "$p/harness/hooks/session-start.sh"; then fail "uncommitted edit was copied"; fi
  assert_exists "$p/AGENTS.md"
  assert_exists "$p/harness/dist.manifest"
  assert_exists "$p/experiments/README.md"
  [ -x "$p/harness/hooks/block-dangerous.sh" ] || fail "hook not executable"
}

test_new_project_is_a_clean_committed_repo() {
  mk_source
  mkdir "$T/dest"
  new_project proj "$T/dest" >/dev/null 2>&1
  local p="$T/dest/proj"
  assert_eq "$(git -C "$p" rev-list --count HEAD)" 1 "commit count"
  assert_eq "$(git -C "$p" status --porcelain)" "" "clean tree"
  assert_eq "$(readlink "$p/.claude/skills")" "../.agents/skills" "skills link"
  assert_exists "$p/.claude/skills/review/SKILL.md"
  cmp -s "$p/docs/decisions.md" "$T/src/harness/templates/decisions.md" || fail "decisions.md is not the template"
  assert_grep '^Project: proj\. (Replace this paragraph\.)' "$p/AGENTS.md"
  (cd "$p" && make check >/dev/null 2>&1) || fail "make check fails in the new project"
}

test_new_rejects_unsafe_names() {
  mk_source
  mkdir "$T/dest"
  local n
  for n in 'a/b' '..' '-x' 'a b' 'a&b' '.hidden'; do
    run_rc new_project "$n" "$T/dest"
    assert_eq "$RC" 1 "name [$n]"
  done
  assert_eq "$(ls -A "$T/dest")" "" "nothing created"
}

test_new_refuses_existing_target() {
  mk_source
  mkdir -p "$T/dest/proj"
  printf 'keep\n' >"$T/dest/proj/mine.txt"
  run_rc new_project proj "$T/dest"
  assert_eq "$RC" 1 "existing target"
  assert_eq "$(ls -A "$T/dest/proj")" "mine.txt" "existing content untouched"
}
