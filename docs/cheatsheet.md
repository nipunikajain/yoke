# Cheat sheet: the same harness, two agents

Everything below was verified against the official docs on 2026-10-11 (Claude Code docs at
code.claude.com, Codex docs at learn.chatgpt.com). Rows marked *verify* are from memory, not
the docs; check `--help` before relying on them.

## Where each tool reads what

| Thing | Claude Code | Codex |
| :- | :- | :- |
| Instructions | `CLAUDE.md` (which imports `@AGENTS.md`). If no CLAUDE.md exists it reads AGENTS.md directly. | `AGENTS.md` root + nested, nearest wins. Global: `~/.codex/AGENTS.md` |
| Skills | `.claude/skills/<name>/SKILL.md` (symlink to `.agents/skills`) | `.agents/skills/<name>/SKILL.md` natively. Global: `~/.agents/skills` |
| Lock a skill to manual only | `disable-model-invocation: true` in frontmatter | Not supported. Keep the description narrow and say "only when the user asks". |
| Subagents | `.claude/agents/<name>.md` (frontmatter: name, description, tools, model) | `.codex/agents/<name>.toml` (name, description, developer_instructions, model, sandbox_mode) |
| Hooks | `.claude/settings.json` → `hooks.<Event>[].hooks[]` | `.codex/hooks.json` (same shape) or inline `[hooks]` in `.codex/config.toml` |
| Hook events | SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, Stop, SubagentStop, PreCompact… | Same names: SessionStart, PreToolUse, PostToolUse, Stop, SubagentStart/Stop, PreCompact/PostCompact… |
| Block a tool from a hook | exit 2 + reason on stderr, or JSON `permissionDecision: deny` | identical |
| Edit tool name in matchers | `Edit\|Write\|MultiEdit` | `apply_patch` |
| Project trust | trusts on first open | `.codex/` layer loads only after you accept the trust prompt |
| Per-project config | `.claude/settings.json` (shared), `.claude/settings.local.json` (gitignored) | `.codex/config.toml` |

## Session commands from the video, both tools

| Task | Claude Code | Codex |
| :- | :- | :- |
| Isolated parallel copy of the repo | `claude --worktree fix-delete-bug` | `git worktree add ../wt-fix -b fix-delete-bug && cd ../wt-fix && codex` *(verify: no worktree flag)* |
| Headless one-shot | `cat build.log \| claude -p "why did this fail?"` | `cat build.log \| codex exec "why did this fail?"` |
| Headless JSON | `claude -p "..." --output-format json \| jq .result` | `codex exec --json "..."` (JSONL events) |
| Restrict tools headless | `--allowedTools Read` | `--sandbox read-only` |
| Auto-approve | `--permission-mode acceptEdits` or `/permissions` | `--full-auto` |
| Rewind code + conversation | `/rewind` (or Esc Esc), pick checkpoint | `/undo` *(verify)*; otherwise `git stash` / commit checkpoints |
| Resume last session here | `claude --continue` | `codex resume --last` |
| Resume by id | `claude --resume <id>` | `codex resume <id>` |
| Name a session | `claude -n auth-refactor` then `claude -r auth-refactor` | not supported; use `codex resume` picker *(verify)* |
| Branch a conversation | `/branch`, return with `/resume` | not supported; open a second `codex resume <id>` *(verify)* |
| List loaded skills/agents | `/context`, `/skills`, `/agents`, `/hooks` | `/skills`, `/hooks`, `$skill-name` to invoke |
| Invoke a skill | `/review` | `$review` or just describe the task |

## Keeping the two in sync

- Edit `AGENTS.md`, never `CLAUDE.md`, for shared rules.
- Edit a skill once in `.agents/skills/`. Both tools see it.
- An agent role changes in two places: `.claude/agents/x.md` and `.codex/agents/x.toml`.
  `make check` fails if a role exists for one tool and not the other; it does not diff
  their prose.
- Hook scripts change once in `harness/hooks/`. Both configs point at them.
