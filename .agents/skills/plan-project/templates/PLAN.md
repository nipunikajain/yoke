# Plan: <project> — milestone roadmap

Status: DRAFT

<!-- The owner changes the line above to "Status: APPROVED by <name> on <date>". No code is
     written while it says DRAFT. -->

## Context
<What exists now.> <What the owner asked for, in their words.> <The stated risk.>

## Review changes
| # | Change | Where it lands |
| :- | :- | :- |
| R1 | | |

## Milestones
| ID | Name | <Risk column, e.g. LLM?> | Status | Done when |
| :- | :- | :- | :- | :- |
| M0 | Foundation (≈1 hour) | No | todo | docs set complete, `make test` / `make lint` clean |
| M1 | <deterministic core> | No | todo | <verifiable number>; `make report` works |
| M2 | <scripted stand-in, "true by construction"> | No | todo | pipeline passes with the stub; every rule has a named test; **pre-registration commit** |
| M3 | <first real result> | Yes | todo | <number> with the real component, N runs; cost per run in the log |
| M4 | Baselines + first scorecard | Yes | todo | primary published baseline, own variant, this project; scorecard committed |
| M5 | Scale + stats | Yes | todo | <scenarios × runs × models incl. one out-of-family>; intervals |
| M6 | Stretch | Yes | todo | <clearly optional> |

Status is `todo`, `in progress` or `done`. Only a completion commit sets `done`.

Key ordering decision: deterministic components are built and tested before the expensive
component, with a scripted stand-in so the whole pipeline runs at zero cost first.

## Claims

Written for a milestone before its implementation starts. One row per thing that must be
true for the milestone to count as done.

- `run`: a cheap, deterministic command that exits 0 when the claim holds. Requires VERIFIED.
- `artifact`: an expensive or non-deterministic run, done once through
  `harness/bin/record-run.sh`, which writes the provenance file named in the last column.
  Requires RECORDED, or VERIFIED if the Command recomputes the result from the raw outputs.
- `read`: checked by reading. Requires INSPECTED. Use it only where nothing can be executed.

Write a literal pipe inside a cell as `\|`.

| Claim | Type | Requires | Acceptance criteria | Command | Provenance |
| :- | :- | :- | :- | :- | :- |
| M0-C1 | run | VERIFIED | Lint and tests pass | `make lint && make test` | — |
| M0-C2 | read | INSPECTED | Every file in `docs/README.md`'s reading order exists and `docs/decisions.md` has D-01…D-nn with all six fields | — | — |
| M3-C1 | artifact | VERIFIED | <metric ≥ threshold over N runs with the real component> | `<command that recomputes the metric from results/>` | `docs/evidence/M3-C1.json` |

## Claim changes

Changing or removing a claim row above needs a row here in the same commit. Adding one does not.

| Change | Date | Claim | What changed and why | Approved by |
| :- | :- | :- | :- | :- |

## Audit exceptions

Owner only. A commit listed here is reported by `milestone-check.sh --audit` and not checked.
Use it for a commit that slipped past the gate and cannot be redone.

| Commit | Reason | Approved by |
| :- | :- | :- |

## Decisions seeded in M0
D-01 … (see docs/decisions.md)

## M0 work (time-boxed)
1. …
N. Commit the implementation, have the verifier run `harness/bin/verify.sh run M0`, then make
   the completion commit with the trailer `Milestone: M0`. Start M1 in the same session.

### Files touched in M0
| File | Action |
| :- | :- |

## Verification
1. `make check` passes.
2. `harness/bin/milestone-check.sh --audit` passes.
3. `git log` shows the M0 completion commit; `git status` clean; nothing pushed.
