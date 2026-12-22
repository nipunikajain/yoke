# Log

Dated journal, newest first, one entry per working session.

## 2026-12-22 — Fix: regression suite failed inside a generated project

- Reported by the owner from first-time-user testing: in a project made with
  `make new NAME=url-shortener`, `make yoke-test` gave 109 passed, 1 failed
  (`test_new_project_is_a_clean_committed_repo`).
- Reproduced at `c00d02e` in a temporary workspace. Root cause in both places: the bootstrap
  replaced only the template's sentence in `AGENTS.md` and said nothing when it was absent,
  and the test assumed the repository it runs in is the pristine template.
- Fix on local branch `fix-downstream-generation`; decision D-12. Not a milestone: no
  claims, trailer or evidence file.
- Fix commit `95c7d1b`. Reviewer subagent: two blockers and three should-fix findings in the
  first version of the tests and script, all applied; re-review closed all five.
- Verifier subagent, fresh clone of `95c7d1b`, macOS: "`make check`, `make doctor` and
  `make yoke-test` exit 0 with 116 passed, 0 failed in the template, in `url-shortener`, in
  `data_pipeline.v2` and in a customised copy; generated and second-generation projects are
  named correctly with a one-line AGENTS.md difference, a customised AGENTS.md is copied
  byte-identical with the stderr note, and the original failure reproduces at the parent
  commit — Linux was not tested."
- Not pushed. First-time-user findings unrelated to the fix were reported to the owner and
  not acted on.

## 2026-12-22 — M2 verified and completed

- Owner deleted `harness/hooks/commit-gate.sh`; removal committed as `98da51d`. Suite: 110
  passed, 0 failed.
- Owner approved claim change CC-1 and the "Audit exceptions" mechanism, and asked for
  `make setup`: the milestone gate is now on in this repository.
- Verifier subagent, `harness/bin/verify.sh run M2` in a temporary clone: "At commit 98da51d
  on macOS, all twelve M2 `run` claims were independently executed and VERIFIED, all three
  `read` claims were INSPECTED and hold, and integrity was ok before and after; M2-C12
  passes but is weak and its wording is inaccurate, and the gate has known gaps that the
  claims do not cover." Record: `docs/verification/M2.md`.
- The verifier's own probes found gaps the claims do not cover, recorded as ISS-20 to
  ISS-24: any non-empty approver passes; statuses other than "done" dodge the trailer rule;
  a weakened gate script is not detected; M2-C12's wording; untracked files in review.
- Still open from before: the last five review fixes were not re-reviewed (ISS-14).
- Linux untested. Codex not run. No paid compute used. `main` not changed or merged.

## 2026-12-22 — M2 implemented, not yet verified

- Owner's M2 decisions recorded as review changes R16–R20 in `docs/PLAN.md`.
- Branch `remediation-workflow`. Claims M2-C1 to M2-C15 committed before any code (`438f092`).
- Implementation commit `79d8a42`: git `commit-msg` gate (`harness/bin/milestone-check.sh`),
  `verify.sh`, `record-run.sh`, `install-githook.sh`, shared plan parser, three evidence
  levels, `--audit`; the PreToolUse gate and `HARNESS_SKIP_GATE` unregistered.
- Reviewer subagent, first pass: would not merge; two blockers (a `git mv` of code into
  `docs/` passed a completion commit; merge commits were judged against one parent) and
  fourteen should-fix findings. All applied with tests.
- Reviewer subagent, re-review: both blockers closed, no new blocker, five should-fix
  findings. All applied with tests. Those last fixes were not reviewed again (ISS-14).
- Suite at `79d8a42`, macOS: 109 passed, 1 failed. The failure is `no_legacy_gate`:
  `harness/hooks/commit-gate.sh` is still in the tree because only the owner may delete it
  (ISS-06).
- Not done: verifier run, `docs/verification/M2.md`, walkthrough, completion commit. M2's
  status stays `in progress`.
- Claim change CC-1 (M2-C12 reworded) and the "Audit exceptions" table await the owner's
  decision (ISS-18). The gate is not turned on in this repository (ISS-19).
- Owner asked for the branch to be pushed to GitHub. `main` is not changed or merged.
- Linux untested. Codex not run. No paid compute used.

## 2026-12-15 — Audit, remediation plan, M1

- Read-only audit of the template; findings H1–H9, I1–I6, S1–S3, K1–K4, P1–P5, O1–O2, U1–U2.
- Remediation plan approved by the owner with review changes R1–R15; written to `docs/PLAN.md`.
- M1 implemented on branch `remediation-safe-install`, commit `86cf895`.
- Reviewer subagent: two blockers and seven should-fix findings, all applied before the commit.
- Verifier subagent, clean clone at `86cf895`, macOS: "all ten `run` claims VERIFIED at
  86cf895ac202541a3eafd36b0b836400566a5dec and the `read` claim INSPECTED with no
  contradiction found; nothing FAILED." Record: `docs/verification/M1.md`.
- Three wording gaps the verifier found were corrected in the completion commit (README
  "never overwrites or deletes your files", D-04 record path and empty-directory note).
- Not done: Codex payload capture (deferred, needs the owner's approval). Linux untested.
- Nothing pushed, tagged or installed anywhere.
- Owner accepted M1 with its limitations, subject to a targeted re-review of the two blocker
  fixes. Reviewer subagent, by inspection: "Blocker 1: PASS / Blocker 2: PASS", no blockers,
  one should-fix (broken markers in AGENTS.md aborted adoption even without the flag) and
  nits (CRLF, missing final newline, marker-prefix lines, non-regular files at seeded paths).
  All applied with seven more tests in a follow-up commit; suite at 48. Remaining
  limitations recorded in `docs/ISSUES.md` (ISS-01 to ISS-12).
