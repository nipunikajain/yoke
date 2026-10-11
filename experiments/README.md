# experiments/

One folder per experiment, named `YYYY-MM-short-name`. Scaffold one with the `new-experiment`
skill (`/new-experiment <short-name>` in Claude Code, `$new-experiment` in Codex, or just ask).

Each folder holds only `config.yaml` (the single variable under test), the swappable component,
`results/` (raw per-seed output, never hand-edited) and `notes.md`. Shared code lives outside
and is imported. Three seeds minimum. The run logs the resolved config, seeds, git commit and
environment.

A finished experiment adds one row to the scoreboard in the root `README.md`:
`| technique | date | result | verdict | link |`.
