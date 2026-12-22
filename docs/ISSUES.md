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
| ISS-04 | Bootstrapping from a derived project copies its tracked, allowlisted files (for example an edited `README.md` or `AGENTS.md`). | A new project can inherit another project's wording. Untracked and ignored files are never copied. | D-01 | Unscheduled |
| ISS-05 | Adoption writes are not atomic. | An interrupt mid-write can leave a truncated file; `--undo` restores from the backup but reports the file as "changed since adoption". | M1 review (nit), D-02 | Unscheduled |
| ISS-06 | The command-matching gate is replaced by the git `commit-msg` gate and unregistered from both hook configurations (`79d8a42`), but the retired script `harness/hooks/commit-gate.sh` is still in the tree: only the owner may delete it. | One regression test (`no_legacy_gate`) and claim M2-C10 fail until it is deleted; M2 cannot be verified or completed. Nothing calls the script. | Audit H1–H3 | M2 (owner deletes the file) |
| ISS-07 | Without `--agents-block`, an adopted repository gets the hooks but not the written rules; the script only prints a note. | Agents in that repository are gated without being told the workflow. | D-03 | Unscheduled; by design |
| ISS-08 | Two applies in the same second can be undone in the wrong order (run directories sort by second, then process id). | Only reachable by scripting two applies back to back. | M1 review (nit) | Unscheduled |
| ISS-09 | Minimum git versions (2.28 for the scripts, 2.32 for the tests) are documented but never exercised. | Older git may fail in an untested way. | M1 verification | M4 |
| ISS-10 | Checkouts without symlink support (Windows outside WSL) are reported and left alone; skills are then not visible to Claude Code. | Unsupported platform; documented. | D-05, audit K4 | M4 (documentation) |
| ISS-11 | `block-dangerous.sh` is a short pattern list with the gaps and false positives from audit findings H5 and H6. | It stops accidents, not a determined or creative command. | Audit H5, H6 | M3 |
| ISS-12 | Codex behaviour is unverified: hook loading, matcher names, payload shape, `.codex/config.toml` keys. | The Codex half of the harness may not fire as documented. | Audit U1 | M3 (needs the owner's approval to spend Codex quota) |
| ISS-13 | M2 is implemented but not verified or completed: no `docs/verification/M2.md`, no walkthrough, no completion commit. | The M2 claims are untested by an independent verifier; treat the gate as unverified. | M2 | M2 |
| ISS-14 | The fixes applied after the second M2 review were not read by a reviewer again. | A defect in those five fixes would be caught only by the tests. | M2 review | M2 |
| ISS-15 | `git commit --no-verify` skips the gate, and the gate cannot tell `--amend` from a new commit. The audit detects both afterwards but runs nowhere automatically. | A completion commit can be made without evidence until the audit runs in CI. | M2 design | M4 (CI) |
| ISS-16 | A rebase or squash that rewrites a verified commit breaks its evidence. | The milestone must be verified again after history is rewritten. | M2 design | accepted |
| ISS-17 | The verifier's shell is not prevented from modifying files. `verify.sh` detects changes to tracked files in the clone and to non-documentation files in the working checkout only. The evidence digest catches accidental edits, not a deliberate recomputation. | Verification independence rests on the verifier following its instructions. | M2 design | accepted |
| ISS-18 | `done (pre-gate)` and the "Audit exceptions" table are accepted without evidence; they rely on the owner being the only one who writes them. "Audit exceptions" was added after the design was approved and awaits the owner's confirmation, as does claim change CC-1. | A milestone or commit can be exempted from the audit by editing `docs/PLAN.md`. | M2 review | M2 (owner decision) |
| ISS-19 | The milestone gate is not turned on in this repository (`core.hooksPath` is unset; `make setup` has not been run here). | Commits in this repository are not checked by the gate yet. | M2 | M2 (owner decision) |

## Closed

| ID | Issue | Closed by |
| :- | :- | :- |
