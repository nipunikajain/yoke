# Log

Dated journal, newest first, one entry per working session.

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
