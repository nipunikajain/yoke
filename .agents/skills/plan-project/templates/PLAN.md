# Plan: <project> — milestone roadmap

## Context
<What exists now.> <What the owner asked for, in their words.> <The stated risk.>

## Review changes
| # | Change | Where it lands |
| :- | :- | :- |
| R1 | | |

## Milestones
| ID | Name | <Risk column, e.g. LLM?> | Done when |
| :- | :- | :- | :- |
| M0 | Foundation (≈1 hour) | No | docs set complete, `make test` / `make lint` clean, committed |
| M1 | <deterministic core> | No | <verifiable number>; `make report` works; walkthrough; committed |
| M2 | <scripted stand-in, "true by construction"> | No | pipeline passes with the stub; every rule has a named test; **pre-registration commit** |
| M3 | <first real result> | Yes | <number> with the real component, N runs; cost per run in the log; walkthrough |
| M4 | Baselines + first scorecard | Yes | primary published baseline, own variant, this project; scorecard committed |
| M5 | Scale + stats | Yes | <scenarios × runs × models incl. one out-of-family>; intervals; walkthrough |
| M6 | Stretch | Yes | <clearly optional> |

Key ordering decision: deterministic components are built and tested before the expensive
component, with a scripted stand-in so the whole pipeline runs at zero cost first.

## Decisions seeded in M0
D-01 … (see docs/decisions.md)

## M0 work (time-boxed)
1. …
N. Commit M0. Start M1 in the same session.

### Files touched in M0
| File | Action |
| :- | :- |

## Verification
1. `make check` passes.
2. `make lint` and `make test` pass.
3. Every file in `docs/README.md`'s reading order exists.
4. `docs/decisions.md` has D-01…D-nn, each with all six fields.
5. `git log` shows the M0 commit; `git status` clean; nothing pushed.
