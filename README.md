# yoke

A yoke is the harness that couples two draft animals so they pull together. This one couples
Claude Code and Codex. It is a template repo that gives every coding agent the same harness on day one: shared
instructions, locked and unlocked skills, tool-restricted subagents, safety and formatting
hooks, a handoff protocol, and an experiment convention. Works for **Claude Code** and
**Codex** from one set of files; Cursor, Copilot and OpenCode read `AGENTS.md` too.

Inspired by Tech With Tim's *Claude Code: The Advanced Guide* (subagents, locked skills,
hooks, worktrees, headless mode, checkpoints, session naming), made cross-agent.

## Start a new project from it

```bash
make new NAME=my-project            # creates ../my-project, re-inits git, runs make setup
cd ../my-project && claude          # or: codex   (accept the trust prompt so .codex/ loads)
```

Then replace the first paragraph of `AGENTS.md` and fill in the hardware line in
`.agents/skills/test-paper/SKILL.md`.

## What is in the box

```
AGENTS.md                 shared instructions (single source of truth)
CLAUDE.md                 "@AGENTS.md" + Claude-only notes
.agents/skills/           test-paper (locked), new-experiment, review, handoff
.claude/skills -> ../.agents/skills
.claude/agents/           reviewer, debugger, verifier   (Claude)
.codex/agents/            reviewer, debugger, verifier   (Codex, same prompts)
.claude/settings.json     Claude hooks + permission allowlist
.codex/hooks.json         Codex hooks (same scripts)
harness/hooks/            block-dangerous.sh, format-changed.sh, session-start.sh
harness/bin/              new-project.sh, triage.sh (headless example for both agents)
experiments/              one folder per experiment, scaffolded by /new-experiment
docs/                     cheatsheet.md (Claude vs Codex commands), decisions.md, HANDOFF.md
```

## Daily use

| Want to… | Do |
| :- | :- |
| Test a paper's claim | `/test-paper <link>` (Claude) or `$test-paper <link>` (Codex). Locked: agents never start it. |
| Start an experiment | `/new-experiment lr-warmup "warmup helps small models"` |
| Review before merge | `/review` (delegates to the read-only `reviewer`) |
| Hand work to the other agent | `/handoff` writes `docs/HANDOFF.md`; the next session's start hook prints it |
| Run two agents safely in parallel | `claude --worktree task-a` in one terminal, a git worktree + `codex` in another |
| Check the harness | `make check` (config validity) and `make doctor` (hooks fire correctly) |

See [docs/cheatsheet.md](docs/cheatsheet.md) for the full Claude-vs-Codex command table.

## Scoreboard

| Technique | Date | Result | Verdict | Link |
| :- | :- | :- | :- | :- |
