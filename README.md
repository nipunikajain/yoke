# yoke

A yoke is the harness that couples two draft animals so they pull together. This one couples
Claude Code and Codex. It is a template repo that gives every coding agent the same harness on day one: shared
instructions, locked and unlocked skills, tool-restricted subagents, safety and formatting
hooks, a handoff protocol, and an experiment convention. Works for **Claude Code** and
**Codex** from one set of files; Cursor, Copilot and OpenCode read `AGENTS.md` too.

## Start a new project from it

```bash
make new NAME=my-project            # creates ../my-project, re-inits git, runs make setup
cd ../my-project && claude          # or: codex   (accept the trust prompt so .codex/ loads)
```

Then replace the first paragraph of `AGENTS.md`. Private skills you don't want in the template
belong in `~/.claude/skills/<name>/` (Claude) or `~/.agents/skills/<name>/` (Codex); both tools
load them in every project alongside the repo's own.

The new project gets only files that are committed here and listed in `harness/dist.manifest`.
Untracked files, `.env`, local settings and this repo's own plan and logs are never copied.

## Add it to an existing repository

```bash
harness/bin/adopt.sh ../their-repo            # dry run: prints the plan, changes nothing
harness/bin/adopt.sh ../their-repo --apply    # applies it; needs a clean working tree there
harness/bin/adopt.sh ../their-repo --undo     # reverts the most recent apply
```

Adoption never overwrites or deletes your files. It plans every path first and stops without writing
anything if one conflicts.

| Your repo has… | What happens |
| :- | :- |
| A file Yoke owns (`harness/`, its skills, its agents) with different content | Conflict. Nothing is written until you resolve it. |
| `.claude/settings.json` or `.codex/hooks.json` | Yoke's hooks and deny rules are added; your entries stay. Permission allow rules are added only with `--with-permissions`. |
| `AGENTS.md` | Left alone, with a note. `--agents-block` appends Yoke's rules as a marked block, and refreshes that block on later runs. Created from the template if you have none. |
| `CLAUDE.md`, `Makefile` | Left alone, with a note on the one line to add by hand. |
| `.codex/config.toml`, `docs/cheatsheet.md` and other seeded docs | Left alone; a note says yours differs from the template. |
| A file where Yoke needs a directory, or a symlink on the path | Conflict. Nothing is written. |
| A real `.claude/skills/` directory | Kept. Yoke's skills are linked into it one by one. |
| `README.md`, `LICENSE` | Never touched. |

Nothing is committed for you: review the diff, then commit. Requires `git` 2.28 or newer and
`jq`; the harness tests (`make yoke-test`) need `git` 2.32. Re-running a newer Yoke over an
adopted repo reports every changed Yoke file as a conflict; there is no upgrade command yet.

## What is in the box

```
AGENTS.md                 shared instructions (single source of truth)
CLAUDE.md                 "@AGENTS.md" + Claude-only notes
.agents/skills/           plan-project, new-experiment, review, handoff
.claude/skills -> ../.agents/skills
.claude/agents/           reviewer, debugger, verifier   (Claude)
.codex/agents/            reviewer, debugger, verifier   (Codex, same prompts)
.claude/settings.json     Claude hooks + permission allowlist
.codex/hooks.json         Codex hooks (same scripts)
harness/hooks/            block-dangerous.sh, commit-gate.sh, format-changed.sh, session-start.sh
harness/bin/              new-project.sh, adopt.sh, link-skills.sh, triage.sh (headless example)
harness/dist.manifest     the allowlist of what new-project.sh and adopt.sh may copy
harness/yoke.mk           make targets (yoke-setup, yoke-check, yoke-doctor, yoke-test, …)
harness/tests/            plain-bash regression tests for the harness itself
experiments/              one folder per experiment, scaffolded by /new-experiment
docs/                     cheatsheet.md (Claude vs Codex commands), decisions.md, HANDOFF.md
```

## Daily use

| Want to… | Do |
| :- | :- |
| Turn a brief into a milestone plan + doc set | `/plan-project docs/BRIEF.md`. Deterministic-first milestones, numbered decisions, pre-registration, a walkthrough per milestone. Stops for your approval before writing anything. |
| Lock a skill so only you can start it | add `disable-model-invocation: true` to its frontmatter (Claude only; see the cheat sheet) |
| Start an experiment | `/new-experiment lr-warmup "warmup helps small models"` |
| Prove a milestone before committing it | ask the `verifier` to reproduce the claim; it writes `docs/verification/MN.md`, which the commit gate requires |
| Review before merge | `/review` (delegates to the read-only `reviewer`) |
| Hand work to the other agent | `/handoff` writes `docs/HANDOFF.md`; the next session's start hook prints it |
| Run two agents safely in parallel | `claude --worktree task-a` in one terminal, a git worktree + `codex` in another |
| Check the harness | `make check` (config validity), `make doctor` (hooks fire correctly), `make yoke-test` (regression tests) |

See [docs/cheatsheet.md](docs/cheatsheet.md) for the full Claude-vs-Codex command table.

## Scoreboard

| Technique | Date | Result | Verdict | Link |
| :- | :- | :- | :- | :- |

## License

MIT. Copy it, fork it, make it yours.
