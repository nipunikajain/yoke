# Outstanding issues

Known limitations that were accepted, not fixed. Each has an ID, where it came from, its
effect, and the milestone expected to close it. Close an issue by moving it to the bottom
section with the commit that fixed it; never delete one.

## Open

| ID | Issue | Effect | Source | Planned |
| :- | :- | :- | :- | :- |
| ISS-01 | Linux and WSL are untested. Everything has run on macOS (BSD userland, bash 3.2) only. | A GNU/BSD difference could break install, setup or the tests on Linux. | M1 verification, "Untested" | M4 (CI on Ubuntu) |
| ISS-02 | No upgrade command. Adopting a newer Yoke over an older one reports every changed Yoke-owned file as a conflict. | Adopters must remove the old harness files by hand before re-adopting. | M1 review (nit), D-02 | Unscheduled; decide before v1.0 |
| ISS-03 | `adopt.sh --undo` removes a directory that was empty and untracked before adoption if Yoke created files in it. | The directory listing differs from the original; no file content is lost. | M1 verification | Unscheduled |
| ISS-04 | Bootstrapping from a derived project copies its tracked, allowlisted files (for example an edited `README.md` or `AGENTS.md`). | A new project can inherit another project's wording. Untracked and ignored files are never copied. The project name is rewritten when the description is untouched; a customised description is copied unchanged with a note (D-12). | D-01 | Unscheduled |
| ISS-05 | Adoption writes are not atomic. | An interrupt mid-write can leave a truncated file; `--undo` restores from the backup but reports the file as "changed since adoption". | M1 review (nit), D-02 | Unscheduled |
| ISS-07 | Without `--agents-block`, an adopted repository gets the hooks but not the written rules; the script only prints a note. | Agents in that repository are gated without being told the workflow. | D-03 | Unscheduled; by design |
| ISS-08 | Two applies in the same second can be undone in the wrong order (run directories sort by second, then process id). | Only reachable by scripting two applies back to back. | M1 review (nit) | Unscheduled |
| ISS-09 | Minimum git versions (2.28 for the scripts, 2.32 for the tests) are documented but never exercised. | Older git may fail in an untested way. | M1 verification | M4 |
| ISS-10 | Checkouts without symlink support (Windows outside WSL) are reported and left alone; skills are then not visible to Claude Code. | Unsupported platform; documented. | D-05, audit K4 | M4 (documentation) |
| ISS-11 | `block-dangerous.sh` is a short pattern list with the gaps and false positives from audit findings H5 and H6. | It stops accidents, not a determined or creative command. | Audit H5, H6 | M3 |
| ISS-12 | Codex behaviour is unverified: hook loading, matcher names, payload shape, `.codex/config.toml` keys. | The Codex half of the harness may not fire as documented. | Audit U1 | M3 (needs the owner's approval to spend Codex quota) |
| ISS-14 | The fixes applied after the second M2 review were not read by a reviewer again. | A defect in those five fixes would be caught only by the tests. | M2 review | M2 |
| ISS-15 | `git commit --no-verify` skips the gate, and the gate cannot tell `--amend` from a new commit. The audit detects both afterwards but runs nowhere automatically. | A completion commit can be made without evidence until the audit runs in CI. | M2 design | M4 (CI) |
| ISS-16 | A rebase or squash that rewrites a verified commit breaks its evidence. | The milestone must be verified again after history is rewritten. | M2 design | accepted |
| ISS-17 | The verifier's shell is not prevented from modifying files. `verify.sh` detects changes to tracked files in the clone and to non-documentation files in the working checkout only. The evidence digest catches accidental edits, not a deliberate recomputation. | Verification independence rests on the verifier following its instructions. | M2 design | accepted |
| ISS-18 | `done (pre-gate)` and the "Audit exceptions" table are accepted without evidence; they rely on the owner being the only one who writes them. The owner confirmed the "Audit exceptions" mechanism on 2026-12-22. | A milestone or commit can be exempted from the audit by editing `docs/PLAN.md`. | M2 review; verifier | accepted |
| ISS-20 | The gate checks that a claim change has a non-empty "Approved by" cell, not who approved. The verifier weakened a claim with the approver "nobody at all" and the hook and audit accepted it. | A claim can be weakened without the owner; only a person reading the ledger would notice. | M2 verifier | M4 (decide: accept, or require a fixed approver value) |
| ISS-21 | Only statuses beginning with "done" require the trailer and evidence. `complete` or `finished` are accepted by the hook and the audit. | A milestone can be shown as finished without evidence by using another word. | M2 verifier | M3 |
| ISS-22 | The hook and the audit run the working-tree copy of `milestone-check.sh`. A commit that weakens the script is not detected; only its removal is. | The gate can be changed by the thing it checks. | M2 verifier (by reading, not executed) | M4 (CI runs the audit from a trusted revision) |
| ISS-23 | Claim M2-C12 says no commit had been made under the gate at the verified commit. Two had (`4af682e`, `98da51d`); neither touches a status, evidence file or claim, so the audit result is still trivial. The wording could not be changed in the completion commit. | The claim text is inaccurate on that point; the audit is first meaningfully exercised by the M2 completion commit itself. | M2 verifier | M3 (reword through the ledger) |
| ISS-24 | The reviewer's default `git diff HEAD` does not show untracked files; they are reviewed only when named. | A new file can miss review if nobody lists it. | M2 verifier | M3 |

## Closed

| ID | Issue | Closed by |
| :- | :- | :- |
| ISS-06 | The command-matching gate `commit-gate.sh`, with `HARNESS_SKIP_GATE` and audit findings H1–H3. | Replaced by the `commit-msg` gate in `79d8a42`; script deleted by the owner, removal committed in `98da51d`. |
| ISS-13 | M2 implemented but not verified or completed. | Verified at `98da51d` (`docs/verification/M2.md`); the M2 completion commit. |
| ISS-19 | The milestone gate was not turned on in this repository. | Owner asked for `make setup` on 2026-12-22; `core.hooksPath = harness/githooks` (local git config, not a commit). |
