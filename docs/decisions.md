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

## D-07 — The milestone gate is a git commit-msg hook plus a history audit  (2026-12-15)

- **Problem:** the old gate matched the text of an agent's shell command, so `-F`, `git -C`,
  a lowercase message or an already-present file got past it, and ordinary messages that
  mentioned a milestone were blocked (audit H1–H3).
- **Approach:** `harness/bin/milestone-check.sh` runs from `harness/githooks/commit-msg`. It
  reads the final message and the exact tree being committed (`git write-tree`, so `-a` and
  pathspec commits are covered). A completion commit is marked by the trailer
  `Milestone: MN`. The same script with `--audit` checks every commit since the gate was
  introduced. The PreToolUse gate and `HARNESS_SKIP_GATE` are removed.
- **Why:** a git hook sees what is committed, not how the command was typed, and applies to
  Claude, Codex and people alike, with no dependence on either tool's hook payload.
- **Alternatives rejected:** a better command parser (still pattern matching); a
  `pre-commit` hook (cannot see the message); a server-side hook (not available locally).
- **Tradeoff / known limitation:** `git commit --no-verify` skips it, and it cannot tell an
  amend from a new commit. The audit detects both afterwards and is the only part an agent
  cannot skip once it runs in CI. A rebase, squash or cherry-pick that rewrites a verified
  commit, or any commit that slipped past the hook, fails the audit from then on, because
  history does not change. The owner clears it by listing the commit in an "Audit
  exceptions" table in `docs/PLAN.md` with a reason and an approver; the audit then reports
  that commit on every run and does not check it. A commit that removes the gate script is
  itself an audit failure. A merge commit is
  judged on what differs from all of its parents. A finished milestone's status must be
  exactly `done`; `done (pre-gate)` is the one other accepted form, is reported on every
  audit and is not checked, so it rests on the owner noticing a misuse.
- **Where:** `harness/bin/milestone-check.sh`, `harness/githooks/commit-msg`,
  `harness/bin/install-githook.sh`.

## D-08 — Claims live in a table in PLAN.md; changes need a ledger row  (2026-12-15)

- **Problem:** "done when" was prose, so nothing could check that a milestone's evidence
  matched what was promised, or that the promise had not been weakened.
- **Approach:** one table row per claim: ID, type (`run`, `artifact`, `read`), required level,
  acceptance criteria, command, provenance file. Tables are found by their first header cell
  and columns by name. A changed or removed row needs a new row in "Claim changes" naming
  it, in the same commit; the claims at the completion commit must equal those at the
  verified commit.
- **Why:** the plan stays the one place the owner reads, and a markdown table needs no new
  file format or parser dependency (awk).
- **Alternatives rejected:** a YAML or JSON claims file (second source of truth, needs a
  parser); free-text done-when (not checkable).
- **Tradeoff / known limitation:** added claims need no ledger row, so claims can be added
  after approval without a record. Whether a command really proves its claim is the
  verifier's judgment, not something the gate can check.
- **Where:** `plan_awk`, `plan_validate` in `harness/bin/lib-plan.sh`; `claim_facts` in
  `harness/bin/milestone-check.sh`.

## D-09 — Evidence is written by a script, in a disposable clone, at one commit  (2026-12-15)

- **Problem:** verification was asked to run "from a clean checkout" of work that was not
  committed yet, and the record was free-form prose an agent typed (audit I1, S2).
- **Approach:** `verify.sh run MN [commit]` clones the repository into a temporary directory,
  detaches at the commit, removes the remote, checks integrity, runs the claims, checks
  integrity again (clone `HEAD` and tracked files; non-documentation files in the source
  checkout), and writes `docs/verification/MN.md` with a digest. `read` claims are added
  with `verify.sh note`; `verify.sh close` repeats the integrity check and deletes the clone.
  The verifier keeps unrestricted shell for exploratory checks inside the clone.
- **Why:** a clone is fully separate from the working checkout and leaves no trace in it; a
  script gives every record the same checkable shape.
- **Alternatives rejected:** `git worktree` (shares the repository's metadata and lock
  files); restricting the verifier's shell (it could no longer design its own checks, which
  found real gaps in M1); letting the verifier write the file (free-form, uncheckable).
- **Tradeoff / known limitation:** nothing prevents a command or the verifier from
  modifying files; the checks detect changes to tracked files in the clone and to
  non-documentation files in the source checkout only. The digest stops accidental edits,
  not a deliberate recomputation. A clone has no untracked files, so anything a claim needs
  must be committed or produced by the command. The commit must be reachable from a branch.
- **Where:** `harness/bin/verify.sh`; `docs/verification/README.md` states the limits.

## D-10 — Three evidence levels; expensive runs are RECORDED from provenance  (2026-12-15)

- **Problem:** paid or non-deterministic runs cannot be repeated for verification, and a
  bare exit code proves nothing about what ran.
- **Approach:** VERIFIED, RECORDED, INSPECTED, in that order. `record-run.sh` runs the
  command once and writes a provenance file: claim, command line, commit, start and end
  time, exit code, runner, and a SHA-256 per artifact. `verify.sh` marks an `artifact` claim
  RECORDED only if that file is complete, the commit is the verified one or an ancestor,
  the exit code is 0 and every hash matches. It becomes VERIFIED only if the claim's
  recomputation command then succeeds on those raw outputs. The gate rejects any result
  below the level the plan requires.
- **Why:** it separates "this ran and these are its outputs" from "we reproduced it", and
  lets a metric be recomputed independently without paying for inference again.
- **Alternatives rejected:** accepting a recorded exit code (insufficient); requiring
  re-execution (spends money and is not deterministic); an experiment-tracking service or
  database (a dependency, and research-specific).
- **Tradeoff / known limitation:** RECORDED trusts the provenance file's account of the run.
  Untracked raw outputs are read from the working checkout after their hash matches, so they
  must still be on the verifying machine. The command line is stored as typed;
  `record-run.sh` refuses one that looks like it carries a credential, by a simple pattern.
- **Where:** `harness/bin/record-run.sh`; `check_artifact` in `harness/bin/verify.sh`;
  `check_completion` in `harness/bin/milestone-check.sh`.

## D-11 — The git hook is installed only where no hooks exist  (2026-12-15)

- **Problem:** setting `core.hooksPath` in a repository that uses husky, pre-commit or its
  own hooks would silently disable them.
- **Approach:** `install-githook.sh` sets `core.hooksPath` to `harness/githooks` only when no
  hooks path, hook manager file or active hook exists. Otherwise it changes nothing and
  prints the one line to add to the existing `commit-msg` hook; once that line is there,
  `yoke-check` and session start report the gate as installed.
- **Why:** never silently overwrite existing configuration.
- **Alternatives rejected:** chaining hooks automatically (fragile across hook managers).
- **Tradeoff / known limitation:** in such repositories the gate is off until the owner adds
  the line; session start and `yoke-check` warn until then. A fresh clone needs
  `make setup` once, because git does not clone hook configuration.
- **Where:** `harness/bin/install-githook.sh`, `yoke-setup` in `harness/yoke.mk`.

## D-12 — A generated project is a valid source for the bootstrap  (2026-12-22)

- **Problem:** `new-project.sh` named the project by replacing one sentence of the template's
  `AGENTS.md`. In a generated project that sentence is already gone, so its own `make new`
  and its regression suite (which bootstraps from a copy of the repository it runs in)
  produced a project still carrying the parent's name, without any message. A first-time
  user saw `make yoke-test` fail in a project they had just created.
- **Approach:** the description line is recognised in two forms: the template sentence, and
  the `Project: <name>. (Replace this paragraph.)` line an earlier bootstrap wrote. The
  first such line is rewritten with the new name. Any other description was written by a person: `AGENTS.md`
  is copied unchanged and the script prints a note naming the file to edit. Tests that
  depend on the description, or on recognising the shared rules after adoption, set that
  content in their fixture instead of assuming the repository under test is the pristine
  template.
- **Why:** the harness, its tests and `make new` are all distributed, so the bootstrap runs
  in generated projects whether or not that is its main use. "(Replace this paragraph.)" is
  already the visible marker that the description is untouched; no hidden marker or second
  copy of `AGENTS.md` is needed.
- **Alternatives rejected:** a canonical `AGENTS.md` under `harness/templates/` (two copies
  of the shared instructions to keep in step); a hidden marker comment (survives a rewritten
  description and would then overwrite it); refusing to bootstrap from anything but the
  template (the distributed gate and flow tests bootstrap too, so the suite could not run
  downstream); fixing only the test (the script would still mis-name silently).
- **Tradeoff / known limitation:** a project bootstrapped from a customised project inherits
  that project's description until someone edits it; the note says so. Other inherited
  wording is ISS-04.
- **Where:** `harness/bin/new-project.sh`; `describe_source` and the `test_new_*` tests in
  `harness/tests/test_new_project.sh`; `mark_source_rules` in
  `harness/tests/test_adopt.sh`.
