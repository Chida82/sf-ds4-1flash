# Proposal

Gated on the `9954874` sync: this change starts only once that sync is on
`main` (tag `sync-9954874`) and `deepseek-v4.1-flash.gguf` points at the 1214
checkpoint.

## Why

The default model is now the 1214 checkpoint. Every speed figure in
`speed-bench/perf-record.md` was taken on 1017, and a checkpoint change moves
the greedy tokens, hence the expert reads and the cache state. Segment rows
measured on 1017 are not comparable with anything run on 1214, so the A/B of
the next changes needs a start row on 1214.

On the same day, upstream landed 16 commits (`99548747..2c2efbae`) that
rework V4.1 Metal SSD streaming on both phases. Together with `a646358` they
make six groups, each the subject of a change (`810`-`860`). At the
`b3f5018` sync, this child was faster than upstream on every phase (decode
29.6 against 22.1 t/s, prefill to 8192 451-473 against 298-312 t/s). One run
of upstream before and after the 16 commits, next to this child, says per
scenario whether upstream now wins. That decides the order and the priority
of `810`-`860` before any of them ports a line.

## What Changes

- A new segment of `speed-bench/perf-record.md`: an A/A start row on the
  `main` commit carrying the `9954874` sync, on the 1214 Q2 GGUF, every
  headline kind.
- A three-way comparison on the same GGUF and flags, outside the harness
  (upstream's bench has no `--frontiers` or `--cache-stats`):
  upstream `9954874` (the sync base), upstream `2c2efbae` (the 16 commits),
  and this child's `main`. Same scenarios as the harness kinds, expressed as
  frontier sweeps both benches accept.
- A verdict per group (`810`-`860`): the scenario it targets, the gap between
  upstream and this child there, and whether the group stays, moves up or
  down in the order, or closes at its gate.
- `docs/upstream-prs.md`: one line per commit of `99548747..2c2efbae`, plus
  `a646358`'s line pointing at its change. Each line is `candidate -> <NNN>`,
  or `history`/`not reachable` with the reason. `151057e`'s ROCm half and the
  MXFP4-only parts are named as such.

No runtime code changes.

## Capabilities

### New Capabilities
- `upstream-comparison`: how this child's speed is compared with upstream's
  on the current checkpoint, and where the result is kept.

### Modified Capabilities
None.

## Impact

- Code: none. Scripts written for the comparison live in the scratchpad, and
  the commands go into the perf-record section.
- Docs: `speed-bench/perf-record.md` (new segment, new section),
  `docs/upstream-prs.md` (16 + 1 lines), the proposals of `810`-`860` (order,
  priority and gate, when the comparison changes them).
- Machine time: about 3-4 hours of model runs, all needing the owner's go
  (the machine must be free).
