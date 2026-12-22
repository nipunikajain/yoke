#!/usr/bin/env bash
# Regression tests for audit findings P2 and H4 on the setup path, and for the make targets.

test_setup_keeps_a_real_skills_directory() {
  mk_source
  local d="$T/src"
  rm "$d/.claude/skills"
  mkdir -p "$d/.claude/skills/mine" "$d/.claude/skills/review"
  printf 'my skill\n' >"$d/.claude/skills/mine/SKILL.md"
  printf 'my own review skill\n' >"$d/.claude/skills/review/SKILL.md"
  (cd "$d" && make setup >"$T/out" 2>&1)
  assert_eq "$(cat "$d/.claude/skills/mine/SKILL.md")" "my skill" "user skill"
  assert_eq "$(cat "$d/.claude/skills/review/SKILL.md")" "my own review skill" "user skill with a Yoke name"
  assert_grep 'keep .claude/skills/review' "$T/out"
  [ -L "$d/.claude/skills/handoff" ] || fail "handoff not linked"
  assert_exists "$d/.claude/skills/handoff/SKILL.md"
  (cd "$d" && make setup >/dev/null 2>&1) || fail "second setup failed"
}

test_setup_creates_and_keeps_the_directory_symlink() {
  mk_source
  local d="$T/src"
  rm "$d/.claude/skills"
  (cd "$d" && make setup >/dev/null 2>&1)
  assert_eq "$(readlink "$d/.claude/skills")" "../.agents/skills" "created link"
  (cd "$d" && make setup >/dev/null 2>&1)
  assert_eq "$(readlink "$d/.claude/skills")" "../.agents/skills" "link after second run"
}

test_setup_leaves_a_foreign_symlink_alone() {
  mk_source
  local d="$T/src"
  rm "$d/.claude/skills"
  mkdir "$T/theirs"
  ln -s "$T/theirs" "$d/.claude/skills"
  (cd "$d" && make setup >"$T/out" 2>&1)
  assert_eq "$(readlink "$d/.claude/skills")" "$T/theirs" "foreign link"
  assert_eq "$(ls -A "$T/theirs")" "" "nothing written through it"
}

test_setup_fails_without_jq() {
  mk_source
  local p
  p="$(nojq_path)"
  set +e
  (cd "$T/src" && PATH="$p" make setup >"$T/out" 2>&1)
  RC=$?
  set -e
  [ "$RC" != 0 ] || fail "setup succeeded without jq"
  assert_grep 'jq not found' "$T/out"
}

test_make_check_passes_on_the_template() {
  mk_source
  (cd "$T/src" && make check >"$T/out" 2>&1) || fail "make check failed: $(cat "$T/out")"
  assert_grep 'WARN: milestone gate not installed' "$T/out" # a fresh clone, before setup
  (cd "$T/src" && make setup >/dev/null 2>&1 && make check >"$T/out" 2>&1) || fail "make check failed after setup"
  if grep -q -E 'WARN|FAIL' "$T/out"; then fail "make check reported: $(grep -E 'WARN|FAIL' "$T/out")"; fi
}

test_yoke_mk_works_without_the_root_makefile() {
  mk_source
  rm "$T/src/Makefile"
  (cd "$T/src" && make -f harness/yoke.mk yoke-check >/dev/null 2>&1) || fail "yoke-check failed standalone"
}

test_setup_repairs_missing_exec_bits() {
  mk_source
  local d="$T/src"
  chmod -x "$d"/harness/bin/*.sh "$d"/harness/hooks/*.sh "$d/harness/tests/run.sh"
  rm "$d/.claude/skills"
  (cd "$d" && make setup >"$T/out" 2>&1) || fail "setup failed without exec bits: $(cat "$T/out")"
  [ -x "$d/harness/hooks/block-dangerous.sh" ] || fail "exec bit not restored"
  assert_exists "$d/.claude/skills/review/SKILL.md"
}
