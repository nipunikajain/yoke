# Verification records

One file per milestone, `MN.md`, written by `harness/bin/verify.sh` and by nothing else.
The milestone gate reads it; do not edit it by hand.

## What a record holds

- `Verified-Commit` and `Verified-Tree`: the exact commit the checks ran against.
- `Integrity-Before` and `Integrity-After`: whether the temporary clone was at that commit
  with unmodified tracked files before and after, and whether non-documentation files in the
  working checkout stayed unchanged.
- One row per claim from `docs/PLAN.md`: its type, the level it requires, the result, and a
  short detail (exit code and duration, or the verifier's note).
- `Digest`: a SHA-256 of the rest of the file.

The script never writes command output, environment variables or local file paths into it.
A verifier's note is free text, cut to one line of 300 characters; keeping secrets and local
paths out of notes is the verifier's responsibility. When a claim fails, the last lines of
its output are printed to the terminal, and are not stored.

## Evidence levels

| Level | Meaning | How it is reached |
| :- | :- | :- |
| VERIFIED | Independently executed and validated | A `run` claim's command exited 0 in the clone; or an `artifact` claim's hashes matched and its recomputation command exited 0 on those raw outputs |
| RECORDED | Execution evidence exists and was checked, but the execution was not reproduced | An `artifact` claim's provenance file is complete, names a commit that is the verified commit or an ancestor, reports exit code 0, and every artifact's SHA-256 matches |
| INSPECTED | Examined without execution | The verifier's note on a `read` claim |
| FAILED | The check did not pass | Any of the above failing |

VERIFIED > RECORDED > INSPECTED. The gate compares each result with the level the plan
requires for that claim. A lower level is rejected, and a note cannot be recorded for a `run`
or `artifact` claim.

## Limits

- The verifier has unrestricted shell access. Nothing technically prevents a command, or the
  verifier, from modifying files. The integrity checks detect changes to tracked files in the
  clone and to non-documentation files in the working checkout. They do not detect changes to
  untracked files, to other repositories, or to anything outside the two checkouts.
- RECORDED trusts the provenance file's account of the run. The hashes show the artifacts are
  the ones recorded, not that the run was honest.
- The digest catches accidental or casual edits. Anyone can recompute it deliberately.
- `git commit --no-verify` skips the local hook, and the hook cannot tell an amended commit
  from a new one. `harness/bin/milestone-check.sh --audit` reports both afterwards; run it in
  CI, which agents cannot skip. The audit needs full history and refuses a shallow clone.
- A rebase, squash or cherry-pick that rewrites a verified commit leaves the evidence naming
  a commit that is no longer an ancestor, and the audit then fails. Merge branches with a
  merge commit or a fast-forward.
- History does not change, so a commit that fails the audit fails it on every later run. The
  owner can accept one by adding it to an "Audit exceptions" table in `docs/PLAN.md`
  (`| Commit | Reason | Approved by |`); the audit then reports it each time and does not check
  it. That table is as trustworthy as whoever is allowed to edit the plan.
- A merge commit is judged only on what differs from every one of its parents, so merging a
  branch that completed a milestone needs no trailer.
- Records written before the gate existed (a status such as `done (pre-gate)` in the plan)
  are in a free-form format and are reported by the audit, not checked.
