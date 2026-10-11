---
name: review
description: >
  Review the current branch's changes (or a given PR / path) for correctness, security,
  regressions and missing tests by delegating to the reviewer subagent, then summarise.
  Use before merging or when asked to review.
argument-hint: "[PR number | branch | path]"
---

Review target: $ARGUMENTS (default: `git diff main...HEAD`).

1. Delegate the review to the `reviewer` subagent (Claude: `.claude/agents/reviewer.md`;
   Codex: the `reviewer` role in `.codex/agents/`). Pass it the exact target.
2. Do not re-review yourself. Take its findings as given and verify at most the top blocker
   by reading the cited lines.
3. Report: blockers, should-fixes, nits, and the merge verdict. Keep to one screen.
