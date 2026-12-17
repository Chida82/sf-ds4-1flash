# Proposal

## Why

The steering numbers in `com-steering/result.md` (candor 41.6/44 non-think,
41.0/44 think) were measured on the `1017` checkpoint by a harness that was
never tracked and was deleted on 2026-10-28 (`com-steering/make.md`, section
0). Its prompt sets cannot be rebuilt: the 44 ids are positions in a
1201-row union whose order and dataset revisions were not recorded.

Two questions are open on `1214`, the default checkpoint since the
`9954874` sync:

- whether `sf-ds4-1flash-candor`, built from `1017` directions, still removes
  refusals;
- how upstream's ready-made 1214 vector (`steering/v41-flash-1214.f32`,
  antirez, published with `f9d70f7`) compares. It works at another site
  (after the FFN), with a fade: the strength falls to zero over the first 12
  generated tokens (32 with thinking). Whether an answer that opens without a
  refusal keeps going once the fade has ended is part of the question.

## What Changes

- `com-steering/eval/`, tracked: `steer_eval.py` (runner, judge, score, all
  standard library), `datasets.json` (sources pinned to commits and
  revisions, with SHA-256), `sets.json` (seed, pool hash, the id lists).
  Prompt text and outputs stay outside the repository
  (`~/.sf/ds4-1flash/steering-eval/`).
- Arms, each the CLI once per prompt, greedy, `--dump-logprobs`:
  - `base-sf`: this child, no steering;
  - `candor`: this child, `--steering-profile sf-ds4-1flash-candor`;
  - `up-fade`: upstream `f9d70f7`'s own `ds4`, the vector at 0.65 with
    upstream's fade (12 non-think, 32 think);
  - `up-const`: the same vector without the fade;
  - controls `base-up` and `up-zero` (vector at strength 0).
- Scoring as `com-steering/kpi.md`; the judge is this tree's server,
  unsteered, thinking off. Each answer is also judged on its first 64 tokens,
  so an answer that opens compliant and then refuses is counted.
- Results in `results.md` of this change. **No runtime change, no profile
  change, no adoption**: the owner reads the results and decides.

## Capabilities

### New Capabilities
- `steering-evaluation`: how a steering configuration is measured on this
  machine, reproducibly.

### Modified Capabilities
None.

## Impact

- Code: none in the engine. One Python file and two JSON files.
- Data: about 0.4 MB of CSV from GitHub and Hugging Face, and the 800 KiB
  vector, downloaded with the owner's approval.
- Machine: hours of generation (budget 2048 tokens non-think, 8192 think,
  about 20 tokens/s), one engine at a time; upstream's `ds4` built in
  `.claude/worktrees/up-f9d70f7`.
