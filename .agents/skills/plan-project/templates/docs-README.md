# docs/

Read in this order:
1. `PLAN.md` — milestones, status, review-change ledger.
2. `architecture.md` — components, what calls what, known limitations.
3. `executionflow.md` — one request end to end, with real file and function names.
   Marked [VERIFIED] (ran it) or [INSPECTED] (read it).
4. `decisions.md` — numbered D-nn entries, six fields each.
5. `walkthroughs/` — one per milestone, following `walkthroughs/README.md`.
6. `preregistration.md` — hypotheses and scoring rules, committed before the first expensive run.
7. `LOG.md` — dated journal, newest first, one entry per working session.

`results/report.html` is the reading surface for runs: self-contained, offline, standard
library only. Regenerate with `make report`.
