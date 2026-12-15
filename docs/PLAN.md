# Plan: Yoke — remediation roadmap to the first stable release

Status: APPROVED by the owner on 2026-12-15, with review changes R1–R20 folded in below.

## Context

Yoke is a template that gives Claude Code and Codex the same instructions, skills, subagents
and hooks. A read-only audit on 2026-12-15 found that the hooks fire but are easy to get past,
that setup and bootstrap can destroy or leak user content, that the documented milestone flow
cannot be followed literally, and that nothing runs the checks automatically. Finding IDs used
below (H1–H9, I1–I6, S1–S3, K1–K4, P1–P5, O1–O2, U1–U2) refer to that audit.

The owner asked for a remediation plan in four milestones leading to a first stable
open-source release, keeping the architecture lightweight and dependency-free beyond `jq`.

The stated risk is controls that look stronger than they are. Every gate in this plan is
either deterministic and tested, or described plainly as the agent's judgment.

## Review changes

| # | Change | Where it lands |
| :- | :- | :- |
| R1 | Resequencing approved: test runner and fail-closed hooks move to M1, the gate rework moves to M2 | Milestones table |
| R2 | Completion marker is a `Milestone: MN` commit trailer | M2 |
| R3 | `HARNESS_SKIP_GATE` is removed; history auditing stays | M2, M4 |
| R4 | Existing git hook managers are preserved; Yoke prints manual integration steps | M2 |
| R5 | `AGENTS.md` in an adopted repo is changed only as a marked block behind an explicit flag | M1 (`adopt.sh --agents-block`) |
| R6 | Verifier permissions are not widened; evidence is produced by a script (see R11) | M2 |
| R7 | M0 uses the same verification flow as every other milestone | M2 (`plan-project`) |
| R8 | Automatic `ruff check --fix` is removed from the formatter hook | M3 |
| R9 | Supported platforms: macOS, Linux, Windows through WSL | M4 |
| R10 | Codex quota is not spent without explicit approval; the payload capture is deferred | M3 (blocked on approval) |
| R11 | Plain Bash for tests; no test framework | M1 (`harness/tests/`) |
| R12 | Installation: immutable committed source (`git archive HEAD`), explicit distribution allowlist, full preflight before any change, permissions never broadened silently, idempotent, recoverable, preservation tested | M1 |
| R13 | Verification: independent verifier, implementation cannot be modified while verified, simplest enforceable evidence mechanism, INSPECTED never satisfies a claim that needs execution, evidence names the exact commit | M2 |
| R14 | Milestone consistency: PLAN status must match completion commits and valid evidence; missing trailers are detected by consistency checks; the gate validates the staged snapshot, including code in the completion commit itself | M2, M4 |
| R16 | Claims are a structured table in this file, defined before implementation, each with ID, type, acceptance criteria and required evidence level; changes to approved claims are recorded and justified | M2 ("Claims", "Claim changes") |
| R17 | The verifier keeps shell access; verification uses a disposable isolated checkout at the exact commit with integrity checks before and after, evidence persisted separately, limits documented, no claim that modification is prevented | M2 ("Verification") |
| R18 | Three evidence levels, VERIFIED, RECORDED, INSPECTED; expensive runs need structured provenance and artifact integrity, not just an exit code; metrics may be recomputed from raw outputs; the gate respects each claim's required level and never upgrades | M2 ("Evidence levels") |
| R19 | Completion commits stay restricted to `docs/` and `README.md` | M2 ("Gate") |
| R20 | M1 accepted with its limitations after a targeted re-review of the two blocker fixes; limitations recorded as outstanding issues; no merge into main | `docs/ISSUES.md`, `docs/LOG.md` |
| R15 | Privacy: fixtures and logs are sanitized; no credentials, raw secrets or sensitive command arguments are persisted | M3, M4 |

## Release strategy

| Version | Meaning | Reached when |
| :- | :- | :- |
| v0.9 | Internal research readiness: safe to install, workflow followable, enforcement honest | M1, M2 and M3 complete |
| v1.0 | Public open-source readiness: CI on both platforms, diagnostics that fail, documented limits | M4 complete |

The owner creates and pushes tags. Agents never push, publish or tag.

## Milestones

| ID | Name | Risk | Status | Done when |
| :- | :- | :- | :- | :- |
| M1 | Safe installation and existing-repository adoption | No | done (pre-gate) | `make yoke-test` passes; adoption into a populated repo changes none of its content and is a no-op the second time; bootstrap cannot copy untracked files; hooks block when `jq` is missing; walkthrough; committed |
| M2 | Workflow and instruction correctness, including the milestone gate | No | in progress | The documented flow completes end to end in a scratch project including M0; every H1 bypass and H3 false positive from the audit behaves correctly; PLAN/commit/evidence consistency check passes on this repo; walkthrough; committed |
| M3 | Reliable enforcement and hook behaviour | Codex quota (one capture run, needs approval) | todo | Every audit probe row has its intended outcome; one edit leaves other dirty files byte-identical; no doc calls the safety hook a guarantee; logs hold no command text; walkthrough; committed |
| M4 | Testing, diagnostics, portability and release readiness | No | todo | CI green on macOS and Ubuntu from a fresh clone; `yoke-doctor` exits non-zero on a broken hook; history audit passes; walkthrough; committed |

M1 was completed before the gate in M2 existed, so its status reads `done (pre-gate)`: its
evidence is `docs/verification/M1.md` in the earlier free-form format, and the audit reports
it without checking it.

Key ordering decision: the test runner comes first so every later fix lands with a regression
test, and the gate is rebuilt in the same milestone that rewrites the workflow it enforces.
M2 and M3 are independent of each other and both depend only on M1.

## M1 — Safe installation and existing-repository adoption

Findings: P1, P2, P3, P5 (install half), I4, H4, K4 (symlink handling).

1. Test runner `harness/tests/run.sh` (plain Bash, one temp directory per test) and
   `make yoke-test`. Tests live under `harness/` so they never collide with a project's `tests/`.
2. Distribution = files committed at `HEAD`, read with `git archive`, filtered by the
   allowlist in `harness/dist.manifest`. Untracked, ignored and uncommitted content cannot be
   copied. Project state (`docs/PLAN.md`, logs, walkthroughs, verification records) is not on
   the allowlist.
3. `harness/bin/new-project.sh` uses that distribution, validates the name, drops the
   BSD-only `sed -i ''`, and seeds `docs/decisions.md` from `harness/templates/decisions.md`.
4. `harness/bin/adopt.sh <repo>` for existing repositories. Dry run by default; `--apply`
   requires a clean target tree. Everything is planned before anything is written, and any
   conflict aborts the whole run. Per-path policy comes from the manifest:
   `own` (create, skip if identical, conflict if different), `seed` (create only if absent),
   `json` (additive merge of hooks and deny rules), `block` (marked block), `skip`.
   Permission allow rules are added only with `--with-permissions`. `AGENTS.md` is touched
   only with `--agents-block`. Each apply records what it created and backs up what it
   modified inside the target's git directory; `--undo` reverts the latest apply and keeps any
   file the user has edited since.
5. `harness/bin/link-skills.sh` replaces the unconditional `rm -rf .claude/skills`: it creates
   the directory symlink when nothing is there, and adds per-skill symlinks inside an existing
   real directory without touching what is in it.
6. Targets move to `harness/yoke.mk` with a `yoke-` prefix; the root `Makefile` includes it
   and keeps the short aliases `setup`, `check`, `doctor`, `new`.
7. Both PreToolUse hooks exit 2 when `jq` is missing or the payload does not parse;
   `yoke-setup` fails without `jq`.

Not in M1: the Codex payload capture (R10).

### Files touched in M1

| File | Action |
| :- | :- |
| `harness/dist.manifest`, `harness/bin/lib-dist.sh`, `harness/bin/adopt.sh`, `harness/bin/link-skills.sh`, `harness/yoke.mk`, `harness/templates/decisions.md` | new |
| `harness/tests/run.sh`, `helpers.sh`, `test_hooks.sh`, `test_new_project.sh`, `test_adopt.sh`, `test_setup.sh` | new |
| `harness/bin/new-project.sh`, `harness/hooks/block-dangerous.sh`, `harness/hooks/commit-gate.sh`, `Makefile`, `README.md`, `AGENTS.md` (layout table) | changed |
| `docs/PLAN.md`, `docs/decisions.md`, `docs/LOG.md`, `docs/verification/M1.md`, `docs/walkthroughs/M1-safe-install.md` | new or changed |

## M2 — Workflow and instruction correctness

Findings: H1, H2, H3, H9, I1, I2, I3, I6, S1, S2, S3, K2, K3, P5 (`plan-project` half).
Closes ISS-06.

**Flow.** Implementation commits are ordinary commits. When a milestone's claims are ready to
check, verification runs against one exact commit, and a separate completion commit carries
the evidence, the walkthrough and the PLAN status change, marked with a `Milestone: MN`
trailer. A completion commit may change only `docs/` and `README.md`.

**Claims (owner decision 1).** Each milestone's claims are a table in this file, written
before implementation starts. A claim has a unique ID (`MN-Cn`), a type, acceptance criteria
and the evidence level it requires. Changing or removing a claim row needs a new row in the
"Claim changes" table in the same commit; the gate and the audit enforce that. Adding a claim
needs no ledger row.

| Type | What it is | How evidence is produced | Levels it can reach |
| :- | :- | :- | :- |
| `run` | A cheap, deterministic command that must exit 0 | `verify.sh` runs it in the isolated checkout | VERIFIED or FAILED |
| `artifact` | An expensive or non-deterministic execution done earlier | A committed provenance file plus artifact hashes; optionally a recomputation command | RECORDED, or VERIFIED when the recomputation from the raw outputs succeeds |
| `read` | A claim checked by reading | The verifier records a note through `verify.sh note` | INSPECTED |

**Evidence levels (owner decision 3).** VERIFIED: independently executed and validated.
RECORDED: execution evidence exists and its integrity was checked, but the execution was not
reproduced. INSPECTED: examined without execution. Order: VERIFIED > RECORDED > INSPECTED.
The gate compares each claim's result with the level this file requires for it and never
accepts a lower one. A recorded exit code alone is not RECORDED: the provenance file must
name the claim, the command, the commit the run used, start and end times, exit code 0, who
or what ran it, and at least one artifact with a SHA-256 that matches the file.
`harness/bin/record-run.sh` writes that file by running the command itself. For VERIFIED on
an `artifact` claim, `verify.sh` checks the hashes and then runs the claim's recomputation
command over those raw outputs; the paid execution is never repeated.

**Verification (owner decision 2).** `harness/bin/verify.sh run MN [commit]`:

1. Clones the repository into a temporary directory, detaches at the exact commit, removes
   the clone's remote, and checks that `HEAD` is that commit and the tree is clean.
2. Runs every `run` claim there and checks every `artifact` claim.
3. Checks integrity again: the clone's `HEAD` and tracked files are unchanged, and the source
   checkout's non-documentation files are unchanged since the start.
4. Writes `docs/verification/MN.md` in the source checkout: commit, tree, integrity results,
   one row per claim, and a digest of the file. It stores exit codes and durations, never
   command output.

The verifier keeps unrestricted shell access for exploratory checks, which it does inside the
clone while the verification is open. It records `read` claims with `verify.sh note`, then
`verify.sh close MN` repeats the integrity check and deletes the clone.

Limits, stated in the docs and the verifier definitions: shell access is not technically
prevented from modifying source files; the integrity checks detect changes to tracked files
in the clone and to non-documentation files in the source checkout, not every possible side
effect. The digest catches accidental or casual edits of the evidence file; anyone can
recompute it deliberately. `git commit --no-verify` skips the local hook; the audit detects
that afterwards.

**Gate.** `harness/bin/milestone-check.sh commit-msg`, called from the git `commit-msg` hook
in `harness/githooks/`, so it sees the final message and the exact snapshot being committed.

- A snapshot that marks a milestone `done` in this file, or adds or changes
  `docs/verification/MN.md`, must carry the trailer.
- With the trailer it requires: the evidence file is in the snapshot with a valid digest and
  both integrity results `ok`; its commit is the parent or an ancestor; nothing outside
  `docs/` and `README.md` differs between that commit and the snapshot; the milestone's claim
  rows are identical to those at the verified commit; every claim has a result at or above
  its required level; a non-empty `docs/walkthroughs/MN-*.md`; status `done`.
- Any snapshot that changes or removes a claim row must add a "Claim changes" row naming it.

**Audit.** `milestone-check.sh --audit` applies the same checks to every commit since the
gate was introduced, and requires each milestone whose status is exactly `done` to have a
completion commit. A status such as `done (pre-gate)` is reported and not audited.

**Installation of the git hook (R4).** `yoke-setup` sets `core.hooksPath` to
`harness/githooks` only when no hooks path, hook manager or active hook exists. Otherwise it
changes nothing and prints the one line to add.

**Also in M2:** `commit-gate.sh` and `HARNESS_SKIP_GATE` are removed; PLAN `Status:` line and
session-start print; `plan-project` wording, M0 through the same flow, non-destructive
README and Makefile handling; reviewer default diff covers uncommitted work; the checkpoint
table says what is enforced and what is judgment; duplicated rules single-sourced; "locked
skills" wording; `yoke-check` pairs Claude and Codex agents.

Not in M2: the Codex payload capture (M3). No database, model dependency or framework is
added: the new code is four shell scripts, one shared parser and a two-line git hook.

### Claims: M2

Defined on 2026-12-15, before implementation. Commands run from the repository root.

| Claim | Type | Requires | Acceptance criteria | Command | Provenance |
| :- | :- | :- | :- | :- | :- |
| M2-C1 | run | VERIFIED | The whole regression suite passes | `harness/tests/run.sh` | — |
| M2-C2 | run | VERIFIED | The gate accepts a valid completion commit and rejects each invalid one: no evidence, evidence for a commit that is not an ancestor, a change outside `docs/` and `README.md` since the verified commit (including one staged in the completion commit itself, with `git commit -a` and with a pathspec), a missing or empty walkthrough, status not `done` | `harness/tests/run.sh gate_completion` | — |
| M2-C3 | run | VERIFIED | The gate reads the final message however it is supplied (`-m`, `-F`, `git -C`, `git -c`, subshell), and messages that merely mention a milestone (`Fix build on M4 Mac`, a later `M1` follow-up) pass | `harness/tests/run.sh gate_message` | — |
| M2-C4 | run | VERIFIED | A commit that marks a milestone done or adds its evidence without the trailer is rejected by the hook and reported by the audit; the audit also reports a `done` milestone with no completion commit | `harness/tests/run.sh gate_trailer` | — |
| M2-C5 | run | VERIFIED | Evidence levels: a passing `run` claim is VERIFIED and a failing one FAILED; an `artifact` claim with complete provenance and matching hashes is RECORDED, becomes VERIFIED only when its recomputation command succeeds, and is FAILED on an incomplete provenance file or a hash mismatch; a `read` claim is INSPECTED only through `verify.sh note`; a note cannot be recorded for a `run` or `artifact` claim; the gate rejects a result below the required level and a hand-edited evidence file | `harness/tests/run.sh verify_levels` | — |
| M2-C6 | run | VERIFIED | Verification runs in a disposable clone at the exact commit, the clone is removed on close, and a command that changes a tracked file in the clone or a non-documentation file in the source checkout makes the integrity result FAILED, which the gate rejects | `harness/tests/run.sh verify_integrity` | — |
| M2-C7 | run | VERIFIED | Changing or removing a claim row without a new "Claim changes" row naming it is rejected by the hook and reported by the audit; with the row it passes; re-aligning the table is not a change | `harness/tests/run.sh gate_claim_change` | — |
| M2-C8 | run | VERIFIED | Setup installs the git hook in a repository with no hooks, and changes nothing but prints the line to add when a hooks path, a hook manager or an active hook already exists | `harness/tests/run.sh githook` | — |
| M2-C9 | run | VERIFIED | A project bootstrapped from the template completes M0 through the documented flow with real `git commit` calls, and its audit passes | `harness/tests/run.sh e2e_flow` | — |
| M2-C10 | run | VERIFIED | No distributed file refers to `HARNESS_SKIP_GATE` or `commit-gate.sh` | `harness/tests/run.sh no_legacy_gate` | — |
| M2-C11 | run | VERIFIED | `make check` exits 0 and fails when a Claude agent has no Codex counterpart | `harness/tests/run.sh check_pairs` | — |
| M2-C12 | run | VERIFIED | The audit runs on this repository's full history and exits 0. At the verified commit no commit has yet been made under the gate, so this shows only that the audit runs cleanly here; what it detects is covered by C2, C4, C7 and C9 | `harness/bin/milestone-check.sh --audit` | — |
| M2-C13 | read | INSPECTED | `AGENTS.md` describes one milestone flow (implementation commits, verification of an exact commit, completion commit) and says for each checkpoint whether a hook enforces it or it is the agent's judgment; no file still asks for verification "from a clean checkout" of uncommitted work | — | — |
| M2-C14 | read | INSPECTED | The verifier definitions for Claude and Codex, `AGENTS.md` and `docs/verification/README.md` state the limits of the approach and do not claim that shell access is prevented from modifying source files | — | — |
| M2-C15 | read | INSPECTED | `plan-project` and `README.md` no longer contradict each other on approval; `plan-project` sends M0 through the same flow and does not overwrite an existing `README.md` or `Makefile`; the reviewer's default target covers uncommitted work on the base branch | — | — |

### Claim changes

Every change to, or removal of, an approved claim row is recorded here in the same commit.

| Change | Date | Claim | What changed and why | Approved by |
| :- | :- | :- | :- | :- |
| CC-1 | 2026-12-15 | M2-C12 | Acceptance criteria reworded, command unchanged. The reviewer pointed out that at the verified commit the audit has nothing to check, so "the audit passes" overstated what the claim proves. The wording now says so and points to the claims that test detection. | Proposed by Claude after review; not yet approved by the owner |

## M3 — Reliable enforcement and hook behaviour

Findings: H5, H6, H7, H8, I5, U1.

- `block-dangerous.sh` is described as a tripwire. Short, high-confidence pattern set, driven
  by a fixture table seeded with the audit's probes. Any force push is blocked regardless of
  branch (`--force-with-lease` allowed), which removes the hardcoded `main`. The keyword match
  on `TOKEN`/`SECRET` is replaced by a match on `.env` path tokens.
- Spend, publish, push and install controls move to the tools' native permission rules as
  `ask`. Edits to hook scripts and settings are `ask`, not `deny`, so customisation still works.
- Formatter formats only the file named in the payload, NUL-safe, without `ruff check --fix`
  (R8). No path, no action.
- Block log inside the git directory records time, hook and rule name only, never the command
  (R15).
- Codex payload shapes: captured once in a scratch repo after explicit approval (R10), then
  sanitized by hand into fixtures containing synthetic commands only (R15). Until then the
  Codex rows stay marked unverified.

## M4 — Testing, diagnostics, portability and release readiness

Findings: O2, K4, U2, I5 (documentation).

- One CI workflow on macOS and Ubuntu: `make yoke-test`, `yoke-check`, `shellcheck`,
  `milestone-check.sh --audit`. `shellcheck` is CI-only.
- `yoke-doctor` runs in a temp repo and exits non-zero on failure; checks `jq`, the git hook,
  and that every hook path in both configs exists. `yoke-check` confirms both hook configs
  register the same scripts.
- Docs: supported platforms (R9), external dependencies, what the hooks do and do not
  guarantee, cheat sheet re-verified and dated. `CHANGELOG.md`.
- Final fresh-clone verification. The owner tags v1.0.

## Decisions seeded

D-01 to D-06 in `docs/decisions.md` cover M1. Later milestones add their own.

## Verification

1. `make yoke-test` exits 0.
2. `make check` exits 0.
3. `harness/bin/adopt.sh <some repo>` prints a plan and changes nothing.
4. `git log` shows implementation commits and one completion commit with `Milestone: M1`;
   nothing pushed.
