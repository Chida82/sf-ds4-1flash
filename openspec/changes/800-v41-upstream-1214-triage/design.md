# Design

## Context

See proposal.md - Why. The harness (`speed-bench/ab_bench.py`) drives only
this child's bench: it passes `--frontiers` and `--cache-stats`, which
upstream's `ds4-bench` does not have. Both benches accept the sweep form
`--ctx-start S --ctx-max M --step-incr I --gen-tokens N`, the streaming flags,
`--ctx-alloc`, `--prompt-file` and `--csv`, which the `b3f5018` comparison
used (perf-record, Sync b3f5018). Both trees ship the same
`speed-bench/promessi_sposi.txt`.

The child repo has the `upstream` remote, so the two upstream builds are
worktrees of it: no download, no copy of the GGUF.

## Goals / Non-Goals

Goals: a 1214 start row for the harness; per-scenario numbers for three
builds; a verdict per group `810`-`860`.

Non-goals: no confidence interval for the upstream comparison. Its job is to
point at a direction, and a gap under about 5% counts as "no signal". The
groups' own A/B runs decide what is ported. No MXFP4 runs: this child ships
Q2 only.

## Decisions

**D1. Start row first, with the harness.** `ab_bench.py --a W --b W --kinds
all` on a worktree `W` of the `main` commit that carries the sync, budget
3600, nohup and caffeinate, no `--boost`. If one budget leaves a headline
with fewer than two pairs, run again on the kinds that are missing and pool
with `ab_pool.py`. This is the row every later change compares against.

**D2. Three builds, one script.** Worktrees under `.claude/worktrees/`:
`up-9954874` and `up-2c2efba` (detached at the upstream commits, `make`), and
the `W` of D1. The script runs every build in its own directory, since each
loads `metal/` from its own tree. It runs each scenario in the order
U0 U1 C C U1 U0 (U0 = upstream `9954874`, U1 = upstream `2c2efba`,
C = child), two such rounds, with a `fanboost` cool-down to the same GPU
temperature before each run. Each run writes its CSV.

Why not extend `ab_bench.py` to drive upstream: it would teach the harness a
second bench's flags and output for one comparison. A scratch script is
cheaper, and its commands go into the record.

**D3. Scenarios as sweeps.** Each harness kind maps to the sweep both benches
accept:

| Kind | Sweep | Read |
|---|---|---|
| decode | `--ctx-start 2048 --ctx-max 8192 --step-incr 6144 --gen-tokens 256` | gen t/s at 2048 and 8192; first token after each sweep |
| cold-2500 / 5000 / 10000 | `--ctx-start N --ctx-max N --gen-tokens 16` | prefill seconds |
| append +300 | `--ctx-start 5000 --ctx-max 5300 --step-incr 300 --gen-tokens 16` | prefill seconds of the second frontier |
| append +1500 | `--ctx-start 5000 --ctx-max 6500 --step-incr 1500 --gen-tokens 16` | same |
| short | `--ctx-start 512 --ctx-max 1536 --step-incr 512 --gen-tokens 16` | prefill seconds per frontier |

All runs use `--ssd-streaming --ssd-streaming-cache-experts 82GB --ctx-alloc
32768 --prompt-file speed-bench/promessi_sposi.txt --show-output`. The CSV
column names may differ between the benches. The script maps them once, from
the header of a first run of each, and says how.

**D4. Verdict per group.** For each group, the scenario it targets (proposal
of `810`-`860`) gets three readings: upstream's own gain U1/U0, and the gap
of each upstream build against C. Rules:
- U1 slower than C by more than 5% on the group's scenarios, and U1/U0 under
  5%: the group goes down in the order, and its change states the measured
  ceiling.
- U1 faster than C on the group's scenarios: the group moves up.
- A group whose scenarios show no signal keeps its place.
The owner decides any reorder. The verdicts are written as a table in the
perf-record section, and as one line in each affected proposal.

**D5. Output check.** With `--show-output`, compare the generated text of
U0, U1 and C at each frontier. Upstream claims identical logits for most of
the 16 commits, so U0 and U1 should agree. C against U0 is the parity oracle's
question, and the sync answered it already. Any difference between U0 and U1
is recorded: it bears on which commits can be ported under "output never
changes".

## Risks / Trade-offs

- [Upstream's default build may fail on this machine (a new dependency, a
  CUDA/ROCm default)] → build only the Metal target the README names. If it
  still fails, record why and compare C with U0 only. STOP and report before
  any workaround that edits upstream's tree.
- [Upstream's default cache handling at `82GB` may differ from this child's
  (narrow copies reserved here, `bc6d1c6` lending the reserve there)] → record
  each build's own "cache target" line from stderr next to its numbers. Equal
  flags matter here, not equal internal splits.
- [Thermal drift over 3-4 hours] → interleaved order (D2), cool-down to one
  temperature, two rounds. A gap that flips sign between rounds is "no
  signal".
- [The disk cache state carries from one build to the next] → each run
  starts after the previous one exits. The interleaving gives every build
  both orders, and the first run of the day is discarded as warm-up.
