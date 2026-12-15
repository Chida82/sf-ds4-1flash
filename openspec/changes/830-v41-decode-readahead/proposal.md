# Proposal

Gated on `820-v41-attention-submit` (order of `800`).

## Why

Three upstream commits read ahead for the next layer's experts during
streamed decode:

- **`a646358`.** While the current layer finishes, the GPU runs the next
  layer's norm and router on the current FFN input. The CPU reads those ids
  back and issues `F_RDADVISE` for up to four guessed experts that are not in
  the cache. A gate measures the process's physical disk reads
  (`proc_pid_rusage`, `ri_diskio_bytesread`) at token boundaries: it turns the
  read-ahead on above a 128 MiB per token average and off below 64 MiB.
- **`da02932`.** The guess and the real route are read at the same sync
  point. Required reads start first, then the hint for the following layer,
  while the shared expert and the outstanding loads run.
- **`cabeccf`.** The same read-ahead runs in token-major prompt steps, not
  only when logits are produced.

This child tried route prediction twice, and both were rejected (perf-record,
Rejected ideas):
- `145`: a CPU guess cost 85 us per layer, and decode lost 2.1% and 1.7%.
- `170`: an int8 guess on one core cost 0.7% on its own, more than a third of
  what a sustainable policy could hide.

Upstream's guess runs on the GPU and only hints the kernel's read-ahead. It
does not read into cache slots. So its cost model differs from both rejected
attempts, and `docs/upstream-prs.md` already lists `a646358` as a candidate.

Two facts set the ceiling:
- **Upstream's own gate may never fire here.** At `82GB` this child's decode
  misses about 4.4 experts per token at 2K (41 MiB, perf-record), below the
  64-128 MiB band.
- **The page cache does serve these reads.** It already serves 20-28% of the
  miss reads (the `240` row), so an `F_RDADVISE` hint can turn a later read
  into a page-cache hit.

## What Changes

- S0, no code: measure per-token physical reads in decode at 2048 and 8192
  on 1214. Also measure upstream `2c2efba`'s forecast on this machine with
  `DS4_METAL_V41_SSD_LOOKAHEAD=0` and `=1` (decode, same flags). Together they
  give the ceiling and the guess cost on the GPU.
- Gate: if upstream's forced read-ahead does not beat its own off run by 2%
  on decode, close the change with that number. Port nothing.
- S1, past the gate: port `a646358` and `da02932` onto this child's decode
  (the `132`/`210` split, `145`'s split-deferred misses), adapted to its
  structure. Port `cabeccf`'s gate widening. Keep upstream's switch names
  `DS4_METAL_V41_SSD_LOOKAHEAD` and
  `DS4_METAL_DISABLE_STREAMING_EXPERT_READAHEAD`.
- S2: tune the gate thresholds on this child's read rates, if S1's default
  gate never fires at `82GB`.

## Capabilities

### New Capabilities
- `decode-expert-readahead`: whether and when streamed decode guesses the
  next layer's experts and hints their reads.

### Modified Capabilities
None.

## Impact

- Code past the gate: `ds4.c` (`ds41_graph_layer`, `ds41_moe_partial`,
  `ds41_graph_step`, `ds41_gpu_graph` fields), `ds4_metal.m` (read-ahead
  range, pending-load match), `ds4_deepseek41_gpu.h`, `ds4_env.def`.
  Upstream's version is about 180 lines; `da02932` is -10.
- Output: bitwise. The real router makes every selection; a guess only hints
  reads.
- Speed: decode 2048/8192 and the guard decode; append (`cabeccf`'s
  token-major steps).
- Docs: `AGENTS.md` (streaming decode paragraph, switch list),
  `speed-bench/perf-record.md`, `docs/upstream-prs.md` (`a646358`, `da02932`,
  `cabeccf`, and `3df94e1`'s note on `forecast_enabled`).
