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
| `harness/bin/` | Helper scripts: bootstrap a new project, adopt into an existing repo, headless triage. |
| `harness/dist.manifest` | Allowlist of what the bootstrap and adopt scripts may copy. A new distributable file must be listed here. |
| `harness/yoke.mk`, `harness/tests/` | Make targets (prefixed `yoke-`) and the harness's own regression tests (`make yoke-test`). |
| `experiments/<YYYY-MM-name>/` | One folder per experiment. See `experiments/README.md`. |
| `docs/` | Cheat sheet and notes for humans. |

## Working rules

1. **Plan before you touch code on anything non-trivial.** State purpose, approach and the main
   tradeoff in three lines, then proceed. Routine fixes need no ceremony.
   **A new project, a brief, or "plan this in milestones" always goes through the
   `plan-project` skill**, which drafts `docs/PLAN.md` and stops for the owner's approval.
   Claude Code users: run it inside plan mode for a read-only guarantee. Do not write code
   while `docs/PLAN.md` is missing or has no approved milestones.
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

## Subagent checkpoints (mandatory, not advisory)

Run the named subagent at the named moment and put its result where the table says. "I ran
the tests myself" does not satisfy a verifier checkpoint: the point is an independent run
with its own context. If a checkpoint seems unnecessary, say so and ask; never skip silently.

| Moment | Subagent | Give it | Result goes to |
| :- | :- | :- | :- |
| Before any commit that touches code | `reviewer` | the diff and the docs it needs | findings applied, or each one declined with a reason, in the commit body |
| Before a milestone's walkthrough is written, and before any number lands in PLAN, README or LOG | `verifier` | the milestone's claim in one sentence, run from a clean checkout | `docs/verification/MN.md` (VERIFIED / INSPECTED table); verdict quoted in `docs/LOG.md` |
| A failure where more than one component could be the cause, or the first fix attempt did not work | `debugger` | the exact failing command and error | root cause in `docs/LOG.md`; the fix in its own commit |
| Session start when `docs/HANDOFF.md` exists | `verifier` | the handoff's "done and verified" claims | re-verified before any new work starts |

Enforcement: the commit gate hook blocks any commit whose message names a milestone (`M1`,
`M2`, …) unless `docs/verification/MN.md` and `docs/walkthroughs/MN-*.md` are staged. The
owner can bypass it with `HARNESS_SKIP_GATE=1`; agents must not.

## Hooks that run on you

- `PreToolUse` on shell commands blocks destructive patterns (`rm -rf /`, `git push --force` to
  main, `git reset --hard`, secrets printed to stdout). If blocked, explain and propose a safer
  command; do not work around the hook.
- `PostToolUse` on file edits formats changed files with whatever formatter the project has
  (`ruff`, `black`, `prettier`). Expect files to be reformatted after you write them.
- `PreToolUse` on `git commit` enforces the milestone gate above.
- `SessionStart` prints branch, dirty-file count, and `docs/HANDOFF.md` if present.

## Conventions

- Python projects: `pyproject.toml`, exact pins, `ruff` for lint and format, `pytest`.
- Commit messages: imperative subject under 72 chars, body explains why.
- Secrets live in `.env` (gitignored) and never in instructions, decisions or handoffs.
