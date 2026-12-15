# Decisions

Append-only, newest at the bottom. Numbered D-nn entries, one per consequential decision,
each with six fields: problem, approach, why, alternatives rejected, tradeoff, where.
Template: `.agents/skills/plan-project/templates/decision-entry.md`.

## D-01 — Distribute from committed HEAD through an allowlist  (2026-12-15)

- **Problem:** the bootstrap copied the working tree with `rsync`, so `.env`, local settings
  and project state could reach a new project (audit P1).
- **Approach:** both install scripts read `git archive HEAD` and copy only paths listed in
  `harness/dist.manifest`.
- **Why:** a committed snapshot is immutable and reviewable; an allowlist fails safe when a
  new file is added, where an exclude list fails open.
- **Alternatives rejected:** more `rsync` excludes (fails open); `git ls-files` (reads the
  working tree, so uncommitted edits still leak).
- **Tradeoff / known limitation:** uncommitted template edits are not distributed, and a new
  distributable file must be added to the manifest. Tracked project state that is on the
  allowlist (for example an edited `README.md`) is still copied when bootstrapping from a
  derived project.
- **Where:** `harness/bin/lib-dist.sh`, `harness/dist.manifest`.

## D-02 — Adoption plans everything, then writes; conflicts abort the whole run  (2026-12-15)

- **Problem:** there was no way to add Yoke to an existing repository without hand-merging
  or overwriting (audit P5).
- **Approach:** `adopt.sh` is a dry run by default. Each manifest path has one of five
  actions (`own`, `seed`, `json`, `block`, `skip`). Any conflict exits 3 before any write.
  `--apply` needs a clean target tree.
- **Why:** a partial install is worse than none, and a clean tree makes the adoption one
  reviewable diff with git as a second recovery path.
- **Alternatives rejected:** interactive prompts per file (not scriptable or testable);
  writing `.new` sidecar files (leaves clutter and still needs a hand merge).
- **Tradeoff / known limitation:** a repository that already has its own `reviewer` agent or
  a skill with a Yoke name must rename one side before adopting. Non-git directories are
  refused. There is no upgrade path yet: adopting a newer Yoke over an older one reports
  every changed Yoke-owned file as a conflict. Writes are not atomic; an interrupted apply
  is recovered with `--undo`.
- **Where:** `harness/bin/adopt.sh`.

## D-03 — Adoption never broadens permissions or edits AGENTS.md without a flag  (2026-12-15)

- **Problem:** merging Yoke's settings into an existing `.claude/settings.json` would let more
  commands run unprompted, and appending to `AGENTS.md` changes the repo's instructions.
- **Approach:** hooks and deny rules are merged by default. Allow rules need
  `--with-permissions`, including when the settings file is created fresh. `AGENTS.md` is
  changed only with `--agents-block`, as a marked block that later runs with the flag refresh in place. A block
  is recognised only by whole marker lines, so marker words in prose are never treated as one.
- **Why:** hooks and deny rules only add checks; allow rules remove prompts, which is the
  owner's call.
- **Alternatives rejected:** merging everything (silent broadening); never merging JSON
  (forces hand edits of nested hook arrays).
- **Tradeoff / known limitation:** without `--agents-block` the adopted repo has the hooks
  but not the written rules, and the script only prints a note. The JSON merge rewrites the
  file's formatting.
- **Where:** `merge_json`, `plan_json`, `plan_block` in `harness/bin/adopt.sh`.

## D-04 — Each apply is recorded inside the target's git directory and can be undone  (2026-12-15)

- **Problem:** installation has to be recoverable, including after an interrupted run.
- **Approach:** every apply writes a manifest of created and modified paths with content
  hashes, plus backups of modified files, under `<git-dir>/yoke-adopt/<timestamp>-<pid>/`. The
  record line is written before the file. `--undo` reverts the latest apply and keeps any
  file whose content no longer matches what was written.
- **Why:** the git directory is never committed and never collides with project files.
- **Alternatives rejected:** relying on `git restore` and `git clean` alone (deletes
  untracked work if the user has added any since).
- **Tradeoff / known limitation:** only the latest apply is undone per call, and the record
  does not travel with a clone. Undo also removes a directory that was empty and untracked
  before adoption if Yoke created files in it; no file content is lost.
- **Where:** `harness/bin/adopt.sh` (undo and apply sections).

## D-05 — Skill links are added, never replaced  (2026-12-15)

- **Problem:** `make setup` ran `rm -rf .claude/skills`, deleting a user's own skills in an
  existing repository (audit P2).
- **Approach:** `link-skills.sh` creates the directory symlink only when nothing is there. In
  a real directory it adds one symlink per skill and keeps every existing entry.
- **Why:** deletion is never needed to make the skills visible.
- **Alternatives rejected:** copying skills into `.claude/skills` (two copies drift).
- **Tradeoff / known limitation:** if the user already has a skill with a Yoke name, theirs
  wins for Claude Code and the script says so. Checkouts without symlink support (Windows
  outside WSL) are reported and left alone.
- **Where:** `harness/bin/link-skills.sh`, `yoke-setup` in `harness/yoke.mk`.

## D-06 — Hooks fail closed; tests are plain Bash under harness/  (2026-12-15)

- **Problem:** without `jq` both PreToolUse hooks allowed everything (audit H4), and the
  repo had no automated tests.
- **Approach:** the hooks exit 2 when `jq` is missing or the payload is not a JSON object,
  and `yoke-setup` fails without `jq`. Tests are bash functions run by
  `harness/tests/run.sh`, each in a temp directory against a committed copy of the tree.
- **Why:** a check that cannot read the command must not approve it. A test framework would
  be a dependency for about forty lines of runner.
- **Alternatives rejected:** `bats` (dependency); tests in `tests/` (collides with the
  project's own tests in every derived repository).
- **Tradeoff / known limitation:** on a machine without `jq` every agent shell command is
  blocked until it is installed. The tests travel with `harness/` into derived projects.
- **Where:** `harness/hooks/block-dangerous.sh`, `harness/hooks/commit-gate.sh`,
  `harness/tests/`.
