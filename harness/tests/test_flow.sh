#!/usr/bin/env bash
# Git hook installation (claim C8), the end-to-end flow (C9), and the smaller checks
# (C10, C11, session start).

githook() { (cd "$1" && bash "$T/src/harness/bin/install-githook.sh" "${@:2}" .); }
plain_repo() {
  mkdir -p "$T/repo"
  git -C "$T/repo" init -q -b main
  cp -R "$T/src/harness" "$T/repo/harness"
}

# ---------------------------------------------------------------- git hook installation

test_githook_installs_when_the_repository_has_no_hooks() {
  mk_source
  plain_repo
  githook "$T/repo" --check >"$T/out"
  assert_grep '^WARN: milestone gate not installed' "$T/out"
  assert_eq "$(git -C "$T/repo" config --get core.hooksPath || true)" "" "--check changes nothing"
  githook "$T/repo" >"$T/out"
  assert_eq "$(git -C "$T/repo" config --get core.hooksPath)" "harness/githooks" "hooks path"
  githook "$T/repo" >"$T/out"
  assert_grep '^ok: milestone gate installed' "$T/out"
  githook "$T/repo" --check >"$T/out"
  assert_grep '^ok:' "$T/out"
}

test_githook_leaves_an_existing_hooks_path_alone() {
  mk_source
  plain_repo
  git -C "$T/repo" config core.hooksPath .myhooks
  githook "$T/repo" >"$T/out"
  assert_eq "$(git -C "$T/repo" config --get core.hooksPath)" ".myhooks" "hooks path"
  assert_grep 'NOT installed: core.hooksPath is already set to .myhooks' "$T/out"
  assert_grep 'harness/bin/milestone-check.sh commit-msg "$1" || exit 1' "$T/out"
  # once their own hook calls the gate, it counts as installed
  mkdir "$T/repo/.myhooks"
  printf '#!/bin/sh\nharness/bin/milestone-check.sh commit-msg "$1" || exit 1\n' >"$T/repo/.myhooks/commit-msg"
  chmod +x "$T/repo/.myhooks/commit-msg"
  githook "$T/repo" --check >"$T/out"
  assert_grep '^ok: milestone gate called from your own commit-msg hook' "$T/out"
}

test_githook_leaves_hook_managers_and_active_hooks_alone() {
  mk_source
  plain_repo
  local m
  for m in .husky .pre-commit-config.yaml lefthook.yml; do
    mkdir "$T/repo/$m"
    githook "$T/repo" >"$T/out"
    assert_eq "$(git -C "$T/repo" config --get core.hooksPath || true)" "" "hooks path with $m"
    assert_grep "a hook manager is configured ($m)" "$T/out"
    rmdir "$T/repo/$m"
  done
  printf '#!/bin/sh\nexit 0\n' >"$T/repo/.git/hooks/pre-commit"
  chmod +x "$T/repo/.git/hooks/pre-commit"
  githook "$T/repo" >"$T/out"
  assert_eq "$(git -C "$T/repo" config --get core.hooksPath || true)" "" "hooks path with an active hook"
  assert_grep 'existing hooks in .* would stop running' "$T/out"
  [ -x "$T/repo/.git/hooks/pre-commit" ] || fail "their hook was touched"
}

test_githook_setup_and_bootstrap_install_it() {
  mk_source
  (cd "$T/src" && make setup >"$T/out" 2>&1) || fail "make setup failed: $(cat "$T/out")"
  assert_eq "$(git -C "$T/src" config --get core.hooksPath)" "harness/githooks" "after make setup"
  "$T/src/harness/bin/new-project.sh" proj "$T" >/dev/null 2>&1
  assert_eq "$(git -C "$T/proj" config --get core.hooksPath)" "harness/githooks" "in a new project"
  (cd "$T/proj" && make check >"$T/out" 2>&1) || fail "make check failed"
  if grep -q WARN "$T/out"; then fail "make check warns in a new project: $(grep WARN "$T/out")"; fi
}

# ---------------------------------------------------------------- end to end

test_e2e_flow_new_project_completes_m0() {
  mk_source
  "$T/src/harness/bin/new-project.sh" proj "$T" >/dev/null 2>&1
  P="$T/proj"
  # 1. plan with claims, committed before any implementation
  write_plan "$P" todo "$READ_CLAIM"
  commit_all "$P" "Add the approved plan"
  # 2. implementation commits: ordinary, ungated
  mkdir -p "$P/src"
  printf 'echo ok\n' >"$P/src/tool.sh"
  set_status "$P" M0 "in progress"
  git -C "$P" add -A
  commit_rc -m "Add the tool"
  assert_eq "$RC" 0 "implementation commit: $(cat "$T/err")"
  local impl
  impl="$(git -C "$P" rev-parse HEAD)"
  # 3. verification of that exact commit
  (cd "$P" && make yoke-verify M=M0 >"$T/out" 2>&1) || fail "verify: $(cat "$T/out")"
  (cd "$P" && harness/bin/verify.sh note M0 M0-C2 "read the docs" >/dev/null && harness/bin/verify.sh close M0 >/dev/null)
  # 4. completion commit: docs only, with the trailer
  stage_completion
  commit_rc -m "Complete the foundation" -m "Milestone: M0"
  assert_eq "$RC" 0 "completion commit: $(cat "$T/err")"
  assert_eq "$(git -C "$P" rev-parse 'HEAD^')" "$impl" "the completion commit sits on the verified commit"
  assert_eq "$(git -C "$P" diff --name-only "$impl" HEAD | grep -cv '^docs/')" 0 "docs only"
  # 5. the audit agrees, and the next session is told the state
  (cd "$P" && make yoke-audit >"$T/out" 2>&1) || fail "audit: $(cat "$T/out")"
  assert_grep '^audit: ok' "$T/out"
  (cd "$P" && echo '{}' | harness/hooks/session-start.sh >"$T/out")
  assert_grep 'docs/PLAN.md status: APPROVED by the owner' "$T/out"
  if grep -q 'WARN' "$T/out"; then fail "session start warns: $(cat "$T/out")"; fi
}

# ---------------------------------------------------------------- smaller checks

test_no_legacy_gate_in_distributed_files() {
  mk_source
  local a="HARNESS_SKIP""_GATE" b="commit-""gate" paths
  paths="$(grep -v '^#' "$T/src/harness/dist.manifest" | awk 'NF { print $1 }')"
  # shellcheck disable=SC2086
  if (cd "$T/src" && git grep -n -e "$a" -e "$b" -- $paths >"$T/out"); then
    fail "the retired gate is still referenced: $(cat "$T/out")"
  fi
}

test_check_pairs_claude_and_codex_agents() {
  mk_source
  (cd "$T/src" && make check >"$T/out" 2>&1) || fail "make check failed: $(cat "$T/out")"
  assert_grep 'ok: every agent exists for both tools' "$T/out"
  mv "$T/src/.codex/agents/verifier.toml" "$T/verifier.toml"
  run_rc bash -c "cd '$T/src' && make check"
  [ "$RC" != 0 ] || fail "make check passed with an unpaired agent"
  assert_grep 'verifier.md has no .codex/agents/verifier.toml' "$T/out"
  mv "$T/verifier.toml" "$T/src/.codex/agents/verifier.toml"
  printf 'name = "extra"\ndeveloper_instructions = "x"\n' >"$T/src/.codex/agents/extra.toml"
  run_rc bash -c "cd '$T/src' && make check"
  [ "$RC" != 0 ] || fail "make check passed with a Codex-only agent"
}

test_session_start_reports_plan_status_gate_and_open_verification() {
  mk_project "$READ_CLAIM"
  (cd "$P" && echo '{}' | harness/hooks/session-start.sh >"$T/out")
  assert_grep 'docs/PLAN.md status: APPROVED by the owner' "$T/out"
  grep -v '^Status:' "$P/docs/PLAN.md" >"$T/p" && cat "$T/p" >"$P/docs/PLAN.md"
  git -C "$P" config --unset core.hooksPath
  (cd "$P" && echo '{}' | harness/hooks/session-start.sh >"$T/out")
  assert_grep 'docs/PLAN.md status: MISSING' "$T/out"
  assert_grep 'harness: WARN: milestone gate not installed' "$T/out"
  commit_all "$P" "Drop the status line"
  (cd "$P" && harness/bin/verify.sh run M0 >/dev/null 2>&1)
  (cd "$P" && echo '{}' | harness/hooks/session-start.sh >"$T/out")
  assert_grep 'a verification of M0 is still open' "$T/out"
}

test_githook_check_says_ok_only_when_git_will_run_the_gate() {
  mk_source
  plain_repo
  githook "$T/repo" >/dev/null
  chmod -x "$T/repo/harness/githooks/commit-msg"
  githook "$T/repo" --check >"$T/out"
  assert_grep '^WARN: .*missing or not executable' "$T/out"
  chmod +x "$T/repo/harness/githooks/commit-msg"
  git -C "$T/repo" config core.hooksPath ./harness/githooks/
  githook "$T/repo" --check >"$T/out"
  assert_grep '^ok: milestone gate installed' "$T/out"
  # a foreign hook that only mentions the gate in a comment does not count
  git -C "$T/repo" config core.hooksPath .myhooks
  mkdir "$T/repo/.myhooks"
  printf '#!/bin/sh\n# harness/bin/milestone-check.sh commit-msg "$1" || exit 1\n' >"$T/repo/.myhooks/commit-msg"
  chmod +x "$T/repo/.myhooks/commit-msg"
  githook "$T/repo" --check >"$T/out"
  assert_grep '^WARN: milestone gate NOT installed' "$T/out"
  # nor does a real line in a hook git will not run
  printf '#!/bin/sh\nharness/bin/milestone-check.sh commit-msg "$1" || exit 1\n' >"$T/repo/.myhooks/commit-msg"
  chmod -x "$T/repo/.myhooks/commit-msg"
  githook "$T/repo" --check >"$T/out"
  assert_grep '^WARN: milestone gate NOT installed' "$T/out"
}
