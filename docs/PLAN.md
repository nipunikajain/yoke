# Plan: Yoke — remediation roadmap to the first stable release

Status: APPROVED by the owner on 2026-12-15, with review changes R1–R15 folded in below.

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
| M1 | Safe installation and existing-repository adoption | No | in progress | `make yoke-test` passes; adoption into a populated repo changes none of its content and is a no-op the second time; bootstrap cannot copy untracked files; hooks block when `jq` is missing; walkthrough; committed |
| M2 | Workflow and instruction correctness, including the milestone gate | No | todo | The documented flow completes end to end in a scratch project including M0; every H1 bypass and H3 false positive from the audit behaves correctly; PLAN/commit/evidence consistency check passes on this repo; walkthrough; committed |
| M3 | Reliable enforcement and hook behaviour | Codex quota (one capture run, needs approval) | todo | Every audit probe row has its intended outcome; one edit leaves other dirty files byte-identical; no doc calls the safety hook a guarantee; logs hold no command text; walkthrough; committed |
| M4 | Testing, diagnostics, portability and release readiness | No | todo | CI green on macOS and Ubuntu from a fresh clone; `yoke-doctor` exits non-zero on a broken hook; history audit passes; walkthrough; committed |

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

**Flow.** Implementation commits are ordinary commits. When a milestone's done-when is met,
verification runs against that exact commit, and a separate completion commit carries the
evidence, the walkthrough and the PLAN status change, marked with a `Milestone: MN` trailer.

**Evidence mechanism (R13).** A script, not an agent's prose, produces execution evidence:

- Each milestone lists its claims in `docs/PLAN.md` with a kind: `run` (a command that must
  exit 0) or `read` (a claim checked by reading).
- `harness/bin/verify.sh MN` refuses a dirty tree, checks out `HEAD` into a detached temporary
  worktree, runs each `run` command there, and fails if any tracked file in that worktree
  changed. It writes `docs/verification/MN.md` with `Verified-Commit: <full sha>` and one row
  per claim: command, exit code, VERIFIED or FAILED. It stores exit codes, not output (R15).
- The verifier subagent stays independent and keeps its current tool list: it decides whether
  the listed commands actually prove the claims, runs the script, and adds INSPECTED rows for
  `read` claims. It has no edit tool and works in a checkout it cannot commit from.
- A `run` claim is satisfied only by a VERIFIED row with exit code 0. INSPECTED on a `run`
  claim fails the gate.

**Gate.** `harness/bin/milestone-check.sh`, called from a git `commit-msg` hook, so it sees
the final message and the exact snapshot being committed (including `git commit -a` and
pathspec commits). It applies when the message has the trailer, or when the snapshot marks a
milestone done in PLAN or adds a verification record without the trailer (which is rejected).
It requires: the evidence file is in the snapshot; its commit is an ancestor of `HEAD`;
nothing outside `docs/` and `README.md` differs between that commit and the snapshot; every
`run` claim is VERIFIED; a non-empty walkthrough is present.

**Consistency audit (R14).** `milestone-check.sh --audit` checks the whole history: every
milestone marked done in PLAN has a completion commit that passes the gate, and every commit
that marks a milestone done or adds evidence carries the trailer. CI runs it in M4.

**Also in M2:** `commit-gate.sh` and `HARNESS_SKIP_GATE` are removed; `yoke-setup` installs the
git hook only when no hook manager is configured and otherwise prints the line to add (R4);
PLAN status line and session-start print; `plan-project` wording, M0 flow, and non-destructive
README/Makefile handling; reviewer default diff; checkpoint heading states what is enforced
and what is judgment; duplicated rules single-sourced; "locked skills" wording; agent pairing
check.

Honest limit: `git commit --no-verify` skips a local git hook for anyone. The audit detects it
afterwards. This is a consistency control, not a security boundary.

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
