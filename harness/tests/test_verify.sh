#!/usr/bin/env bash
# Evidence production (plan claims C5 and C6): levels, provenance, notes, integrity.

ev() { cat "$P/docs/verification/M0.md"; }
row() { grep "^| $1 |" "$P/docs/verification/M0.md" || true; }
result_of() { row "$1" | awk -F'|' '{ gsub(/ /, "", $5); print $5 }'; }
verify_rc() { run_rc bash -c 'cd "$0" && harness/bin/verify.sh "$@"' "$P" "$@"; }
# An evidence file may only be committed by a completion commit; drop it before other commits.
drop_evidence() { rm -f "$P/docs/verification/M0.md"; }

ARTIFACT_RECORDED='| M0-C3 | artifact | RECORDED | the benchmark ran | — | docs/evidence/M0-C3.json |'
ARTIFACT_VERIFIED='| M0-C3 | artifact | VERIFIED | the benchmark scored 42 | `grep -qx 42 results/out.txt` | docs/evidence/M0-C3.json |'

# record_benchmark: the "expensive" run, done once through record-run.sh, then committed.
record_benchmark() {
  (cd "$P" && harness/bin/record-run.sh M0-C3 docs/evidence/M0-C3.json results/out.txt -- \
    bash -c 'mkdir -p results && echo 42 > results/out.txt' >/dev/null)
  commit_all "$P" "Record the benchmark run"
}

# ---------------------------------------------------------------- levels

test_verify_levels_run_claim_is_verified_or_failed() {
  mk_project '| M0-C4 | run | VERIFIED | always fails | `false` | — |'
  verify_rc run M0
  assert_eq "$RC" 1 "a failing claim makes the run fail"
  assert_eq "$(result_of M0-C1)" VERIFIED "passing run claim"
  assert_eq "$(result_of M0-C4)" FAILED "failing run claim"
  ev >"$T/ev"
  assert_grep "^Verified-Commit: $(git -C "$P" rev-parse HEAD)\$" "$T/ev"
  assert_grep '^Integrity-After: ok$' "$T/ev"
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "the gate rejects FAILED evidence"
  assert_grep 'M0-C4: the evidence says FAILED' "$T/err"
}

test_verify_levels_artifact_claim_is_recorded_not_verified() {
  mk_project "$ARTIFACT_RECORDED"
  record_benchmark
  jq -e '.claim == "M0-C3" and .exit_code == 0 and (.commit | length == 40) and (.artifacts | length == 1) and (.started | length > 0) and (.runner | length > 0)' \
    "$P/docs/evidence/M0-C3.json" >/dev/null || fail "provenance file is incomplete: $(cat "$P/docs/evidence/M0-C3.json")"
  verify_rc run M0
  assert_eq "$RC" 0 "run: $(cat "$T/err")"
  assert_eq "$(result_of M0-C3)" RECORDED "artifact claim without recomputation"
  row M0-C3 >"$T/row"
  assert_grep 'not re-executed here' "$T/row"
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "RECORDED satisfies a claim that requires RECORDED: $(cat "$T/err")"
}

test_verify_levels_artifact_claim_is_verified_only_by_recomputation() {
  mk_project "$ARTIFACT_VERIFIED"
  record_benchmark
  verify_rc run M0
  assert_eq "$RC" 0 "run: $(cat "$T/err")"
  assert_eq "$(result_of M0-C3)" VERIFIED "recomputation from the raw output"
  row M0-C3 >"$T/row"
  assert_grep 'the original run was not repeated' "$T/row"
  # the recomputation fails when the raw output does not support the claim
  drop_evidence
  sed 's/grep -qx 42/grep -qx 43/' "$P/docs/PLAN.md" >"$T/p" && cat "$T/p" >"$P/docs/PLAN.md"
  printf '| CC-1 | 2026-01-01 | M0-C3 | expected score corrected | owner |\n' >>"$P/docs/PLAN.md"
  commit_all "$P" "Change the expected score"
  verify_rc run M0
  assert_eq "$RC" 1 "failing recomputation"
  assert_eq "$(result_of M0-C3)" FAILED "failed recomputation is FAILED, not RECORDED"
}

test_verify_levels_artifact_from_an_untracked_raw_output() {
  mk_project "$ARTIFACT_VERIFIED"
  printf 'results/\n' >>"$P/.gitignore"
  commit_all "$P" "Ignore raw outputs"
  record_benchmark # commits only the provenance; results/ is ignored
  [ -z "$(git -C "$P" ls-files results)" ] || fail "results/ should be untracked"
  verify_rc run M0
  assert_eq "$RC" 0 "run: $(cat "$T/err")"
  assert_eq "$(result_of M0-C3)" VERIFIED "untracked raw output, hash checked, then recomputed"
}

test_verify_levels_artifact_integrity_failures() {
  mk_project "$ARTIFACT_RECORDED"
  record_benchmark
  # the raw output is changed after the run
  printf '99\n' >"$P/results/out.txt"
  commit_all "$P" "Edit the raw output"
  verify_rc run M0
  assert_eq "$RC" 1 "tampered artifact"
  assert_eq "$(result_of M0-C3)" FAILED "hash mismatch"
  row M0-C3 >"$T/row"
  assert_grep 'artifact hash mismatch' "$T/row"
  # a bare exit code is not provenance
  drop_evidence
  printf '{"claim":"M0-C3","exit_code":0}\n' >"$P/docs/evidence/M0-C3.json"
  commit_all "$P" "Replace the provenance with an exit code"
  verify_rc run M0
  assert_eq "$RC" 1 "exit code only"
  row M0-C3 >"$T/row"
  assert_grep 'provenance is incomplete' "$T/row"
  # no provenance file at all
  drop_evidence
  git -C "$P" rm -q docs/evidence/M0-C3.json
  commit_all "$P" "Remove the provenance"
  verify_rc run M0
  assert_eq "$RC" 1 "missing provenance"
  row M0-C3 >"$T/row"
  assert_grep 'provenance file is not in the verified commit' "$T/row"
}

test_verify_levels_failed_run_is_recorded_as_failed() {
  mk_project "$ARTIFACT_RECORDED"
  set +e
  (cd "$P" && harness/bin/record-run.sh M0-C3 docs/evidence/M0-C3.json results/out.txt -- \
    bash -c 'mkdir -p results && echo partial > results/out.txt; exit 3' >/dev/null)
  RC=$?
  set -e
  assert_eq "$RC" 3 "record-run passes the exit code through"
  jq -e '.exit_code == 3' "$P/docs/evidence/M0-C3.json" >/dev/null || fail "exit code not recorded"
  commit_all "$P" "Record a failed run"
  verify_rc run M0
  assert_eq "$RC" 1 "provenance of a failed run"
  assert_eq "$(result_of M0-C3)" FAILED "a failed run is never RECORDED"
}

test_verify_levels_record_run_refuses_credentials_on_the_command_line() {
  mk_project
  local flag="--api-""key=abc123"
  run_rc bash -c "cd '$P' && harness/bin/record-run.sh M0-C3 docs/evidence/M0-C3.json out.txt -- echo $flag"
  assert_eq "$RC" 1 "credential on the command line"
  assert_grep 'Pass it through the environment' "$T/err"
  assert_missing "$P/docs/evidence/M0-C3.json"
}

test_verify_levels_read_claims_only_through_notes() {
  mk_project "$READ_CLAIM"
  verify_rc note M0 M0-C2 "too early"
  assert_eq "$RC" 1 "note without an open verification"
  verify_rc run M0
  assert_eq "$RC" 0 "run stays open for the read claim: $(cat "$T/err")"
  assert_grep 'open: 1 read claim' "$T/out"
  assert_eq "$(result_of M0-C2)" "" "no row for the read claim yet"
  ev >"$T/ev"
  assert_grep '^Integrity-After: pending' "$T/ev"
  # a note cannot stand in for execution
  verify_rc note M0 M0-C1 "looked fine to me"
  assert_eq "$RC" 1 "note on a run claim"
  assert_grep 'a note cannot stand in for it' "$T/err"
  assert_eq "$(result_of M0-C1)" VERIFIED "the run claim's row is untouched"
  verify_rc note M0 M0-C9 "no such claim"
  assert_eq "$RC" 1 "note on an unknown claim"
  # an open verification cannot be committed as complete
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "still open"
  assert_grep 'is the verification still open' "$T/err"
  # the note is sanitised into one table cell
  (cd "$P" && harness/bin/verify.sh note M0 M0-C2 "checked a | b
and the next line" >/dev/null)
  assert_eq "$(result_of M0-C2)" INSPECTED "read claim"
  row M0-C2 >"$T/row"
  assert_grep 'checked a / b and the next line' "$T/row"
  verify_rc run M0
  assert_eq "$RC" 1 "a second run while one is open"
  verify_rc close M0
  assert_eq "$RC" 0 "close: $(cat "$T/err")"
  git -C "$P" add -A
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 0 "completion after close: $(cat "$T/err")"
}

test_verify_levels_hand_edited_evidence_is_rejected() {
  mk_project '| M0-C4 | run | VERIFIED | always fails | `false` | — |'
  verify_rc run M0
  sed 's/| FAILED | exit 1/| VERIFIED | exit 0/' "$P/docs/verification/M0.md" >"$T/e" && cat "$T/e" >"$P/docs/verification/M0.md"
  assert_eq "$(result_of M0-C4)" VERIFIED "the edit took"
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "upgraded by hand"
  assert_grep 'digest mismatch' "$T/err"
}

test_verify_levels_needs_well_formed_claims() {
  mk_project '| M0-C5 | read | VERIFIED | wrong level for a read claim | — | — |'
  verify_rc run M0
  assert_eq "$RC" 1 "malformed claim"
  assert_grep 'a read claim must require INSPECTED' "$T/err"
  assert_missing "$P/docs/verification/M0.md"
  verify_rc run M5
  assert_eq "$RC" 1 "milestone without claims"
  assert_grep 'defines no claims for M5' "$T/err"
}

# ---------------------------------------------------------------- isolation and integrity

test_verify_integrity_runs_in_a_disposable_clone_at_the_exact_commit() {
  mk_project "$READ_CLAIM" \
    '| M0-C6 | run | VERIFIED | a clean detached checkout with no remote | `test -z "$(git status --porcelain)" && test -z "$(git remote)" && ! git symbolic-ref -q HEAD` | — |' \
    '| M0-C7 | run | VERIFIED | not the source checkout | `test ! -e UNCOMMITTED && test "$PWD" != "$SRC_REPO"` | — |'
  local sha
  sha="$(git -C "$P" rev-parse HEAD)"
  # The working tree is broken and dirty; the commit is fine.
  printf 'exit 1\n' >"$P/src/tool.sh"
  : >"$P/UNCOMMITTED"
  run_rc env SRC_REPO="$P" bash -c "cd '$P' && harness/bin/verify.sh run M0"
  assert_eq "$RC" 0 "run: $(cat "$T/out" "$T/err")"
  assert_eq "$(result_of M0-C1)" VERIFIED "the committed tool, not the broken working copy"
  assert_eq "$(result_of M0-C6)" VERIFIED "clean, detached, no remote"
  assert_eq "$(result_of M0-C7)" VERIFIED "a different directory"
  ev >"$T/ev"
  assert_grep "^Verified-Commit: $sha\$" "$T/ev"
  assert_grep "^Verified-Tree: $(git -C "$P" rev-parse "$sha^{tree}")\$" "$T/ev"
  local co
  co="$(sed -n 's/^open: .* Explore in //p' "$T/out")"
  [ -d "$co/.git" ] || fail "the checkout should exist while the verification is open: [$co]"
  assert_eq "$(git -C "$co" rev-parse HEAD)" "$sha" "checkout commit"
  (cd "$P" && harness/bin/verify.sh note M0 M0-C2 "read" >/dev/null && harness/bin/verify.sh close M0 >/dev/null)
  assert_missing "$co"
  assert_missing "$P/.git/yoke-verify/M0"
  assert_eq "$(cat "$P/src/tool.sh")" "exit 1" "the working copy was left alone"
  if grep -q "$co" "$P/docs/verification/M0.md"; then fail "the evidence file contains a local path"; fi
}

test_verify_integrity_detects_a_tracked_change_in_the_clone() {
  mk_project '| M0-C6 | run | VERIFIED | edits the implementation | `echo "# edited" >> src/tool.sh` | — |'
  verify_rc run M0
  assert_eq "$RC" 1 "run"
  ev >"$T/ev"
  assert_grep '^Integrity-After: FAILED (tracked files in the checkout were modified)' "$T/ev"
  stage_completion
  commit_rc -m "$DONE_MSG"
  assert_eq "$RC" 1 "the gate rejects failed integrity"
  assert_grep 'does not show both integrity checks as ok' "$T/err"
}

test_verify_integrity_detects_a_change_to_the_source_checkout() {
  mk_project '| M0-C6 | run | VERIFIED | reaches back into the source | `echo "# edited" >> "$SRC_REPO/src/tool.sh"` | — |'
  run_rc env SRC_REPO="$P" bash -c "cd '$P' && harness/bin/verify.sh run M0"
  assert_eq "$RC" 1 "run"
  ev >"$T/ev"
  assert_grep '^Integrity-After: FAILED (non-documentation files in the source checkout changed' "$T/ev"
}

test_verify_integrity_untracked_build_output_and_doc_edits_are_fine() {
  mk_project "$READ_CLAIM" '| M0-C6 | run | VERIFIED | writes a build output | `mkdir -p build && echo x > build/out` | — |'
  verify_rc run M0
  assert_eq "$RC" 0 "run: $(cat "$T/err")"
  # the owner writes docs in the source checkout while the verification is open
  mkdir -p "$P/docs/walkthroughs"
  printf '# M0\n' >"$P/docs/walkthroughs/M0-foundation.md"
  printf '\nmore\n' >>"$P/README.md"
  (cd "$P" && harness/bin/verify.sh note M0 M0-C2 "read" >/dev/null)
  verify_rc close M0
  assert_eq "$RC" 0 "close: $(cat "$T/err")"
  ev >"$T/ev"
  assert_grep '^Integrity-After: ok$' "$T/ev"
  assert_missing "$P/build"
}

test_verify_integrity_evidence_holds_no_command_output() {
  mk_project '| M0-C6 | run | VERIFIED | prints something sensitive-looking and fails | `echo "password=hunter2-in-output"; exit 1` | — |'
  verify_rc run M0
  assert_eq "$RC" 1 "run"
  if grep -q 'hunter2' "$P/docs/verification/M0.md"; then fail "command output was persisted in the evidence file"; fi
  if grep -rq 'hunter2' "$P/.git/yoke-verify" 2>/dev/null; then fail "command output was persisted in the state directory"; fi
}

# ---------------------------------------------------------------- added after the M2 review

test_verify_levels_note_rejects_anything_that_is_not_a_claim_id() {
  mk_project "$READ_CLAIM" '| M0-C4 | run | VERIFIED | always fails | `false` | — |'
  verify_rc run M0
  local nl='
'
  verify_rc note M0 "M0-C2${nl}| M0-C4 | run | VERIFIED | VERIFIED | exit 0 in 1s" "x"
  assert_eq "$RC" 1 "an ID carrying a forged row"
  assert_grep 'is not a claim ID' "$T/err"
  verify_rc note M0 'M0-C.' "x"
  assert_eq "$RC" 1 "an ID that is a pattern"
  assert_eq "$(result_of M0-C4)" FAILED "the failed run claim still says FAILED"
  assert_eq "$(grep -c '^| M0-C4 |' "$P/docs/verification/M0.md")" 1 "one row for the claim"
}

test_verify_levels_provenance_must_belong_to_the_verified_commit() {
  mk_project "$ARTIFACT_RECORDED"
  record_benchmark
  # the run names a commit that is not in this history
  jq '.commit = "0123456789abcdef0123456789abcdef01234567"' "$P/docs/evidence/M0-C3.json" >"$T/j" && cat "$T/j" >"$P/docs/evidence/M0-C3.json"
  commit_all "$P" "Point the provenance at another commit"
  verify_rc run M0
  assert_eq "$RC" 1 "foreign commit"
  row M0-C3 >"$T/row"
  assert_grep 'neither the verified commit nor an ancestor' "$T/row"
  # a provenance path that leaves the commit
  drop_evidence
  sed 's|docs/evidence/M0-C3.json|../outside.json|' "$P/docs/PLAN.md" >"$T/p" && cat "$T/p" >"$P/docs/PLAN.md"
  printf '| CC-1 | 2026-01-01 | M0-C3 | moved | owner |\n' >>"$P/docs/PLAN.md"
  commit_all "$P" "Move the provenance outside"
  verify_rc run M0
  assert_eq "$RC" 1 "path outside the commit"
  row M0-C3 >"$T/row"
  assert_grep 'unsafe provenance path' "$T/row"
}

test_verify_levels_commit_argument_selects_what_is_verified() {
  mk_project
  local good
  good="$(git -C "$P" rev-parse HEAD)"
  printf 'exit 1\n' >"$P/src/tool.sh"
  commit_all "$P" "Break the tool"
  verify_rc run M0
  assert_eq "$RC" 1 "HEAD is broken"
  assert_eq "$(result_of M0-C1)" FAILED "at HEAD"
  verify_rc run M0 "$good"
  assert_eq "$RC" 0 "the earlier commit: $(cat "$T/err")"
  assert_eq "$(result_of M0-C1)" VERIFIED "at the named commit"
  ev >"$T/ev"
  assert_grep "^Verified-Commit: $good\$" "$T/ev"
}

test_verify_integrity_lost_checkout_fails_the_close() {
  mk_project
  verify_rc run M0 --keep
  assert_eq "$RC" 0 "run --keep stays open: $(cat "$T/err")"
  local co
  co="$(sed -n 's/^open: .* Explore in //p' "$T/out")"
  [ -d "$co" ] || fail "no checkout path in the output"
  rm -rf "$co"
  verify_rc close M0
  assert_eq "$RC" 1 "close without the checkout"
  ev >"$T/ev"
  assert_grep '^Integrity-After: FAILED (the checkout is gone)' "$T/ev"
  assert_missing "$P/.git/yoke-verify/M0"
}

test_verify_levels_record_run_details() {
  mk_project
  # ordinary model arguments are not mistaken for credentials
  (cd "$P" && harness/bin/record-run.sh M0-C3 docs/evidence/M0-C3.json out.txt -- \
    bash -c 'echo "$0 $1 $2" > out.txt' --max-tokens 512 --tokenizer >/dev/null)
  jq -e '.runner == "local" and (.command | contains("--max-tokens 512"))' "$P/docs/evidence/M0-C3.json" >/dev/null ||
    fail "provenance: $(cat "$P/docs/evidence/M0-C3.json")"
  if grep -q "$(id -un)" "$P/docs/evidence/M0-C3.json"; then fail "the username was stored"; fi
  # a bad artifact path is refused before the command runs
  commit_all "$P" "Keep the tree clean"
  run_rc bash -c "cd '$P' && harness/bin/record-run.sh M0-C3 p.json /abs/out.txt -- touch RAN"
  assert_eq "$RC" 1 "absolute artifact path"
  assert_missing "$P/RAN"
  # other credential shapes
  local url="https://user:pw""@example.invalid/x"
  run_rc bash -c "cd '$P' && harness/bin/record-run.sh M0-C3 p.json out.txt -- echo $url"
  assert_eq "$RC" 1 "credentials in a URL"
}
