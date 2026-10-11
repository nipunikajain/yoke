@AGENTS.md

## Claude Code specifics

- Skills come from `.claude/skills`, a symlink to `.agents/skills`. Run `make setup` after
  cloning if the link is missing.
- A skill with `disable-model-invocation: true` runs only when the user types `/<name>`.
  Never load one on your own.
- Subagents in `.claude/agents/` are tool-restricted on purpose. Do not widen their `tools`
  lists without asking.
- Hooks are in `.claude/settings.json` and call `harness/hooks/*.sh`. Run `/hooks` to review.
