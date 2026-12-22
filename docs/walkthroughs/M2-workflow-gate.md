# M2 — Workflow and instruction correctness, including the milestone gate

Written for the owner. Verified commit: `98da51d`. Evidence: `docs/verification/M2.md`.

## What was built

A milestone can now be finished in only one way: claims are written first, the code is
committed, one exact commit is verified in a temporary clone, and a documentation-only
commit carrying the trailer `Milestone: MN` records the result. The check that enforces this
runs from a git `commit-msg` hook, so it sees the final message and the exact tree being
committed, and it applies to every agent and to people alike. The old gate, which guessed
at intent by matching the text of a shell command, is deleted along with its
`HARNESS_SKIP_GATE` override. Evidence has three levels (VERIFIED, RECORDED, INSPECTED) and
the gate holds each claim to the level the plan requires for it.

## Component diagram

```mermaid
flowchart LR
  classDef new fill:#ffe9a8,stroke:#b58900
  plan[(docs/PLAN.md: claims, ledger, exceptions)] --> parser[lib-plan.sh]:::new
  parser --> verify[verify.sh]:::new
  parser --> gate[milestone-check.sh]:::new
  verify --> clone[(temporary clone at one commit)]:::new
  verify --> evidence[(docs/verification/MN.md)]:::new
  record[record-run.sh]:::new --> prov[(provenance JSON + artifact hashes)]:::new
  prov --> verify
  hook[githooks/commit-msg]:::new --> gate
  evidence --> gate
  install[install-githook.sh]:::new --> hook
  audit[milestone-check.sh --audit]:::new --> gate
  tests[harness/tests: gate, verify, flow]:::new -.-> gate
  tests -.-> verify
```

## Sequence: finishing a milestone

```mermaid
sequenceDiagram
  participant A as agent
  participant V as verifier
  participant S as verify.sh
  participant G as commit-msg gate
  A->>A: commit claims (docs/PLAN.md), then implementation commits
  A->>V: milestone ID and commit
  V->>S: verify.sh run MN <commit>
  S->>S: clone at commit, fingerprint, run each claim, fingerprint again
  S->>V: docs/verification/MN.md (results, exit codes, digest)
  V->>S: verify.sh note MN MN-Cn "..." for each read claim, then close
  A->>G: git commit (docs only, trailer Milestone: MN)
  alt evidence valid, only docs/ and README.md differ, every claim at its level
    G->>A: commit accepted
  else anything else
    G->>A: rejected, with the reason
  end
```

## Where to look

| File | Purpose | Key functions |
| :- | :- | :- |
| `harness/bin/lib-plan.sh` | Reads the claims, status, ledger and exception tables from `docs/PLAN.md` | `plan_awk`, `plan_validate`, `level_rank`, `evidence_digest` |
| `harness/bin/verify.sh` | Runs claims at one commit in a temporary clone and writes the evidence | `run`, `note`, `close`, `source_fingerprint`, `check_artifact` |
| `harness/bin/record-run.sh` | Records an expensive run once, with artifact hashes | — |
| `harness/bin/milestone-check.sh` | The gate and the history audit | `check_completion`, `check_snapshot`, `facts`, `claim_facts` |
| `harness/githooks/commit-msg` | Calls the gate | — |
| `harness/bin/install-githook.sh` | Turns the hook on only when no other git hooks exist | `calls_gate` |
| `harness/tests/test_gate.sh`, `test_verify.sh`, `test_flow.sh` | Regression tests for the above | `mk_project`, `verify_m0`, `stage_completion` |
| `AGENTS.md` | "Milestone flow" and "Subagent checkpoints": the one description of the flow | — |

## How to run it

```bash
make yoke-test          # the whole suite, about three minutes
make yoke-verify M=M2   # verify a milestone at HEAD
make yoke-audit         # check history against the evidence
```

## Audit-log excerpt, explained

From the verifier's run at `98da51d` (full table in `docs/verification/M2.md`):

- `harness/tests/run.sh` → exit 0 in 190s. All 110 regression tests pass in a temporary clone.
- `run.sh gate_completion` → exit 0. The verifier then disabled the outside-`docs/` check in
  a scratch copy and 3 of those 13 tests failed, so the tests do detect a broken gate.
- `milestone-check.sh --audit` → exit 0, "2 commit(s) checked". Neither commit touches a
  status, evidence file or claim, so this proves little; see the limits below.
- In scratch copies with the real hook: a code change with the trailer, `done` without the
  trailer, a changed claim without a ledger row and a hand-edited evidence file were each
  rejected (exit 1). A valid completion commit was accepted (exit 0).
- A commit made with `--no-verify` that marked the milestone done was accepted by git and
  then reported by the audit (exit 1).
- The three `read` claims were read, not run: INSPECTED.

## Review

The reviewer subagent read the implementation twice before it was committed. The first
pass found two blockers: a `git mv` of a code file into `docs/` passed a completion commit,
and a merge commit was judged against one parent only. Both were fixed with tests, with
fourteen smaller findings. The second pass closed both blockers and found five more
should-fix items, also applied with tests. Those last five fixes were not read by a reviewer
again. The commit body of `79d8a42` lists what was applied.

## Decisions added

D-07 to D-11 in `docs/decisions.md`: the gate is a git hook, not an agent hook; evidence is
produced in a temporary clone at one commit; three evidence levels that are never upgraded
by hand; claims live in a table in the plan with a change ledger; existing git hooks are
never replaced.

## Known limits after M2

- `git commit --no-verify` skips the hook, and the hook cannot tell `--amend` from a new
  commit. The audit reports both afterwards, but nothing runs the audit automatically until
  CI exists (M4).
- A rebase or squash that rewrites a verified commit breaks its evidence.
- The verifier's shell is not prevented from modifying files. `verify.sh` detects changes to
  tracked files in the clone and to non-documentation files in the working checkout only.
- The evidence digest catches accidental edits, not a deliberate recomputation.
- `done (pre-gate)` and the "Audit exceptions" table are accepted without evidence.
- The gate checks that a claim change has an approver written down, not who it is: the
  verifier weakened a claim with the approver "nobody at all" and it was accepted.
- Only statuses beginning with "done" need the trailer; `complete` or `finished` pass.
- The hook and the audit run the working-tree copy of the gate script, so a commit that
  weakens that script is not detected; only its removal is.
- Claim M2-C12 says no commit had been made under the gate. Two had, both trivial for the
  audit. The claim could not be reworded here without verifying again, so it is recorded
  as ISS-23.
- Verified on macOS only. Codex has not been run.

## What changed in the docs

`AGENTS.md` (milestone flow, checkpoint table), `README.md` (flow and its limits),
`docs/PLAN.md` (claims, ledger, statuses), `docs/decisions.md` (D-07 to D-11),
`docs/verification/README.md` (evidence format), `docs/ISSUES.md`, `docs/LOG.md`, the
`plan-project` skill and its templates, and both verifier and reviewer definitions.
