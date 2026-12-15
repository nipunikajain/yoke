
## Documentation rules

These add to the working rules and the milestone flow above; they do not repeat them.

- Each milestone's completion commit also carries: the regenerated `results/report.html`
  reference in the walkthrough, updated code pointers in `docs/executionflow.md`, the
  component table in `docs/architecture.md`, and a `docs/LOG.md` entry quoting the verifier's
  verdict. The report itself is regenerated in an implementation commit, before verification.
- `make report` regenerates `results/report.html`: self-contained, offline, standard library
  only. Extend it whenever a new component appears.
- Every working session ends with a dated entry at the top of `docs/LOG.md`.
- Never push without the owner.
