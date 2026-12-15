#!/usr/bin/env bash
# The milestone gate (audit findings H1, H2, H3; plan claims C2, C3, C4, C7).
# Every commit below is a real `git commit` going through harness/githooks/commit-msg.

audit_rc() { run_rc bash -c "cd '$P' && harness/bin/milestone-check.sh --audit"; }

# ---------------------------------------------------------------- completion commits

test_gate_completion_valid_commit_is_accepted() {
  mk_project "$READ_CLAIM"
  verify_m0
  stage_completion
  printf '\nA scoreboard row.\n' >>"$P/README.md"
  printf 'notes\n' >"$P/docs/notes.md"
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "valid completion commit: $(cat "$T/err")"
  audit_rc
  assert_eq "$RC" 0 "audit after a valid completion: $(cat "$T/err")"
}

test_gate_completion_needs_evidence() {
  mk_project
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "no evidence"
  assert_grep 'docs/verification/M0.md is not in this commit' "$T/err"
  assert_eq "$(git -C "$P" rev-list --count HEAD)" 2 "no commit was made"
}

test_gate_completion_rejects_evidence_for_a_commit_that_is_not_an_ancestor() {
  mk_project
  git -C "$P" switch -q -c side
  printf 'echo side\n' >"$P/src/tool.sh"
  commit_all "$P" "Side work"
  (cd "$P" && harness/bin/verify.sh run M0 >/dev/null 2>&1)
  git -C "$P" stash -q -u
  git -C "$P" switch -q main
  git -C "$P" stash pop -q
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "evidence from another branch"
  assert_grep "is not this commit's parent or an ancestor" "$T/err"
}

test_gate_completion_rejects_code_committed_after_the_verified_commit() {
  mk_project
  verify_m0
  printf 'echo changed after verification\n' >"$P/src/tool.sh"
  git -C "$P" add src/tool.sh
  commit_rc -m "Tweak the tool"
  assert_eq "$RC" 0 "an ordinary implementation commit passes"
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "implementation moved on after verification"
  assert_grep 'outside docs/ and README.md differ from the verified commit' "$T/err"
  assert_grep 'src/tool.sh' "$T/err"
}

test_gate_completion_rejects_code_staged_in_the_completion_commit_itself() {
  mk_project
  verify_m0
  stage_completion
  # staged with the rest
  printf 'echo sneaked in\n' >"$P/src/tool.sh"
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "code staged alongside the docs"
  assert_grep 'src/tool.sh' "$T/err"
  # only in the working tree, pulled in by -a
  git -C "$P" restore --staged src/tool.sh
  commit_rc -a -m "$DONE_MSG"
  assert_eq "$RC" 1 "code pulled in by commit -a"
  # pulled in by a pathspec
  commit_rc -m "$DONE_MSG" -- docs src/tool.sh
  assert_eq "$RC" 1 "code pulled in by a pathspec"
  # left out of the commit: the snapshot is docs only, so it passes
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "unstaged code is not part of the snapshot: $(cat "$T/err")"
  assert_eq "$(git -C "$P" status --porcelain)" " M src/tool.sh" "the code change is still uncommitted"
}

test_gate_completion_needs_a_non_empty_walkthrough() {
  mk_project
  verify_m0
  set_status "$P" M0 done
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "no walkthrough"
  assert_grep 'no docs/walkthroughs/M0-\*.md' "$T/err"
  mkdir -p "$P/docs/walkthroughs"
  : >"$P/docs/walkthroughs/M0-foundation.md"
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "empty walkthrough"
  assert_grep 'is empty' "$T/err"
}

test_gate_completion_needs_the_done_status() {
  mk_project
  verify_m0
  stage_completion
  set_status "$P" M0 "in progress"
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "status not done"
  assert_grep "does not give it the status 'done'" "$T/err"
}

test_gate_completion_respects_required_levels() {
  mk_project "$READ_CLAIM"
  # A run claim "satisfied" by INSPECTED, in a file whose digest is valid.
  fake_evidence INSPECTED '| M0-C2 | read | INSPECTED | INSPECTED | read it |'
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "INSPECTED for a run claim"
  assert_grep 'M0-C1 requires VERIFIED but the evidence is INSPECTED' "$T/err"
  fake_evidence RECORDED '| M0-C2 | read | INSPECTED | INSPECTED | read it |'
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "RECORDED for a claim that requires VERIFIED"
  assert_grep 'M0-C1 requires VERIFIED but the evidence is RECORDED' "$T/err"
  fake_evidence FAILED '| M0-C2 | read | INSPECTED | INSPECTED | read it |'
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "FAILED"
  fake_evidence VERIFIED
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "a read claim with no evidence"
  assert_grep 'M0-C2: no evidence' "$T/err"
  fake_evidence VERIFIED '| M0-C2 | read | INSPECTED | INSPECTED | read it |'
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "all levels met: $(cat "$T/err")"
}

# ---------------------------------------------------------------- how the message arrives

test_gate_message_is_read_however_it_is_supplied() {
  mk_project
  stage_completion # no evidence, so every form below must be rejected
  printf '%s\n' "$DONE_MSG" >"$T/msg"
  # The trailer was read if and only if the gate goes on to look for the evidence.
  seen() {
    assert_eq "$RC" 1 "$1"
    assert_grep 'docs/verification/M0.md is not in this commit' "$T/err"
    if grep -q 'needs the trailer' "$T/err"; then fail "$1: the trailer was not read"; fi
  }
  commit_rc -m "$DONE_MSG"
  seen "-m"
  commit_rc -F "$T/msg"
  seen "-F"
  commit_rc -m "Complete the foundation" -m "Milestone: M0"
  seen "two -m paragraphs"
  run_rc git -c user.name=someone -C "$P" commit -q -F "$T/msg"
  seen "git -c ... -C ..."
  run_rc bash -c "(cd '$P' && git commit -q -F '$T/msg')"
  seen "subshell"
  run_rc env GIT_EDITOR="cp '$T/msg'" git -C "$P" commit -q
  seen "message written by an editor"
  printf 'Complete the foundation\r\n\r\nMilestone: M0  \r\n' >"$T/crlf"
  commit_rc -F "$T/crlf"
  seen "CRLF and trailing spaces"
  printf 'Complete the foundation\n\nMilestone: M0\nCo-Authored-By: Someone <s@example.invalid>\n' >"$T/two"
  commit_rc -F "$T/two"
  seen "trailer among other trailers"
  # A line that only looks like the trailer, outside the trailer block, is not one.
  printf 'Complete the foundation\n\nMilestone: M0\n\nA closing paragraph.\n' >"$T/body"
  commit_rc -F "$T/body"
  assert_eq "$RC" 1 "trailer-like line in the body"
  assert_grep 'needs the trailer' "$T/err"
  assert_eq "$(git -C "$P" rev-list --count HEAD)" 2 "no commit was made"
}

test_gate_message_mentioning_a_milestone_is_not_a_completion() {
  mk_project
  local m
  for m in "Fix build on M4 Mac" "M0 follow-up: tidy the tool" "m0: lower case" "Milestone 0 groundwork" "Refs Milestone: M0 in prose"; do
    printf '# %s\n' "$m" >>"$P/src/tool.sh"
    git -C "$P" add -A
    commit_rc -m "$m"
    assert_eq "$RC" 0 "message [$m]: $(cat "$T/err")"
  done
  # and after the milestone is complete, a follow-up that names it still passes
  verify_m0
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "completion: $(cat "$T/err")"
  printf '# later\n' >>"$P/src/tool.sh"
  git -C "$P" add -A
  commit_rc -m "M0: fix a typo found later"
  assert_eq "$RC" 0 "follow-up naming a finished milestone: $(cat "$T/err")"
}

# ---------------------------------------------------------------- missing trailers

test_gate_trailer_is_required_when_a_milestone_is_marked_done() {
  mk_project
  verify_m0
  stage_completion
  commit_rc -m "Wrap up the foundation"
  assert_eq "$RC" 1 "done without the trailer"
  assert_grep "needs the trailer line 'Milestone: M0'" "$T/err"
  # evidence alone, status untouched
  set_status "$P" M0 "in progress"
  git -C "$P" add -A
  commit_rc -m "Add evidence"
  assert_eq "$RC" 1 "evidence without the trailer"
  assert_grep "needs the trailer line 'Milestone: M0'" "$T/err"
}

test_gate_trailer_audit_reports_a_commit_that_skipped_the_hook() {
  mk_project
  stage_completion # no evidence at all
  commit_rc --no-verify -m "Wrap up the foundation"
  assert_eq "$RC" 0 "--no-verify skips the local hook"
  audit_rc
  assert_eq "$RC" 1 "audit"
  assert_grep "needs the trailer line 'Milestone: M0'" "$T/err"
  # the same with the trailer but nothing behind it
  git -C "$P" commit -q --no-verify --amend -m "$DONE_MSG"
  audit_rc
  assert_eq "$RC" 1 "audit of an empty completion commit"
  assert_grep 'docs/verification/M0.md is not in this commit' "$T/err"
}

test_gate_trailer_audit_reports_done_without_a_completion_commit() {
  mk_source
  P="$T/old"
  mkdir -p "$P"
  cp -R "$T/src/harness" "$P/harness"
  write_plan "$P" done
  git -C "$P" init -q -b main
  commit_all "$P" "Everything at once, before the gate could check it"
  printf 'x\n' >"$P/file"
  commit_all "$P" "Later work"
  audit_rc
  assert_eq "$RC" 1 "audit"
  assert_grep "M0 is marked done in docs/PLAN.md but no commit" "$T/err"
  # an explicit pre-gate status is reported, not failed
  set_status "$P" M0 "done (pre-gate)"
  commit_all "$P" "Mark the milestone as predating the gate"
  audit_rc
  assert_eq "$RC" 0 "audit with a pre-gate status: $(cat "$T/err")"
  assert_grep "M0 has status 'done (pre-gate)'; it is reported, not checked" "$T/out"
}

# ---------------------------------------------------------------- changes to approved claims

test_gate_claim_change_needs_a_ledger_row() {
  mk_project "$READ_CLAIM"
  local plan="$P/docs/PLAN.md"
  # weaken a claim
  sed 's/`bash src\/tool.sh`/`true`/' "$plan" >"$T/p" && cat "$T/p" >"$plan"
  git -C "$P" add -A
  commit_rc -m "Simplify a claim"
  assert_eq "$RC" 1 "changed claim without a ledger row"
  assert_grep "claim M0-C1 was changed or removed" "$T/err"
  # with a ledger row that names another claim: still rejected
  printf '| CC-1 | 2026-01-01 | M0-C2 | wrong claim named | owner |\n' >>"$plan"
  git -C "$P" add -A
  commit_rc -m "Simplify a claim"
  assert_eq "$RC" 1 "ledger row for a different claim"
  # with the right row: accepted
  printf '| CC-2 | 2026-01-01 | M0-C1 | the tool check moved into the suite | owner |\n' >>"$plan"
  git -C "$P" add -A
  commit_rc -m "Simplify a claim"
  assert_eq "$RC" 0 "changed claim with its ledger row: $(cat "$T/err")"
  # removing a claim
  grep -v '^| M0-C2 ' "$plan" >"$T/p" && cat "$T/p" >"$plan"
  git -C "$P" add -A
  commit_rc -m "Drop a claim"
  assert_eq "$RC" 1 "removed claim without a ledger row"
  assert_grep "claim M0-C2 was changed or removed" "$T/err"
}

test_gate_claim_change_ignores_realignment_and_additions() {
  mk_project
  local plan="$P/docs/PLAN.md"
  sed 's/^| M0-C1 | run | VERIFIED |/|  M0-C1  |   run   |  VERIFIED  |/' "$plan" >"$T/p" && cat "$T/p" >"$plan"
  git -C "$P" add -A
  commit_rc -m "Re-align the claims table"
  assert_eq "$RC" 0 "whitespace only: $(cat "$T/err")"
  awk '/M0-C1/ { print; print "| M0-C9 | run | VERIFIED | one more check | `true` | — |"; next } { print }' "$plan" >"$T/p" && cat "$T/p" >"$plan"
  git -C "$P" add -A
  commit_rc -m "Add a claim"
  assert_eq "$RC" 0 "an added claim needs no ledger row: $(cat "$T/err")"
}

test_gate_claim_change_is_reported_by_the_audit_and_blocks_completion() {
  mk_project
  verify_m0
  # claims edited after verification, in the completion commit, with a ledger row
  sed 's/the tool runs | `bash/the tool exists | `bash/' "$P/docs/PLAN.md" >"$T/p" && cat "$T/p" >"$P/docs/PLAN.md"
  printf '| CC-1 | 2026-01-01 | M0-C1 | reworded | owner |\n' >>"$P/docs/PLAN.md"
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "claims changed after verification"
  assert_grep 'its claims differ from those at the verified commit' "$T/err"
  # a silent change that skipped the hook is found by the audit
  git -C "$P" reset -q
  git -C "$P" checkout -q -- docs/PLAN.md
  sed 's/`bash src\/tool.sh`/`true`/' "$P/docs/PLAN.md" >"$T/p" && cat "$T/p" >"$P/docs/PLAN.md"
  git -C "$P" add docs/PLAN.md
  commit_rc --no-verify -m "Quietly weaken a claim"
  audit_rc
  assert_eq "$RC" 1 "audit"
  assert_grep "claim M0-C1 was changed or removed" "$T/err"
}

# ---------------------------------------------------------------- plan parser

test_gate_plan_parser_handles_escaped_pipes_and_extra_columns() {
  mk_source
  cat >"$T/plan.md" <<'PLAN'
| ID | Name | Owner | Status | Done when |
| :- | :- | :- | :- | :- |
| M7 | Thing | me | in progress | x |

| Claim | Type | Notes | Requires | Acceptance criteria | Command | Provenance |
| :- | :- | :- | :- | :- | :- | :- |
| M7-C1 | run | n | VERIFIED | counts lines | `cat f \| wc -l` | — |
| M7-C2 | artifact | n | RECORDED | a run happened | - | docs/evidence/M7-C2.json |
| M7-C3 | read | n | VERIFIED | wrong level | — | — |
PLAN
  (
    . "$T/src/harness/bin/lib-plan.sh"
    plan_awk claims M7 <"$T/plan.md" | tr "$US" '~' >"$T/claims"
    plan_awk status M7 <"$T/plan.md" | tr "$US" '~' >"$T/status"
    plan_awk claims M7 <"$T/plan.md" >"$T/raw"
    plan_validate "$T/raw" >"$T/problems"
  )
  assert_eq "$(sed -n 1p "$T/claims")" 'M7-C1~run~VERIFIED~cat f | wc -l~' "escaped pipe"
  assert_eq "$(sed -n 2p "$T/claims")" 'M7-C2~artifact~RECORDED~~docs/evidence/M7-C2.json' "empty command"
  assert_eq "$(cat "$T/status")" 'M7~in progress' "status column found by name"
  assert_eq "$(cat "$T/problems")" 'M7-C3: a read claim must require INSPECTED' "validation"
}

test_gate_trailer_is_required_when_the_plan_first_appears_already_done() {
  # Regression: comparing against an empty earlier table used to skip the check.
  mk_source
  "$T/src/harness/bin/new-project.sh" proj "$T" >/dev/null 2>&1
  P="$T/proj"
  write_plan "$P" done
  git -C "$P" add -A
  commit_rc -m "Add a plan that already says done"
  assert_eq "$RC" 1 "a plan that arrives with a milestone done"
  assert_grep "needs the trailer line 'Milestone: M0'" "$T/err"
}

test_gate_claim_change_catches_removing_every_claim() {
  # Regression: an empty new claims table used to hide the removal.
  mk_project
  grep -v '^| M0-C1 ' "$P/docs/PLAN.md" >"$T/p" && cat "$T/p" >"$P/docs/PLAN.md"
  git -C "$P" add -A
  commit_rc -m "Drop the claims"
  assert_eq "$RC" 1 "all claims removed"
  assert_grep "claim M0-C1 was changed or removed" "$T/err"
}

# ---------------------------------------------------------------- added after the M2 review

test_gate_completion_rejects_a_code_file_renamed_into_docs() {
  mk_project
  verify_m0
  git -C "$P" mv src/tool.sh docs/tool.sh
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "a rename that takes a code file away"
  assert_grep 'src/tool.sh' "$T/err"
}

test_gate_completion_accepts_non_ascii_doc_names() {
  mk_project
  verify_m0
  set_status "$P" M0 done
  mkdir -p "$P/docs/walkthroughs"
  printf '# M0\n' >"$P/docs/walkthroughs/M0-überblick.md"
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "a walkthrough with a non-ASCII name: $(cat "$T/err")"
}

test_gate_completion_rejects_evidence_for_another_tree() {
  mk_project
  fake_evidence VERIFIED
  local f="$P/docs/verification/M0.md"
  grep -v '^Digest: ' "$f" | sed "s/^Verified-Tree: .*/Verified-Tree: $(git -C "$P" rev-parse 'HEAD~1^{tree}')/" >"$T/e"
  cat "$T/e" >"$f"
  (
    . "$T/src/harness/bin/lib-plan.sh"
    echo "Digest: $(evidence_digest "$f")" >>"$f"
  )
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "valid digest, wrong tree"
  assert_grep "names a tree that is not the verified commit's" "$T/err"
}

test_gate_completion_survives_a_merge_commit() {
  mk_project
  git -C "$P" switch -q -c work
  verify_m0
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "completion on the branch: $(cat "$T/err")"
  git -C "$P" switch -q main
  printf 'unrelated\n' >"$P/other.txt"
  commit_all "$P" "Unrelated work on main"
  run_rc git -C "$P" merge -q --no-ff work -m "Merge the finished milestone"
  assert_eq "$RC" 0 "merging a branch that completed a milestone: $(cat "$T/err")"
  assert_eq "$(git -C "$P" rev-list --count --merges HEAD)" 1 "a merge commit exists"
  audit_rc
  assert_eq "$RC" 0 "audit across the merge: $(cat "$T/err")"
  # a merge that itself marks something done is still caught
  git -C "$P" switch -q -c side
  printf 'side\n' >"$P/side.txt"
  commit_all "$P" "Side work"
  git -C "$P" switch -q main
  printf 'more\n' >>"$P/other.txt"
  commit_all "$P" "More work on main"
  git -C "$P" merge -q --no-ff --no-commit side
  set_status "$P" M1 done
  git -C "$P" add -A
  commit_rc -m "Merge side"
  assert_eq "$RC" 1 "a merge that marks a milestone done"
  assert_grep "needs the trailer line 'Milestone: M1'" "$T/err"
}

test_gate_trailer_status_wording_cannot_dodge_the_gate() {
  mk_project
  local st
  for st in "Done" "**done**" "DONE"; do
    set_status "$P" M0 "$st"
    git -C "$P" add -A
    commit_rc -m "Mark it"
    assert_eq "$RC" 1 "status [$st] without the trailer"
    assert_grep "needs the trailer line 'Milestone: M0'" "$T/err"
  done
  for st in "done (see the log)" "done ✅" "Done-ish"; do
    set_status "$P" M0 "$st"
    git -C "$P" add -A
    commit_rc -m "Mark it"
    assert_eq "$RC" 1 "status [$st]"
    assert_grep "must be exactly 'done'" "$T/err"
  done
  # lower-case headers are still found
  set_status "$P" M0 done
  sed 's/^| ID | Name | Status | Done when |/| id | name | status | done when |/' "$P/docs/PLAN.md" >"$T/p" && cat "$T/p" >"$P/docs/PLAN.md"
  git -C "$P" add -A
  commit_rc -m "Mark it"
  assert_eq "$RC" 1 "lower-case header"
  assert_grep "needs the trailer line 'Milestone: M0'" "$T/err"
  # the audit refuses the same wordings if they got in without the hook
  set_status "$P" M0 "done (see the log)"
  git -C "$P" add -A
  commit_rc --no-verify -m "Mark it"
  audit_rc
  assert_eq "$RC" 1 "audit"
  assert_grep "must be exactly 'done'" "$T/err"
}

test_gate_trailer_audit_catches_an_amended_completion_commit() {
  mk_project
  verify_m0
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "completion: $(cat "$T/err")"
  # The hook cannot tell an amend from a new commit, so this gets through locally...
  printf 'echo sneaked in\n' >"$P/src/tool.sh"
  git -C "$P" add -A
  commit_rc --amend -m "Complete the foundation"
  assert_eq "$RC" 0 "the documented limit: amend is not seen by the hook"
  # ...and the audit reports it.
  audit_rc
  assert_eq "$RC" 1 "audit after the amend"
  assert_grep "needs the trailer line 'Milestone: M0'" "$T/err"
}

test_gate_trailer_audit_refuses_a_shallow_clone() {
  mk_project
  git clone -q --depth 1 "file://$P" "$T/shallow"
  run_rc bash -c "cd '$T/shallow' && harness/bin/milestone-check.sh --audit"
  assert_eq "$RC" 1 "shallow clone"
  assert_grep 'shallow clone' "$T/err"
}

test_gate_claim_change_needs_a_reason_and_an_approver() {
  mk_project
  local plan="$P/docs/PLAN.md"
  sed 's/`bash src\/tool.sh`/`true`/' "$plan" >"$T/p" && cat "$T/p" >"$plan"
  printf '| CC-1 | 2026-01-01 | M0-C1 | | |\n' >>"$plan"
  git -C "$P" add -A
  commit_rc -m "Simplify a claim"
  assert_eq "$RC" 1 "ledger row with nothing in it"
  assert_grep "needs both a reason" "$T/err"
  printf '| CC-2 | 2026-01-01 | M0-C10 | names a different claim whose ID merely starts the same | owner |\n' >>"$plan"
  git -C "$P" add -A
  commit_rc -m "Simplify a claim"
  assert_eq "$RC" 1 "M0-C10 does not cover M0-C1"
  printf '| CC-3 | 2026-01-01 | M0-C1, M0-C2 | moved into the suite | owner |\n' >>"$plan"
  git -C "$P" add -A
  commit_rc -m "Simplify a claim"
  assert_eq "$RC" 0 "a justified row naming the claim: $(cat "$T/err")"
}

test_gate_plan_parser_skips_fenced_examples() {
  mk_source
  printf '| ID | Name | Status |\n| :- | :- | :- |\n| M7 | Thing | todo |\n\n```\n| ID | Name | Status |\n| M7 | Example | done |\n| Claim | Type | Requires | Command | Provenance |\n| M7-C1 | run | VERIFIED | `true` | - |\n```\n' >"$T/plan.md"
  (
    . "$T/src/harness/bin/lib-plan.sh"
    plan_awk status <"$T/plan.md" | tr "$US" '~' >"$T/status"
    plan_awk claims <"$T/plan.md" >"$T/claims"
  )
  assert_eq "$(cat "$T/status")" 'M7~todo' "status from the real table only"
  assert_eq "$(cat "$T/claims")" '' "no claims from the fenced example"
}

# ---------------------------------------------------------------- added after the M2 re-review

test_gate_trailer_audit_checks_commits_that_remove_the_gate() {
  mk_project
  git -C "$P" rm -q --cached harness/bin/milestone-check.sh
  sed 's/`bash src\/tool.sh`/`true`/' "$P/docs/PLAN.md" >"$T/p" && cat "$T/p" >"$P/docs/PLAN.md"
  git -C "$P" add docs/PLAN.md
  commit_rc --no-verify -m "Weaken a claim while the gate is out of the tree"
  git -C "$P" add harness/bin/milestone-check.sh
  commit_rc --no-verify -m "Put the gate back"
  audit_rc
  assert_eq "$RC" 1 "audit"
  assert_grep 'removes harness/bin/milestone-check.sh' "$T/err"
  assert_grep 'claim M0-C1 was changed or removed' "$T/err"
}

test_gate_trailer_audit_exception_is_reported_not_checked() {
  mk_project
  stage_completion
  commit_rc --no-verify -m "Wrap up without evidence"
  local bad
  bad="$(git -C "$P" rev-parse HEAD)"
  audit_rc
  assert_eq "$RC" 1 "audit before the exception"
  # an exception without an approver changes nothing
  printf '\n## Audit exceptions\n\n| Commit | Reason | Approved by |\n| :- | :- | :- |\n| %s | slipped past the hook | |\n' "${bad:0:10}" >>"$P/docs/PLAN.md"
  commit_all "$P" "List the commit"
  audit_rc
  assert_eq "$RC" 1 "exception without an approver"
  sed "s/| slipped past the hook | |/| slipped past the hook | the owner |/" "$P/docs/PLAN.md" >"$T/p" && cat "$T/p" >"$P/docs/PLAN.md"
  commit_all "$P" "Approve the exception"
  audit_rc
  assert_grep "listed under 'Audit exceptions': slipped past the hook (approved by the owner)" "$T/out"
  # the commit is no longer an error, but M0 is still "done" with no completion commit
  assert_eq "$RC" 1 "the end state is still checked"
  assert_grep 'M0 is marked done' "$T/err"
  if grep -q "needs the trailer" "$T/err"; then fail "the excepted commit was still checked"; fi
}

test_gate_trailer_audit_rejects_a_bad_revision() {
  mk_project
  run_rc bash -c "cd '$P' && harness/bin/milestone-check.sh --audit no-such-branch"
  assert_eq "$RC" 1 "unknown revision"
  assert_grep 'is not a commit' "$T/err"
}

test_gate_claim_change_in_a_merge_needs_its_own_ledger_row() {
  mk_project
  local plan="$P/docs/PLAN.md"
  git -C "$P" switch -q -c side
  sed 's/`bash src\/tool.sh`/`bash src\/tool.sh --side`/' "$plan" >"$T/p" && cat "$T/p" >"$plan"
  printf '| CC-1 | 2026-01-01 | M0-C1 | side branch change | owner |\n' >>"$plan"
  commit_all "$P" "Change the claim on the side branch"
  git -C "$P" switch -q main
  printf 'x\n' >"$P/other.txt"
  commit_all "$P" "Work on main"
  git -C "$P" merge -q --no-ff --no-commit side
  # the merge rewrites the claim a third way, relying on the side branch's ledger row
  sed 's/`bash src\/tool.sh --side`/`true`/' "$plan" >"$T/p" && cat "$T/p" >"$plan"
  git -C "$P" add -A
  commit_rc -m "Merge side"
  assert_eq "$RC" 1 "a claim changed by the merge itself"
  assert_grep 'claim M0-C1 was changed or removed' "$T/err"
  printf '| CC-2 | 2026-01-02 | M0-C1 | simplified during the merge | owner |\n' >>"$plan"
  git -C "$P" add -A
  commit_rc -m "Merge side"
  assert_eq "$RC" 0 "with its own ledger row: $(cat "$T/err")"
}

test_gate_completion_rejects_duplicate_rows_and_blank_walkthroughs() {
  mk_project
  fake_evidence FAILED '| M0-C1 | run | VERIFIED | VERIFIED | a second row |'
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "two rows for one claim"
  assert_grep 'more than one row' "$T/err"
  fake_evidence VERIFIED
  printf ' \n\n' >"$P/docs/walkthroughs/M0-foundation.md"
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "whitespace-only walkthrough"
  assert_grep 'is empty' "$T/err"
}

test_gate_trailer_is_required_to_replace_or_delete_evidence() {
  mk_project
  verify_m0
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "completion: $(cat "$T/err")"
  rm "$P/docs/verification/M0.md"
  ln -s ../PLAN.md "$P/docs/verification/M0.md"
  git -C "$P" add -A
  commit_rc -m "Tidy docs"
  assert_eq "$RC" 1 "evidence replaced by a symlink"
  assert_grep "needs the trailer line 'Milestone: M0'" "$T/err"
  git -C "$P" rm -q -f --cached docs/verification/M0.md
  rm "$P/docs/verification/M0.md"
  commit_rc -m "Tidy docs"
  assert_eq "$RC" 1 "evidence deleted"
}
