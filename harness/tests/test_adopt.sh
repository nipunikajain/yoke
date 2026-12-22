#!/usr/bin/env bash
# Regression tests for audit findings P2 and P5: adoption into an existing repository must
# never overwrite, delete or silently broaden anything, and must be idempotent and undoable.

adopt() { "$T/src/harness/bin/adopt.sh" "$@"; }

# mark_source_rules: add a known line to the source's AGENTS.md, so a test can recognise the
# shared rules in an adopted repository without assuming the template's wording (the suite
# also runs in generated projects, where AGENTS.md may have been rewritten).
mark_source_rules() {
  printf '\nSentinel rule from the source.\n' >>"$T/src/AGENTS.md"
  commit_all "$T/src"
}

test_adopt_dry_run_changes_nothing() {
  mk_source
  mk_target
  local before
  before="$(snapshot "$T/target")"
  adopt "$T/target" >"$T/out" 2>&1
  assert_eq "$(snapshot "$T/target")" "$before" "tree after dry run"
  assert_eq "$(git -C "$T/target" status --porcelain)" "" "status after dry run"
  assert_grep 'Dry run: nothing was changed' "$T/out"
  assert_missing "$T/target/.git/yoke-adopt"
}

test_adopt_preserves_existing_content() {
  mk_source
  mk_target
  local d="$T/target"
  adopt "$d" --apply >"$T/out" 2>&1
  # Files the user owns are byte-identical.
  git -C "$d" diff --quiet HEAD -- AGENTS.md README.md Makefile src .claude/skills/mine ||
    fail "a user-owned file changed: $(git -C "$d" diff --stat HEAD -- AGENTS.md README.md Makefile src .claude/skills/mine)"
  # Settings: the user's hook and allow list survive; Yoke's hooks and deny rules are added.
  jq -e '.hooks.PreToolUse[0].hooks[0].command == "./my-hook.sh"' "$d/.claude/settings.json" >/dev/null || fail "user hook lost or moved"
  jq -e '.permissions.allow == ["Bash(npm test)"]' "$d/.claude/settings.json" >/dev/null || fail "allow list was changed"
  jq -e '[.hooks.PreToolUse[].hooks[].command] | any(test("block-dangerous"))' "$d/.claude/settings.json" >/dev/null || fail "Yoke hook missing"
  jq -e '.hooks.SessionStart | length == 1' "$d/.claude/settings.json" >/dev/null || fail "SessionStart hook missing"
  jq -e '.permissions.deny | index("Read(./.env)") != null' "$d/.claude/settings.json" >/dev/null || fail "deny rule missing"
  assert_grep 'permission allow rule(s) NOT added' "$T/out"
  # .gitignore keeps the user's lines and gains a marked block.
  assert_eq "$(head -1 "$d/.gitignore")" "node_modules/" ".gitignore first line"
  assert_grep 'yoke:begin' "$d/.gitignore"
  # The real skills directory is kept and Yoke's skills are linked into it.
  [ -d "$d/.claude/skills" ] && [ ! -L "$d/.claude/skills" ] || fail ".claude/skills was replaced"
  assert_exists "$d/.claude/skills/mine/SKILL.md"
  [ -L "$d/.claude/skills/review" ] || fail "review skill not linked"
  assert_exists "$d/.claude/skills/review/SKILL.md"
  # Yoke-owned files arrive; Yoke's own project state does not.
  [ -x "$d/harness/hooks/block-dangerous.sh" ] || fail "hook missing or not executable"
  assert_exists "$d/docs/decisions.md"
  cmp -s "$d/docs/decisions.md" "$T/src/harness/templates/decisions.md" || fail "decisions.md is not the template"
  assert_missing "$d/docs/PLAN.md"
  assert_missing "$d/LICENSE"
  # The merged settings still pass Yoke's own check.
  (cd "$d" && make -f harness/yoke.mk yoke-check >/dev/null 2>&1) || fail "yoke-check fails after adoption"
}

test_adopt_is_idempotent() {
  mk_source
  mk_target
  adopt "$T/target" --apply >/dev/null 2>&1
  local once
  once="$(snapshot "$T/target")"
  adopt "$T/target" --apply >"$T/out" 2>&1
  assert_eq "$(snapshot "$T/target")" "$once" "tree after second apply"
  assert_grep 'Already up to date' "$T/out"
  commit_all "$T/target"
  adopt "$T/target" --apply >"$T/out" 2>&1
  assert_eq "$(git -C "$T/target" status --porcelain)" "" "status after third apply"
}

test_adopt_agents_block_is_opt_in() {
  mk_source
  mark_source_rules
  mk_target
  local d="$T/target"
  adopt "$d" --apply >"$T/out" 2>&1
  assert_grep "Yoke's shared rules were NOT added" "$T/out"
  if grep -q 'yoke:begin' "$d/AGENTS.md"; then fail "AGENTS.md changed without --agents-block"; fi
  commit_all "$d"
  adopt "$d" --apply --agents-block >/dev/null 2>&1
  assert_eq "$(head -3 "$d/AGENTS.md")" "$(printf '# My rules\n\nBe kind.')" "original AGENTS.md content"
  assert_grep 'yoke:begin' "$d/AGENTS.md"
  assert_grep 'yoke:end' "$d/AGENTS.md"
  assert_grep 'Sentinel rule from the source' "$d/AGENTS.md"
  commit_all "$d"
  local once
  once="$(snapshot "$d")"
  adopt "$d" --apply --agents-block >"$T/out" 2>&1
  assert_eq "$(snapshot "$d")" "$once" "second --agents-block run"
  # A user edit outside the block survives a block refresh.
  printf '\nMy later rule.\n' >>"$d/AGENTS.md"
  sed 's/Sentinel rule from the source/Sentinel rule from the source (edited)/' "$d/AGENTS.md" >"$T/a" && cat "$T/a" >"$d/AGENTS.md"
  commit_all "$d"
  adopt "$d" --apply --agents-block >/dev/null 2>&1
  assert_grep 'My later rule' "$d/AGENTS.md"
  assert_eq "$(grep -c 'yoke:begin' "$d/AGENTS.md")" 1 "one block"
  if grep -q 'Sentinel rule from the source (edited)' "$d/AGENTS.md"; then fail "block was not refreshed"; fi
}

test_adopt_permissions_are_opt_in() {
  mk_source
  mk_target
  adopt "$T/target" --apply --with-permissions >/dev/null 2>&1
  jq -e '.permissions.allow[0] == "Bash(npm test)"' "$T/target/.claude/settings.json" >/dev/null || fail "user allow rule lost or moved"
  jq -e '.permissions.allow | index("Bash(make check)") != null' "$T/target/.claude/settings.json" >/dev/null || fail "Yoke allow rule not added"
}

test_adopt_fresh_repo_gets_no_allow_rules() {
  mk_source
  mk_empty_target
  local d="$T/target"
  adopt "$d" --apply >/dev/null 2>&1
  jq -e '.permissions | has("allow") | not' "$d/.claude/settings.json" >/dev/null || fail "allow rules were created without --with-permissions"
  jq -e '.hooks.PreToolUse | length == 1' "$d/.claude/settings.json" >/dev/null || fail "hooks missing"
  assert_eq "$(readlink "$d/.claude/skills")" "../.agents/skills" "skills link"
  cmp -s "$d/AGENTS.md" "$T/src/AGENTS.md" || fail "AGENTS.md not created from the template"
  assert_grep 'harness/yoke.mk' "$d/Makefile"
  assert_exists "$d/file.txt"
}

test_adopt_conflict_aborts_before_any_change() {
  mk_source
  mk_target
  local d="$T/target"
  mkdir -p "$d/.claude/agents"
  printf 'my own reviewer\n' >"$d/.claude/agents/reviewer.md"
  commit_all "$d"
  local before
  before="$(snapshot "$d")"
  run_rc adopt "$d" --apply
  assert_eq "$RC" 3 "exit code on conflict"
  assert_grep 'CONFLICT' "$T/out"
  assert_grep 'Nothing was changed' "$T/out"
  assert_eq "$(snapshot "$d")" "$before" "tree after conflict"
  assert_missing "$d/.git/yoke-adopt"
}

test_adopt_invalid_json_is_a_conflict() {
  mk_source
  mk_target
  local d="$T/target"
  printf '{not json\n' >"$d/.claude/settings.json"
  commit_all "$d"
  local before
  before="$(snapshot "$d")"
  run_rc adopt "$d" --apply
  assert_eq "$RC" 3 "exit code"
  assert_eq "$(snapshot "$d")" "$before" "tree"
}

test_adopt_symlinked_path_is_a_conflict() {
  mk_source
  mk_empty_target
  local d="$T/target"
  mkdir "$T/elsewhere"
  ln -s "$T/elsewhere" "$d/harness"
  commit_all "$d"
  run_rc adopt "$d" --apply
  assert_eq "$RC" 3 "exit code"
  assert_eq "$(ls -A "$T/elsewhere")" "" "nothing written through the symlink"
}

test_adopt_refuses_dirty_target() {
  mk_source
  mk_target
  printf 'wip\n' >"$T/target/wip.txt"
  run_rc adopt "$T/target" --apply
  assert_eq "$RC" 1 "exit code"
  assert_grep 'uncommitted changes' "$T/err"
  assert_missing "$T/target/harness"
}

test_adopt_refuses_non_git_directory() {
  mk_source
  mkdir "$T/plain"
  run_rc adopt "$T/plain" --apply
  assert_eq "$RC" 1 "exit code"
  assert_eq "$(ls -A "$T/plain")" "" "nothing created"
}

test_adopt_never_copies_untracked_or_uncommitted_source() {
  mk_source
  printf 'API_KEY=not-a-real-key\n' >"$T/src/.env"
  printf 'echo untracked\n' >"$T/src/harness/hooks/untracked.sh"
  printf '\nUNCOMMITTED EDIT\n' >>"$T/src/harness/hooks/session-start.sh"
  mk_empty_target
  adopt "$T/target" --apply >/dev/null 2>&1
  assert_missing "$T/target/.env"
  assert_missing "$T/target/harness/hooks/untracked.sh"
  if grep -q 'UNCOMMITTED EDIT' "$T/target/harness/hooks/session-start.sh"; then fail "uncommitted edit was copied"; fi
}

test_adopt_undo_restores_the_original_tree() {
  mk_source
  mk_target
  local d="$T/target" before
  before="$(snapshot "$d")"
  adopt "$d" --apply --agents-block --with-permissions >/dev/null 2>&1
  [ "$(snapshot "$d")" != "$before" ] || fail "apply changed nothing"
  adopt "$d" --undo >"$T/out" 2>&1
  assert_eq "$(snapshot "$d")" "$before" "tree after undo"
  assert_eq "$(git -C "$d" status --porcelain)" "" "status after undo"
  run_rc adopt "$d" --undo
  assert_eq "$RC" 1 "second undo has nothing to do"
}

test_adopt_undo_keeps_files_edited_since() {
  mk_source
  mk_target
  local d="$T/target"
  adopt "$d" --apply >/dev/null 2>&1
  printf '\n# my tweak\n' >>"$d/harness/yoke.mk"
  printf '\nmine-too/\n' >>"$d/.gitignore"
  adopt "$d" --undo >"$T/out" 2>&1
  assert_grep 'my tweak' "$d/harness/yoke.mk"
  assert_grep 'mine-too/' "$d/.gitignore"
  assert_grep 'kept      harness/yoke.mk' "$T/out"
  assert_missing "$d/harness/hooks/block-dangerous.sh"
}

test_adopt_file_where_a_directory_is_needed_is_a_conflict() {
  mk_source
  mk_empty_target
  local d="$T/target" before
  printf 'I am a file called docs\n' >"$d/docs"
  commit_all "$d"
  before="$(snapshot "$d")"
  run_rc adopt "$d" --apply
  assert_eq "$RC" 3 "exit code"
  assert_grep 'docs exists and is not a directory' "$T/out"
  assert_eq "$(snapshot "$d")" "$before" "tree"
}

test_adopt_marker_words_in_prose_are_not_a_block() {
  mk_source
  mark_source_rules
  mk_target
  local d="$T/target"
  printf '# My rules\n\nNote: text between yoke:begin and yoke:end is managed.\nRule A.\nRule B.\n' >"$d/AGENTS.md"
  printf 'node_modules/\n# see yoke:begin and yoke:end in the docs\nbuild/\n' >"$d/.gitignore"
  commit_all "$d"
  adopt "$d" --apply >"$T/out" 2>&1
  git -C "$d" diff --quiet HEAD -- AGENTS.md || fail "AGENTS.md changed without --agents-block"
  assert_grep '^build/$' "$d/.gitignore"
  assert_grep '^# see yoke:begin and yoke:end in the docs$' "$d/.gitignore"
  commit_all "$d"
  adopt "$d" --apply --agents-block >/dev/null 2>&1
  assert_grep '^Rule A\.$' "$d/AGENTS.md"
  assert_grep '^Rule B\.$' "$d/AGENTS.md"
  assert_grep '^Note: text between yoke:begin and yoke:end is managed\.$' "$d/AGENTS.md"
  assert_grep 'Sentinel rule from the source' "$d/AGENTS.md"
}

test_adopt_broken_markers_are_a_conflict() {
  mk_source
  mk_target
  local d="$T/target" before
  printf 'node_modules/\n# yoke:end\nbuild/\n# yoke:begin (managed)\nold\n' >"$d/.gitignore"
  commit_all "$d"
  before="$(snapshot "$d")"
  run_rc adopt "$d" --apply
  assert_eq "$RC" 3 "exit code"
  assert_eq "$(snapshot "$d")" "$before" "tree"
}

test_adopt_never_refreshes_agents_block_without_the_flag() {
  mk_source
  mk_target
  local d="$T/target" before
  adopt "$d" --apply --agents-block >/dev/null 2>&1
  commit_all "$d"
  # Yoke's AGENTS.md moves on upstream.
  printf '\nA new upstream rule.\n' >>"$T/src/AGENTS.md"
  commit_all "$T/src"
  before="$(git -C "$d" hash-object "$d/AGENTS.md")"
  adopt "$d" --apply >"$T/out" 2>&1
  assert_eq "$(git -C "$d" hash-object "$d/AGENTS.md")" "$before" "AGENTS.md without the flag"
  assert_grep 'Rerun with --agents-block to refresh' "$T/out"
  adopt "$d" --apply --agents-block >/dev/null 2>&1
  assert_grep 'A new upstream rule' "$d/AGENTS.md"
}

test_adopt_symlinked_agents_file_does_not_block_adoption() {
  mk_source
  mk_target
  local d="$T/target"
  printf '# My rules\n' >"$d/CLAUDE.md"
  rm "$d/AGENTS.md"
  ln -s CLAUDE.md "$d/AGENTS.md"
  commit_all "$d"
  adopt "$d" --apply >"$T/out" 2>&1
  assert_eq "$(readlink "$d/AGENTS.md")" "CLAUDE.md" "AGENTS.md link"
  assert_eq "$(cat "$d/CLAUDE.md")" "# My rules" "link target content"
  commit_all "$d"
  run_rc adopt "$d" --apply --agents-block
  assert_eq "$RC" 3 "writing through the symlink is refused"
  assert_eq "$(cat "$d/CLAUDE.md")" "# My rules" "link target content"
}

test_adopt_merges_codex_hooks_and_keeps_existing() {
  mk_source
  mk_target
  local d="$T/target" f
  f="$d/.codex/hooks.json"
  mkdir -p "$d/.codex"
  printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"./mine.sh"}]}],"PreToolUse":[{"matcher":"shell","hooks":[{"type":"command","command":"./pre.sh"}]}]}}\n' >"$f"
  commit_all "$d"
  adopt "$d" --apply >/dev/null 2>&1
  jq -e '.hooks.Stop[0].hooks[0].command == "./mine.sh"' "$f" >/dev/null || fail "user Stop hook lost"
  jq -e '.hooks.PreToolUse[0].hooks[0].command == "./pre.sh"' "$f" >/dev/null || fail "user PreToolUse hook lost or moved"
  jq -e '[.hooks.PreToolUse[].hooks[].command] | map(select(test("block-dangerous"))) | length == 1' "$f" >/dev/null || fail "Yoke hook missing or duplicated"
  jq -e '.hooks.PostToolUse | length == 1' "$f" >/dev/null || fail "PostToolUse missing"
}

test_adopt_merge_handles_sparse_settings() {
  mk_source
  mk_target
  local d="$T/target" f
  f="$d/.claude/settings.json"
  printf '{"model":"x","permissions":null,"hooks":{"PreToolUse":[{"matcher":"Edit"}]}}\n' >"$f"
  commit_all "$d"
  adopt "$d" --apply >/dev/null 2>&1
  jq -e '.model == "x" and .hooks.PreToolUse[0] == {"matcher":"Edit"}' "$f" >/dev/null || fail "existing entries changed"
  jq -e '.permissions.deny | length == 2' "$f" >/dev/null || fail "deny rules missing"
  jq -e '.permissions | has("allow") | not' "$f" >/dev/null || fail "allow rules added"
}

test_adopt_undo_with_nothing_to_undo_says_so() {
  mk_source
  mk_target
  run_rc adopt "$T/target" --undo
  assert_eq "$RC" 1 "exit code"
  assert_grep 'nothing to undo' "$T/err"
}

test_adopt_interrupted_apply_can_be_undone() {
  [ "$(id -u)" != 0 ] || return 0 # root ignores directory permissions
  mk_source
  mk_empty_target
  local d="$T/target" before
  mkdir "$d/docs"
  printf 'mine\n' >"$d/docs/notes.md"
  commit_all "$d"
  before="$(snapshot "$d")"
  chmod a-w "$d/docs" # writes into docs/ fail, part-way through the apply
  run_rc adopt "$d" --apply
  chmod u+w "$d/docs"
  [ "$RC" != 0 ] || fail "apply was expected to fail part-way"
  assert_exists "$d/harness/yoke.mk"
  adopt "$d" --undo >/dev/null 2>&1
  assert_eq "$(snapshot "$d")" "$before" "tree after undoing an interrupted apply"
}

test_adopt_without_jq_changes_nothing() {
  mk_source
  mk_target
  local p before
  p="$(nojq_path)"
  before="$(snapshot "$T/target")"
  set +e
  PATH="$p" "$T/src/harness/bin/adopt.sh" "$T/target" --apply >"$T/out" 2>"$T/err"
  RC=$?
  set -e
  assert_eq "$RC" 1 "exit code"
  assert_grep 'jq is required' "$T/err"
  assert_eq "$(snapshot "$T/target")" "$before" "tree"
}

# ---- added after the targeted re-review of the two blocker fixes

test_adopt_symlink_at_a_merged_file_is_a_conflict() {
  mk_source
  mk_target
  local d="$T/target" before
  printf '{"permissions":{"allow":["Bash(x)"]}}\n' >"$T/outside.json"
  rm "$d/.claude/settings.json"
  ln -s "$T/outside.json" "$d/.claude/settings.json"
  commit_all "$d"
  before="$(snapshot "$d")"
  run_rc adopt "$d" --apply
  assert_eq "$RC" 3 "exit code"
  assert_eq "$(snapshot "$d")" "$before" "tree"
  assert_eq "$(cat "$T/outside.json")" '{"permissions":{"allow":["Bash(x)"]}}' "file behind the symlink"
}

test_adopt_directory_at_a_file_path_is_a_conflict_or_note() {
  mk_source
  mk_empty_target
  local d="$T/target" before
  mkdir "$d/.gitignore" "$d/Makefile"
  printf 'x\n' >"$d/.gitignore/keep"
  printf 'x\n' >"$d/Makefile/keep"
  commit_all "$d"
  before="$(snapshot "$d")"
  run_rc adopt "$d" --apply
  assert_eq "$RC" 3 "a directory named .gitignore is a conflict"
  assert_grep "Makefile was NOT installed" "$T/out"
  assert_eq "$(snapshot "$d")" "$before" "tree"
}

test_adopt_prose_markers_on_separate_lines_keep_the_file_byte_identical() {
  mk_source
  mk_target
  local d="$T/target"
  printf '# Rules\nWe once used yoke:begin here.\nRule A.\nRule B.\nAnd yoke:end there.\nRule C.\n' >"$d/AGENTS.md"
  cp "$d/AGENTS.md" "$T/orig"
  commit_all "$d"
  adopt "$d" --apply >/dev/null 2>&1
  cmp -s "$d/AGENTS.md" "$T/orig" || fail "AGENTS.md changed without the flag"
  commit_all "$d"
  adopt "$d" --apply --agents-block >/dev/null 2>&1
  head -6 "$d/AGENTS.md" | cmp -s - "$T/orig" || fail "original lines are not an exact prefix"
}

test_adopt_line_that_only_starts_like_a_marker_is_not_a_block() {
  mk_source
  mk_target
  local d="$T/target"
  printf 'node_modules/\n# yoke:beginning of vendored rules\nvendor/\nbuild/\n' >"$d/.gitignore"
  cp "$d/.gitignore" "$T/orig"
  commit_all "$d"
  adopt "$d" --apply >/dev/null 2>&1
  head -4 "$d/.gitignore" | cmp -s - "$T/orig" || fail "user lines changed"
  assert_eq "$(grep -c '^# yoke:begin ' "$d/.gitignore")" 1 "one real block appended"
}

test_adopt_broken_agents_markers_without_the_flag_do_not_block() {
  mk_source
  mk_target
  local d="$T/target"
  printf '# Rules\n<!-- yoke:end -->\nRule A.\n' >"$d/AGENTS.md"
  cp "$d/AGENTS.md" "$T/orig"
  commit_all "$d"
  adopt "$d" --apply >"$T/out" 2>&1
  cmp -s "$d/AGENTS.md" "$T/orig" || fail "AGENTS.md changed"
  assert_exists "$d/harness/yoke.mk"
  commit_all "$d"
  run_rc adopt "$d" --apply --agents-block
  assert_eq "$RC" 3 "with the flag it is a conflict"
  cmp -s "$d/AGENTS.md" "$T/orig" || fail "AGENTS.md changed"
}

test_adopt_block_refresh_keeps_everything_outside_the_block_exactly() {
  mk_source
  mk_target
  local d="$T/target"
  adopt "$d" --apply --agents-block >/dev/null 2>&1
  printf 'after-1\nafter-2 no final newline' >>"$d/.gitignore"
  printf '\nAfter the block, no final newline' >>"$d/AGENTS.md"
  commit_all "$d"
  # Up to date: a missing final newline alone must not look like a stale block.
  adopt "$d" --apply --agents-block >"$T/out" 2>&1
  assert_grep 'Already up to date' "$T/out"
  # Upstream changes both files; the refresh must keep the user's text byte for byte.
  printf '\nA new upstream rule.\n' >>"$T/src/AGENTS.md"
  printf 'new-upstream-ignore/\n' >>"$T/src/.gitignore"
  commit_all "$T/src"
  adopt "$d" --apply --agents-block >/dev/null 2>&1
  assert_grep 'A new upstream rule' "$d/AGENTS.md"
  assert_grep '^new-upstream-ignore/$' "$d/.gitignore"
  assert_eq "$(head -1 "$d/.gitignore")" "node_modules/" "text before the block"
  assert_eq "$(tail -c 32 "$d/.gitignore")" "$(printf 'after-1\nafter-2 no final newline')" "text after the .gitignore block"
  assert_eq "$(tail -c 33 "$d/AGENTS.md")" "After the block, no final newline" "text after the AGENTS.md block"
  assert_eq "$(head -3 "$d/AGENTS.md")" "$(printf '# My rules\n\nBe kind.')" "text before the block"
}

test_adopt_crlf_block_is_still_recognised() {
  mk_source
  mk_target
  local d="$T/target"
  adopt "$d" --apply >/dev/null 2>&1
  awk '{ printf "%s\r\n", $0 }' "$d/.gitignore" >"$T/crlf" && cat "$T/crlf" >"$d/.gitignore"
  commit_all "$d"
  printf 'new-upstream-ignore/\n' >>"$T/src/.gitignore"
  commit_all "$T/src"
  run_rc adopt "$d" --apply
  assert_eq "$RC" 0 "CRLF file with a block is not a conflict"
  assert_grep 'new-upstream-ignore/' "$d/.gitignore"
  assert_eq "$(head -1 "$d/.gitignore")" "$(printf 'node_modules/\r')" "user line keeps its line ending"
}
