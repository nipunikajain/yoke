---
name: review
description: >
  Review the current branch's changes (or a given PR / path) for correctness, security,
  regressions and missing tests by delegating to the reviewer subagent, then summarise.
  Use before a commit that touches code, before merging, or when asked to review.
argument-hint: "[PR number | branch | path]"
---

Review target: $ARGUMENTS

If no target was given (the line above is empty or shows a literal `$ARGUMENTS`), use the
uncommitted changes when there are any (`git diff HEAD`, plus the untracked files from
`git status --short`, which you list for the reviewer by name). If the tree is clean, use the
branch against its base (`git diff <base>...HEAD`).

1. Delegate the review to the `reviewer` subagent (Claude: `.claude/agents/reviewer.md`;
   Codex: the `reviewer` role in `.codex/agents/`). Pass it the exact target and the names of any untracked files.
2. Do not re-review yourself. Take its findings as given and verify at most the top blocker
   by reading the cited lines.
3. Report: blockers, should-fixes, nits, and the merge verdict. Keep to one screen.
