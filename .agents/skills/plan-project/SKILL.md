---
name: plan-project
description: >
  Turn a project brief into a milestone plan plus the documentation set that lets the owner
  follow the build end to end (PLAN, architecture, executionflow, decisions, LOG, walkthroughs,
  report). Use when starting a project from a brief, when the owner asks for "a plan in
  milestones", or when a repo has code but no plan or decision record. Deterministic-first,
  pre-registered, commit-per-milestone.
argument-hint: "<path to brief or one-line problem statement>"
---

Brief or problem statement: $ARGUMENTS

(If the line above shows a literal `$ARGUMENTS`, your tool did not substitute it: take the
arguments from the user's message.)

You are producing two things: a milestone plan the owner can approve, and a documentation set
the owner can read to understand every line that gets built. The owner's standing risk is
"you will code me a repository I will not understand". Every choice below serves that.

Templates for every file are in `templates/` next to this skill. Read them before writing.

## Phase 1 — Plan draft (stop for approval before Phase 2)

Write `docs/PLAN.md` from `templates/PLAN.md`, keeping its `Status: DRAFT` line. This file is
the only thing written before approval. (In Claude Code plan mode nothing can be written:
present the same content as the plan and save it once the owner approves.) The plan must
contain, in order:

1. **Context.** What exists in the repo now, what the owner asked for in their words, and the
   stated risk. Three short paragraphs at most.
2. **Review-change ledger.** A table `R-n | change | where it lands`. Empty on the first draft;
   every owner comment on a later draft becomes a row that names the file it changes.
3. **Milestone table.** Columns: `ID | Name | <risk column> | Status | Done when`, as in the
   template. Status is `todo`, `in progress` or `done`, nothing else. The risk column is
   whatever makes a milestone expensive or non-deterministic in this project (LLM calls, paid
   compute, external API, real users). Rules:
   - **Deterministic first.** Everything cheap and testable (environment, data, scoring, gates,
     report) is built and unit-tested before the first expensive component.
   - **Scripted stand-in.** The milestone before the first expensive one runs the whole
     pipeline with a scripted or stubbed version of that component, so the pipeline works at
     zero cost and zero randomness. Label that milestone "true by construction". Label the next
     one "first real result".
   - **M0 is time-boxed** (about one hour): docs set, project skeleton, lint and tests green,
     committed. The next milestone starts in the same session.
   - **Done-when is verifiable** by a command, a file, or a number, and every part of it
     becomes a row in the claims table (item 8).
   - **Stretch goals** are a separate last milestone, clearly marked.
4. **Decisions seeded now.** Numbered D-nn entries (format in `templates/decision-entry.md`)
   for everything that is expensive to change later or changes a result. Minimum set:
   ordering (deterministic first); package layout; what counts as evidence and ground truth;
   which components may call the expensive thing and which must not; toolchain and pins;
   **the expensive provider, models, roles and budget cap, decided now with a fail-fast
   startup check** for external ids; every scoring or normalization rule; known limitations
   stated as decisions; pre-registration timing; the documentation set and its rules.
5. **Baselines.** The primary baseline is a recognized published one, cited. Your own variant
   is secondary. Include at least one out-of-family configuration so the result is not
   "how X behaves".
6. **Pre-registration.** A dated commit of `docs/preregistration.md` (hypotheses with
   falsifiable predictions, correctness rule, scoring decisions, metrics, run counts, tests)
   lands at the end of the last deterministic milestone, before any expensive run.
7. **M0 work list.** Numbered steps, ending with the implementation commit, the verifier's
   run, the completion commit, and "start M1 in the same session". Include a "files touched"
   table.
8. **Claims.** For M0 now, and for each later milestone before its implementation starts:
   one row per thing that must be true, with a unique ID, a type (`run`, `artifact`, `read`),
   the evidence level it requires and its acceptance criteria. Prefer `run`. Use `artifact`
   for anything expensive or non-deterministic, with a recomputation command wherever the
   result can be recomputed from raw outputs. Use `read` only where nothing can be executed.
   Add the empty "Claim changes" table.

Then stop. Show the owner the milestone table, the M0 claims and the decision list, and wait
for approval or review comments. Fold every comment into the review-change ledger with an
R-n id before touching anything else. On approval the owner, or you at their instruction,
changes the status line to `Status: APPROVED by <name> on <date>`.

## Phase 2 — M0 execution (after approval)

1. Create the documentation set from the templates: `docs/README.md` (reading order),
   `docs/architecture.md`, `docs/executionflow.md`, `docs/decisions.md` (seeded D-nn entries),
   `docs/LOG.md` (first entry today), `docs/walkthroughs/README.md` (the contract).
2. Append the **Documentation rules** section from `templates/docs-rules.md` to `AGENTS.md`
   if it is not already there.
3. Create the project skeleton: package dirs with one-docstring modules, `tests/` with one
   smoke test, `config/default.yaml` holding the decided models, seeds, run counts and budget
   cap, and `Makefile` targets `test`, `lint`, `bench` (placeholder), `report` (placeholder).
   Add the targets to the existing `Makefile`, keeping its `include harness/yoke.mk` line and
   everything else in it. If a target name is already taken, ask instead of replacing it.
4. Root `README.md`: if it is still the template's, replace it with what the project is, a
   link to the brief and `docs/README.md`, setup commands and an empty scoreboard table. If
   the repository already had its own README, do not rewrite it: add a short section with
   those links and show the owner the diff.
5. Run `make check`, `make lint`, `make test`. If a toolchain is missing, say so and leave
   setup instructions in the README rather than faking a pass.
6. Commit the implementation with an imperative subject and a body naming the decisions
   seeded. No milestone trailer on this commit. Never push; the owner pushes.
7. Finish M0 through the milestone flow in `AGENTS.md`, like every later milestone: the
   `verifier` runs `harness/bin/verify.sh run M0` on that commit, then a completion commit
   carries the evidence, `docs/walkthroughs/M0-<name>.md`, the LOG entry and the status
   `done`, with the trailer `Milestone: M0`.
8. Write the claims for M1 and start it.

## Rules that apply to every later milestone

- Each milestone's claims are written before its implementation, and it ends through the
  milestone flow in `AGENTS.md`. The report is regenerated in an implementation commit; the
  completion commit carries the evidence, `docs/walkthroughs/MN-<name>.md` following the
  contract, updated executionflow code pointers, the architecture component table, a LOG
  entry and the PLAN status.
- Anything that changes a result (a scoring rule, a normalization, a resolution policy)
  becomes a D-nn entry in the same commit, with alternatives rejected.
- Label evidence honestly: VERIFIED (executed and validated), RECORDED (an earlier run whose
  provenance and artifact hashes were checked), INSPECTED (read). Never upgrade one to another.
- Budget: track spend per run; stop and report at 80% of the cap. Run anything paid once,
  through `harness/bin/record-run.sh`, and never repeat it just to verify.
