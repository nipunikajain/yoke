#!/usr/bin/env bash
# Regression tests for audit findings P1, P3 and I4: bootstrap of a new project.

new_project() { "$T/src/harness/bin/new-project.sh" "$@"; }

# The description line of AGENTS.md in the three states a source repository can be in.
TEMPLATE_LINE='A project started from the `yoke` template. The template gives every coding agent the'
BOOTSTRAP_LINE='Project: older-name. (Replace this paragraph.) The template gives every coding agent the'
CUSTOM_LINE='Shortens links for the growth team. Every coding agent here gets the'

# describe_source <line>: make <line> the project description of the source's AGENTS.md and
# commit it. The suite also runs inside generated projects, where the description is not
# the template's and may have been rewritten, so a test that depends on it sets it instead
# of assuming it. The first line the bootstrap would recognise is replaced; if there is
# none, <line> is appended. Any further recognisable line is defused so that the fixture
# has exactly the description the test asked for.
describe_source() {
  local f="$T/src/AGENTS.md"
  awk -v line="$1" '
    /^A project started from the `yoke` template\./ ||
    /^Project: [A-Za-z0-9][A-Za-z0-9._-]*\. \(Replace this paragraph\.\)/ {
      if (!done) { print line; done = 1 } else { print "(example) " $0 }
      next
    }
    { print }
    END { if (!done) { print ""; print line } }
  ' "$f" >"$f.new"
  mv "$f.new" "$f"
  git -C "$T/src" add -A
  git -C "$T/src" diff --cached --quiet || git -C "$T/src" commit -q -m "describe the source"
}

# changed_lines <a> <b>: lines removed from <a> plus lines added in <b>. One rewritten line
# counts as 2.
changed_lines() { diff "$1" "$2" | grep -c '^[<>]' || true; }

# assert_clean_first_commit <repo>: one commit, nothing uncommitted.
assert_clean_first_commit() {
  assert_eq "$(git -C "$1" rev-list --count HEAD)" 1 "commit count"
  assert_eq "$(git -C "$1" status --porcelain)" "" "clean tree"
}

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
  describe_source "$TEMPLATE_LINE"
  mkdir "$T/dest"
  new_project proj "$T/dest" >/dev/null 2>&1
  local p="$T/dest/proj"
  assert_clean_first_commit "$p"
  assert_eq "$(git -C "$p" log -1 --format=%s)" "Bootstrap proj from yoke template" "first commit subject"
  assert_eq "$(readlink "$p/.claude/skills")" "../.agents/skills" "skills link"
  assert_exists "$p/.claude/skills/review/SKILL.md"
  cmp -s "$p/docs/decisions.md" "$T/src/harness/templates/decisions.md" || fail "decisions.md is not the template"
  assert_grep '^Project: proj\. (Replace this paragraph\.)' "$p/AGENTS.md"
  (cd "$p" && make check >/dev/null 2>&1) || fail "make check fails in the new project"
}

test_new_names_a_project_generated_from_a_generated_project() {
  mk_source
  describe_source "$BOOTSTRAP_LINE"
  mkdir "$T/dest"
  run_rc new_project proj "$T/dest"
  assert_eq "$RC" 0 "exit code"
  local p="$T/dest/proj"
  grep -q '^Project: proj\. (Replace this paragraph\.)' "$p/AGENTS.md" || fail "AGENTS.md does not name proj"
  if grep -q 'older-name' "$p/AGENTS.md"; then fail "the source project's name is still in AGENTS.md"; fi
  if grep -q '^note: AGENTS.md' "$T/err"; then fail "an untouched description was reported as customised"; fi
  assert_eq "$(changed_lines "$T/src/AGENTS.md" "$p/AGENTS.md")" 2 "lines changed in AGENTS.md (one rewritten)"
  assert_clean_first_commit "$p"
}

# The situation the suite is in when it runs inside a generated project: the repository
# under test is itself the output of a bootstrap, and mk_source snapshots it as it is.
test_new_fixture_works_inside_a_generated_project() {
  mk_source
  describe_source "$TEMPLATE_LINE"
  mkdir "$T/dest"
  new_project first "$T/dest" >/dev/null 2>&1
  (
    REPO="$T/dest/first"
    T="$T/inner"
    mkdir -p "$T/dest"
    mk_source
    new_project second "$T/dest" >/dev/null 2>&1
    grep -q '^Project: second\. (Replace this paragraph\.)' "$T/dest/second/AGENTS.md" ||
      fail "a project generated from a generated project is not named"
    if grep -q 'Project: first' "$T/dest/second/AGENTS.md"; then fail "the first project's name leaked"; fi
    assert_clean_first_commit "$T/dest/second"
    (cd "$T/dest/second" && make check >/dev/null 2>&1) || fail "make check fails in the second project"
  )
}

test_new_keeps_a_customised_description() {
  mk_source
  describe_source "$CUSTOM_LINE"
  mkdir "$T/dest"
  run_rc new_project proj "$T/dest"
  assert_eq "$RC" 0 "exit code"
  local p="$T/dest/proj"
  cmp -s "$T/src/AGENTS.md" "$p/AGENTS.md" || fail "a customised AGENTS.md was changed"
  grep -q '^note: AGENTS.md has its own project description' "$T/err" || fail "no note about the description"
  grep -q "$p/AGENTS.md" "$T/err" || fail "the note does not say which file to edit"
  assert_clean_first_commit "$p"
}

# A generated project whose owner has rewritten AGENTS.md entirely: no template wording, no
# template headings. The tests above must still be able to build their fixture from it.
test_new_fixture_works_when_agents_md_was_rewritten() {
  mk_source
  printf '# House rules\n\n## About\n\nShortens links.\n\n## Rules\n\nBe kind.\n' >"$T/src/AGENTS.md"
  describe_source "$TEMPLATE_LINE"
  mkdir "$T/dest"
  run_rc new_project proj "$T/dest"
  assert_eq "$RC" 0 "exit code"
  local p="$T/dest/proj"
  grep -q '^Project: proj\. (Replace this paragraph\.)' "$p/AGENTS.md" || fail "AGENTS.md does not name proj"
  assert_eq "$(changed_lines "$T/src/AGENTS.md" "$p/AGENTS.md")" 2 "lines changed in AGENTS.md (one rewritten)"
  assert_eq "$(grep '^#' "$p/AGENTS.md")" "$(grep '^#' "$T/src/AGENTS.md")" "headings of AGENTS.md"
  assert_clean_first_commit "$p"
}

test_new_rewrites_only_the_first_description_line() {
  mk_source
  describe_source "$BOOTSTRAP_LINE"
  printf '\nProject: demo. (Replace this paragraph.) is what a new project says.\n' >>"$T/src/AGENTS.md"
  commit_all "$T/src"
  mkdir "$T/dest"
  new_project proj "$T/dest" >/dev/null 2>&1
  local p="$T/dest/proj"
  grep -q '^Project: proj\. (Replace this paragraph\.)' "$p/AGENTS.md" || fail "AGENTS.md does not name proj"
  grep -q '^Project: demo\. (Replace this paragraph\.) is what' "$p/AGENTS.md" || fail "a later line was rewritten too"
  assert_eq "$(changed_lines "$T/src/AGENTS.md" "$p/AGENTS.md")" 2 "lines changed in AGENTS.md (one rewritten)"
}

test_new_preserves_shared_instructions() {
  mk_source
  describe_source "$TEMPLATE_LINE"
  mkdir "$T/dest"
  new_project proj "$T/dest" >/dev/null 2>&1
  local p="$T/dest/proj"
  assert_eq "$(changed_lines "$T/src/AGENTS.md" "$p/AGENTS.md")" 2 "lines changed in AGENTS.md (one rewritten)"
  assert_eq "$(wc -l <"$p/AGENTS.md" | tr -d ' ')" "$(wc -l <"$T/src/AGENTS.md" | tr -d ' ')" "line count"
  assert_eq "$(grep '^#' "$p/AGENTS.md")" "$(grep '^#' "$T/src/AGENTS.md")" "headings of AGENTS.md"
  cmp -s "$T/src/CLAUDE.md" "$p/CLAUDE.md" || fail "CLAUDE.md differs from the source"
  grep -q '^@AGENTS.md$' "$p/CLAUDE.md" || fail "CLAUDE.md no longer imports AGENTS.md"
  cmp -s "$T/src/.codex/hooks.json" "$p/.codex/hooks.json" || fail ".codex/hooks.json differs from the source"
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
