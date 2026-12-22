---
name: handoff
description: >
  Write docs/HANDOFF.md so another agent (Claude, Codex, or a future session) can pick the work
  up with no other context. Use when stopping mid-task, switching agents, running out of budget,
  or when the user says "hand off" or "checkpoint".
argument-hint: "[optional note on why you are stopping]"
---

Write `docs/HANDOFF.md` (overwrite; git keeps history). Reason for handoff: $ARGUMENTS

(If the line above shows a literal `$ARGUMENTS`, your tool did not substitute it: take the
arguments from the user's message.)

Sections, in this order, each kept short and concrete:

1. **Goal** — the task in one sentence, in the user's words where possible.
2. **State** — what is done and verified, what is done but unverified, what is not started.
   Mark each item VERIFIED / INSPECTED / TODO.
3. **Where things are** — files touched, branch name, experiment folders, result paths,
   any scratch files worth keeping.
4. **Next steps** — ordered, with the exact command to run first.
5. **Acceptance criteria** — how the next agent knows it is finished.
6. **Open questions for the human** — decisions only they can make (spend, publish, scope).
7. **Gotchas** — anything that cost time: flaky tests, environment quirks, hook blocks.

Never include secrets. Keep under 120 lines. The session-start hook prints the first 60 lines
of this file to the next agent, so lead with what matters.
