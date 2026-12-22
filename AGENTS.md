# AGENTS.md — shared instructions for every coding agent

This file is the single source of truth for how agents work in this repo. Claude Code loads it
through the `@AGENTS.md` import in `CLAUDE.md`; Codex, Cursor, Copilot and OpenCode read it
directly. Put rules here, not in a tool-specific file, unless they only make sense for one tool.

## What this repo is

<!-- One paragraph. Replace when you start a project from this template. -->
A project started from the `yoke` template. The template gives every coding agent the
same subagents, skills, hooks and conventions so experiments start on day one instead of day
three.

## Layout

| Path | Purpose |
| :- | :- |
| `AGENTS.md` | These instructions (shared). `CLAUDE.md` imports it. |
| `.agents/skills/<name>/SKILL.md` | Skills, the canonical copy. Codex reads this dir; `.claude/skills` is a symlink to it. |
| `docs/PLAN.md`, `docs/walkthroughs/` | Milestone plan and per-milestone walkthroughs, created by the `plan-project` skill. |
| `.claude/agents/*.md` | Claude Code subagents (reviewer, debugger, verifier). |
| `.codex/agents/*.toml` | The same three roles for Codex. Keep the two in sync. |
| `harness/hooks/*.sh` | Hook scripts. Shared by `.claude/settings.json` and `.codex/hooks.json`. |
| `harness/bin/` | Helper scripts: bootstrap a new project, adopt into an existing repo, produce verification evidence (`verify.sh`, `record-run.sh`), the milestone gate (`milestone-check.sh`), headless triage. |
| `harness/githooks/` | The git `commit-msg` hook that calls the milestone gate. |
| `docs/verification/` | One evidence file per milestone, written only by `harness/bin/verify.sh`. |
| `harness/dist.manifest` | Allowlist of what the bootstrap and adopt scripts may copy. A new distributable file must be listed here. |
| `harness/yoke.mk`, `harness/tests/` | Make targets (prefixed `yoke-`) and the harness's own regression tests (`make yoke-test`). |
| `experiments/<YYYY-MM-name>/` | One folder per experiment. See `experiments/README.md`. |
| `docs/` | Cheat sheet and notes for humans. |

## Working rules

1. **Plan before you touch code on anything non-trivial.** State purpose, approach and the main
   tradeoff in three lines, then proceed. Routine fixes need no ceremony.
   **A new project, a brief, or "plan this in milestones" always goes through the
   `plan-project` skill**, which drafts `docs/PLAN.md` with the line `Status: DRAFT` and stops
   for the owner's approval. In Claude Code plan mode nothing can be written, so the draft is
   shown in the plan and saved once the owner approves. Do not write code while
   `docs/PLAN.md` is missing or its `Status:` line does not say APPROVED.
2. **Delegate, don't bloat the main thread.** Use the `reviewer` for code review, the `debugger`
   for root-causing a failure, the `verifier` for reproducing a claim or running the test suite.
   Each returns a summary; only that summary enters the main context.
3. **One variable per experiment.** An experiment folder holds its config, the swappable
   component, `results/` and `notes.md`. Shared code lives outside the folder and is imported.
4. **Never inflate results.** Report variance. A null or negative result is a finding.
5. **The human decides spend and publication.** Do not rent compute, publish, push to a
   remote, or install anything that executes code without an explicit instruction.
6. **Record consequential decisions** as numbered D-nn entries in `docs/decisions.md`: problem,
   approach, why, alternatives rejected, tradeoff, where. Not every edit, only the ones a
   future reader would ask about.
7. **Leave a handoff** when stopping mid-task or switching agents: run the `handoff` skill. It
   writes `docs/HANDOFF.md` with remaining tasks, context, artifact locations and acceptance
   criteria. The next agent (Claude or Codex) reads it on session start.

## Milestone flow

A milestone is finished in four steps, in this order.

1. **Claims first.** Before a milestone is implemented, its claims are a table in
   `docs/PLAN.md`: ID (`MN-Cn`), type, required evidence level, acceptance criteria, and a
   command or provenance file. Changing or removing an approved claim needs a row in the
   plan's "Claim changes" table in the same commit, saying what changed and why. Never weaken
   a claim to make it pass.
2. **Implementation commits.** Ordinary commits. They carry no milestone trailer.
3. **Verification of one exact commit.** The `verifier` runs `harness/bin/verify.sh run MN`.
   It clones the repository into a temporary directory at that commit, runs the claims there
   and writes `docs/verification/MN.md`. Nothing but that script writes the evidence file.
4. **Completion commit.** The evidence, `docs/walkthroughs/MN-*.md` and the status `done` in
   `docs/PLAN.md`, with the trailer line `Milestone: MN` in the message. It may change only
   `docs/` and `README.md`. If code has to change, commit it and verify again.

| Claim type | Evidence | Level reached |
| :- | :- | :- |
| `run` | the command exits 0 in the temporary clone | VERIFIED |
| `artifact` | a committed provenance file written by `harness/bin/record-run.sh`, whose artifact hashes match | RECORDED; VERIFIED only if the claim's recomputation command also succeeds on those raw outputs |
| `read` | the verifier's note, recorded with `verify.sh note` | INSPECTED |

VERIFIED means executed here and validated. RECORDED means the execution happened earlier and
its provenance and artifact hashes were checked, not that it was reproduced. INSPECTED means
read, not run. A lower level never satisfies a claim that requires a higher one, and nobody
upgrades a level by hand. Expensive or paid runs are never repeated for verification, and
the owner decides whether they run at all.

**What enforces this.** The git `commit-msg` hook (`harness/githooks/commit-msg`; `make setup`
turns it on unless the repository already has other git hooks, in which case it prints the
line to add) rejects a completion commit that breaks a rule above, a commit that marks a
milestone done or changes its evidence without the trailer, and a claim change without its
ledger row. `harness/bin/milestone-check.sh --audit` applies the same checks to history.

**What does not.** This is a consistency control, not a security boundary.
`git commit --no-verify` skips a local hook, and the hook cannot tell `git commit --amend`
from a new commit: do not use either to get round it, and expect the audit to report both.
A rebase or squash that rewrites a verified commit breaks its evidence. A commit that
fails the audit keeps failing it; only the owner can accept one, by listing it under "Audit
exceptions" in `docs/PLAN.md` with a reason. Never add such a row yourself. The gate checks that evidence written by `verify.sh` exists and is valid, not who
ran the script. The verifier's shell is not prevented from modifying files; the script detects changes
to tracked files in the clone and to non-documentation files in your checkout, nothing more.
The evidence digest catches accidental edits, not a deliberate recomputation.

## Subagent checkpoints

Run the named subagent at the named moment. "I ran the tests myself" does not satisfy a
verifier checkpoint: the point is an independent run with its own context. If a checkpoint
seems unnecessary, say so and ask; never skip silently. The last column says whether
anything checks that you did.

| Moment | Subagent | Give it | Result goes to | Checked by |
| :- | :- | :- | :- | :- |
| Before any commit that touches code | `reviewer` | the diff, uncommitted work included, and the docs it needs | findings applied, or each one declined with a reason, in the commit body | nothing; it is your responsibility |
| When a milestone's claims are ready to check | `verifier` | the milestone ID and the commit to verify | `docs/verification/MN.md`, written by `verify.sh`; verdict quoted in `docs/LOG.md` | the milestone gate checks the evidence; that an independent verifier produced it is your responsibility |
| A failure where more than one component could be the cause, or the first fix attempt did not work | `debugger` | the exact failing command and error | root cause in `docs/LOG.md`; the fix in its own commit | nothing; it is your responsibility |
| Session start when `docs/HANDOFF.md` exists | `verifier` | the handoff's "done and verified" claims | re-verified before any new work starts | a session-start reminder only |

## Hooks that run on you

- `PreToolUse` on shell commands blocks destructive patterns (`rm -rf /`, `git push --force` to
  main, `git reset --hard`, secrets printed to stdout). If blocked, explain and propose a safer
  command; do not work around the hook.
- `PostToolUse` on file edits formats changed files with whatever formatter the project has
  (`ruff`, `black`, `prettier`). Expect files to be reformatted after you write them.
- The git `commit-msg` hook enforces the milestone flow above. It is a git hook, not an
  agent hook, so it applies to every agent and to people alike.
- `SessionStart` prints branch, dirty-file count, the plan's status line, a warning if the
  milestone gate is not installed or a verification is still open, and `docs/HANDOFF.md` if
  present.

## Conventions

- Python projects: `pyproject.toml`, exact pins, `ruff` for lint and format, `pytest`.
- Commit messages: imperative subject under 72 chars, body explains why.
- Secrets live in `.env` (gitignored) and never in instructions, decisions or handoffs.
