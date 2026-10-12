
## Documentation rules

- Every consequential decision becomes a numbered D-nn entry in `docs/decisions.md` in the
  same commit, with all six fields (problem, approach, why, alternatives rejected, tradeoff,
  where).
- Each milestone's done-when includes: `docs/walkthroughs/MN-*.md` per the contract in
  `docs/walkthroughs/README.md`, the regenerated `results/report.html`, updated code pointers
  in `docs/executionflow.md`, the component table in `docs/architecture.md`, and a status
  line in `docs/PLAN.md`.
- `make report` regenerates `results/report.html`: self-contained, offline, standard library
  only. Extend it whenever a new component appears.
- Every working session ends with a dated entry at the top of `docs/LOG.md`.
- Before a milestone's walkthrough, the `verifier` subagent reproduces the milestone's claim
  from a clean checkout and writes `docs/verification/MN.md`. The commit gate blocks a
  milestone commit without it. Label evidence VERIFIED (ran it) or INSPECTED (read it).
  Never upgrade silently.
- Commit at the end of every milestone with a dated, imperative message. Never push without
  the owner.
