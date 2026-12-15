# M1 — Safe installation and existing-repository adoption

Written for the owner. Implementation commit: `86cf895`. Evidence: `docs/verification/M1.md`.

## What was built

Yoke can now be put into a new or an existing repository without copying anything it should
not and without overwriting anything that is already there. Both install paths read the same
source: files committed at `HEAD` that `harness/dist.manifest` lists. Adoption plans every
path before it writes, stops on any conflict, records what it did, and can undo it. Setup no
longer deletes a skills directory. Both safety hooks now block when they cannot read the
command. A plain-bash test suite (41 tests) covers each of these.

## Component diagram

```mermaid
flowchart LR
  classDef new fill:#ffe9a8,stroke:#b58900
  HEAD[(committed HEAD)] --> lib[lib-dist.sh]:::new
  manifest[dist.manifest]:::new --> lib
  lib --> newp[new-project.sh]
  lib --> adopt[adopt.sh]:::new
  newp --> link[link-skills.sh]:::new
  adopt --> link
  setup[yoke-setup in yoke.mk]:::new --> link
  adopt --> record[(git-dir/yoke-adopt: manifest + backups)]:::new
  tests[harness/tests/run.sh]:::new -.-> newp
  tests -.-> adopt
  tests -.-> setup
  tests -.-> hooks[block-dangerous.sh, commit-gate.sh]
```

## Sequence: adopting into an existing repository

```mermaid
sequenceDiagram
  participant O as owner
  participant A as adopt.sh
  participant L as lib-dist.sh
  participant T as target repo
  O->>A: adopt.sh <repo> --apply
  A->>L: dist_extract (git archive HEAD)
  A->>L: dist_list (manifest -> action + path)
  loop every path
    A->>A: path_problem, then own / seed / plan_json / plan_block
  end
  A->>O: print plan
  alt any conflict
    A->>O: exit 3, nothing written
  else clean
    A->>T: require clean working tree
    A->>T: write record line, then file (backup first if modified)
    A->>T: link-skills.sh
    A->>O: how to review, undo and check
  end
```

## Where to look

| File | Purpose | Key functions |
| :- | :- | :- |
| `harness/dist.manifest` | What may be distributed, and what adoption does with each path | — |
| `harness/bin/lib-dist.sh` | Reads the committed snapshot through the allowlist | `dist_extract`, `dist_list` |
| `harness/bin/adopt.sh` | Adoption: plan, apply, undo | `path_problem`, `merge_json`, `plan_json`, `plan_block` |
| `harness/bin/link-skills.sh` | Adds skill links, never replaces | `link` |
| `harness/bin/new-project.sh` | Bootstrap from the same distribution | — |
| `harness/yoke.mk` | Prefixed make targets | `yoke-setup`, `yoke-check`, `yoke-test` |
| `harness/hooks/block-dangerous.sh`, `commit-gate.sh` | Fail closed on missing `jq` or bad payload | first 15 lines of each |
| `harness/tests/` | Runner, helpers, four test files | `mk_source`, `mk_target`, `snapshot` |

## How to run it

```bash
make yoke-test                              # 41 tests, about 45 seconds
harness/bin/adopt.sh ../some-repo           # dry run, changes nothing
```

## Audit-log excerpt, explained

From the verifier's run at `86cf895` (full table in `docs/verification/M1.md`):

- `make yoke-test` → exit 0, "41 passed, 0 failed". Every regression test passes from a clean clone.
- `adopt.sh <repo>` then `--apply` → the user's `AGENTS.md`, `README.md`, `Makefile` and skill
  are byte-identical; `permissions.allow` is still `["Bash(npm test)"]`. Nothing the user owned
  changed and no permission was broadened.
- A regular file named `docs` in the target → exit 3, tree identical. The preflight catches
  a path that would have failed part-way through.
- Hooks with `jq` off `PATH` → exit 2 for a harmless `ls`. They no longer fail open.

## Review

The reviewer subagent found two blockers before the implementation commit: a file where a
directory was needed passed preflight, and marker words in prose could cause `AGENTS.md` text
to be deleted without the flag. Both were fixed with tests, along with seven smaller findings.
The commit body of `86cf895` lists what was applied and what was declined.

## Decisions added

D-01 to D-06 in `docs/decisions.md`: distribution from committed HEAD through an allowlist;
plan-then-write adoption; no permission or `AGENTS.md` change without a flag; recorded and
undoable applies; skill links are only added; hooks fail closed and tests are plain Bash.

## Known limits after M1

- Verified on macOS only. Linux and WSL are untested until CI exists (M4).
- No upgrade command: adopting a newer Yoke over an older one reports changed files as conflicts.
- Bootstrapping from a derived project still copies tracked allowlisted files such as its `README.md`.
- Writes are not atomic; an interrupted apply is recovered with `--undo`.
- `commit-gate.sh` is unchanged apart from failing closed; it is replaced in M2.

## What changed in the docs

`docs/PLAN.md` (new, M1 marked done), `docs/decisions.md` (D-01 to D-06), `README.md`
(adoption section, box listing), `AGENTS.md` (layout table), `docs/LOG.md` (new).
