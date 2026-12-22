---
name: new-experiment
description: >
  Scaffold a new experiment folder under experiments/ with the standard layout (config.yaml,
  notes.md, results/, a swappable component stub). Use whenever an experiment, ablation, or
  reproduction is about to start. Cheap and safe; the model may invoke it.
argument-hint: "<short-name> [one-line hypothesis]"
---

Create `experiments/YYYY-MM-<short-name>/` (this year and month) from the arguments: $ARGUMENTS

(If the line above shows a literal `$ARGUMENTS`, your tool did not substitute it: take the
arguments from the user's message.)

Layout (create exactly this, nothing more):

```
experiments/YYYY-MM-<short-name>/
  config.yaml        # the ONE variable under test lives here, with baseline and intervention values
  component.py       # the swappable piece (model head, decoder, prompt, loss...). Stub with a docstring.
  notes.md           # hypothesis, what "success" and "null" look like, running log of decisions
  results/.gitkeep   # raw per-seed outputs land here; never hand-edit
```

`config.yaml` must contain: `experiment`, `hypothesis`, `variable` (name, baseline, intervention),
`seeds: [0, 1, 2]`, `model`, `dataset`, `metric`, `compute: {backend: local|modal, gpu: null}`.

`notes.md` opens with the hypothesis in one sentence, then two headings: "What would change my
mind" and "Log". Append to Log with a date on every meaningful decision.

Shared code (runner, logging, metrics, loaders) lives outside the experiment folder and is
imported. If no shared runner exists yet, say so and propose where it should live; do not copy
one into the folder.

Finish by printing the tree you created and the next command to run.
