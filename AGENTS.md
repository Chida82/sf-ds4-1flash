# sf-ds4-1flash — agent notes

`sf-ds4-1flash` is a specialized fork of [ds4 / DwarfStar](https://github.com/antirez/ds4)
reduced to **one model on Apple Metal**. It is one *child* of the
[StarForge](https://github.com/Chida82/StarForge) family. This file explains
what this repo is and how to work in it. For code-quality rules read
`AGENT.md` (upstream's notes, trimmed): they apply unchanged.

## Identity

| | |
|---|---|
| Model | see `README.md` first line |
| Shape (`ds4.c`) | `DS4_SHAPE_FLASH41`, the only profile in the binary. `g_ds4_shape` stays **writable** (see below); `config_validate_model` refuses any GGUF whose `general.architecture` is not `deepseek41` |
| Backend | Metal only. No CUDA, no ROCm. CPU path kept as reference/debug and for model-less tests |
| Service | `sfctl`, port `8910`, serve worktree `~/.sf/ds4-1flash/serve` at local `main` (see "Serving (sfctl)") |
| Binaries | `sf-ds4-1flash`, `sf-ds4-1flash-server`, `sf-ds4-1flash-bench`, `sf-ds4-1flash-eval`. No agent binary |
| Server default port | `8002` |
| Home dir | `~/.sf/ds4-1flash` (CLI history; suggested `--kv-disk-dir ~/.sf/ds4-1flash/kv`, or `/Volumes/<drive>/sf-ds4-1flash/kv` when a second drive is in use, see `README.md`) |
| Instance lock | `/tmp/sf-ds4-1flash.lock` (override: `DS4_LOCK_FILE`) |
| Vision | yes, `--vision gguf/DeepSeek-V4.1-Flash-1214-Vision.gguf`. The encoder belongs to one checkpoint: engine open refuses one whose `general.source.revision` differs from the model's (`880`), so when `download.sh main` changes checkpoint, `download.sh vision` changes with it |
| Memory | **SSD streaming is the normal mode**: Q2 is 341 GiB against a 128 GB machine. See "SSD streaming is not optional" below |
| Speculative decoding | none |
| Steering | **only through a profile**: `--steering-profile NAME|FILE` (CLI, eval; always on) or the server's `--steering-profile-on-request NAME|FILE` (loaded off; a request turns it on with a `-steering` model id, `640`) loads a whole configuration from one `.sfsteer` file (vectors, scales, gates; `com-steering/`) and is the only admission. It acts at the weighted HC attention-input fold after Engram and before the norm (`401`, `dir-steering/README.md`): up to two directions at the same site (orthogonal ones compose as an exact 2D removal, non-orthogonal ones as two sequential rank-1 operations), each gated to the think or the answer phase or both. The CLI keeps upstream's `--dir-steering-file`/`-ffn`/`-attn` and `/steer`; on V4.1 the file meets upstream's startup refusal, word for word. The server has no raw steering options. The profile is switched per session (`ds4_session_set_steering`, `630`): on by default in the CLI and eval, and a change drops the session's live KV, so nothing computed under one setting is read under the other; off is bitwise the unsteered model (`make test-deepseek41-steering-session`). This deviates from the StarForge rule that `--dir-steering-file` stays in every frontend (`620`): the raw residual options, the opt-in flag and its environment variable are gone. The recommended default profile is `sf-ds4-1flash-candor` (`406`), whose slots, scales, gates and accepting-run provenance are recorded in `com-steering/README.md`; "default" is the config to pass, never auto-applied. A steered session refuses payloads and snapshots, except in the server, whose steered requests use their own disk store `<kv-disk-dir>/steering`, bound to the profile's bytes by a `PROFILE` marker and emptied when they change (`650`) |
| TP / RDMA / pipeline | tensor parallel (TP, RDMA/TCP) works on the V4.1 graph. **Pipeline (layer-slice) is kept but does not work for V4.1 yet**: the `ds4_session_*layer*` entry points run the old `ds4_gpu_graph` code on a graph V4.1 never allocates (same in upstream). Kept by owner decision, to be fixed: do not ablate the graph code it reaches |
| Upstream base | never written down: `git describe --tags --match 'sync-*' --abbrev=0` names the last sync, `git merge-base HEAD upstream/main` the base. A SHA typed into a file is a second source of truth that goes stale (SPEC.md §A) |

Other children of the family may be installed on the same machine: paths and
ports above are chosen so nothing collides with them or with upstream ds4.

`make cpu` must write its own binaries (`sf-ds4-1flash-cpu`, `-cpu-server`,
`-cpu-bench`, `-cpu-eval`). Upstream links the CPU-reference build over the four
default names; make cannot distinguish the flavours, so a later `make` relinks
nothing and the next model-backed run fails with "requires Metal". Fix the
Makefile at bootstrap rather than warning about it — the warning has already
failed twice.

## SSD streaming is not optional

This is the operational fact that shapes every model-backed command here, and
the one most likely to waste a day if it is missed.

The Q2 release is **340.6 GiB on disk**: about 152 GiB of main weights plus
**189 GiB of Engram tables**. Engram rows are read straight from the file in
*every* mode, resident included — the loader prints `Engram disk-only` — so the
GGUF must sit on a fast local SSD whatever else you do.

On a 128 GB Mac nothing loads without `--ssd-streaming`. With it, a run looks
like this (measured on this tree):

```text
Metal SSD streaming mode enabled; full model residency and warmup are skipped
expert budget before prefill reserve: 8913 (82.62 GiB)
cache target 82.62 GiB = 7.12 GiB prefill headroom + 75.50 GiB dynamic cache
Metal SSD static weights locked 9.37 GiB; pageable 0.00 GiB
V4.1 static context buffers 7994.28 MiB (ctx=32768), Engram disk-only
```

and steady decode runs at about 20 tokens/s (harness `decode 2048` and
`decode 8192`, 256 tokens; 17-18 before the layer queue of
`30-decode-layer-queue`), with the first token after a layer sweep costing
about 0.15 s (1.3 s before `268-aligned-uncached-reads`, 2 s before the slab
residency set of `40-ssd-expert-reads`). The CLI's `generation:` figure
includes that first token. Performance is measured only with a fixed
expert cache, `--ssd-streaming-cache-experts 82GB` (74.40 GiB dynamic, 8026
slots on this machine since the narrow decode copies; 74.88 and 8078 before),
by `speed-bench/ab_bench.py`; the conditions behind
each figure are in `speed-bench/perf-record.md`. The throughput is bounded by
SSD reads, so compare a change against a run in the *same* mode, never a
resident number against a streaming one.

Performance counts at steady state: the expert cache full and the file cache
holding what the build's own earlier runs left, as in continued use. A
process's first run, engine open and first prefill included, may cost about
ten seconds more; that is acceptable, and it is measured only by tests made
for it (the cold start of `750`, the fixed start state in
`speed-bench/residency/README.md`). A change that only speeds up the first run
of a fresh process is not a priority, and one that slows steady state to save
start-up time is not taken. The README tables follow this rule
(`speed-bench/README.md`, README tables).

Pass it everywhere:

```sh
./sf-ds4-1flash --ssd-streaming --ctx 32768 -p "..."
./sf-ds4-1flash-server --ssd-streaming --ctx 32768
./sf-ds4-1flash-eval --ssd-streaming -m deepseek-v4.1-flash.gguf --suite core
./sf-ds4-1flash-bench --ssd-streaming --prompt-file speed-bench/promessi_sposi.txt

DS4_TEST_MODEL=deepseek-v4.1-flash.gguf DS4_TEST_SSD_STREAMING=1 ./ds4_test
```

and for the StarForge parity oracle, which runs upstream and this fork with the
same GGUF, through the machine-level hook rather than per prompt:

```sh
SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh sf-ds4-1flash
```

Without it both binaries fail to load and every prompt is reported as "a binary
produced no output", which reads like an ablation bug rather than a missing
flag. The knobs worth knowing: `--ssd-streaming-cache-experts N|NGB` sets the
expert cache target (auto by default) and `--ssd-streaming-cold` skips the
popularity preload. Expert reads go to an 18-thread pool
(`DS4_METAL_STREAMING_EXPERT_PREAD_THREADS`). The synchronous paths split each
in four 16 KiB-aligned pieces (`DS4_METAL_STREAMING_EXPERT_PREAD_SPLIT`). A decode miss starts early
and reads each family whole: three requests, which `260` measured to be no
slower than pieces. The owned cache slabs sit in a Metal residency set attached to the queue
(`DS4_METAL_DISABLE_STREAMING_SLAB_RESIDENCY=1` turns it off; it saves about
1 s on the first token after a prefill sweep); all three were measured on this
machine by `40-ssd-expert-reads`. Every cache slot is allocated and mlocked at
engine open (`streaming expert cache locked ahead: ...`, `270`). The reason is
the system's user wire limit (`vm.global_user_wire_limit`, 108.8 GiB): it
counts the GPU's wired pages, and `iogpu.wired_limit_mb` does not move it.
Slots locked lazily, as the first prefill seeded them, met that prefill's own
buffers there. From about 86 GB they failed, and the engine shrank the cache
below `82GB`'s. `DS4_METAL_DISABLE_STREAMING_CACHE_LOCK_AHEAD=1` restores lazy
locking. `--ssd-streaming-full-layers` is gone: it only ever applied
to GLM graph streaming, and V4.1 warned and ignored it.

The static weights are the 9.37 GiB every token reads: token embedding,
attention, norms, router, shared expert, HC, indexer, compressor and output
head (`weights_model_map_decode_static_spans`). Upstream locks them when the
7/8 working-set budget admits them next to the cache, and at `80GB` or
`82GB` it does not ("static weights remain pageable"). Pageable statics cost
time once free memory sits at the kernel floor (a full file cache): every
GPU command batch then waits about 290 ms for the kernel to wire them, about
3 s on a 2048 prefill (`DS4_METAL_CB_TIMES`). Since `760`, when the budget
refuses, engine open adds the context buffers, the statics, the cache and the
prefill reserve, and locks the statics if that total fits under
`vm.global_user_wire_limit` less 6 GiB ("... GiB planned wired against the
108.80 GiB user wire limit less 6 GiB: lock"). The first 2048 prefill went
from 144 to 180 t/s and prefill 5000 +22% (harness A/B), output bitwise
identical. Peak wired rose only 0.4 GiB at 32K, since the GPU wired the
pageable statics while it used them anyway; what changes is that they stay
wired between requests too.
`DS4_METAL_DISABLE_STREAMING_STATIC_LOCK=1` keeps them pageable.

When the statics stay pageable, the lock-ahead evicts the oldest file pages,
often static weights an earlier process left. Since `750`, engine open checks
which static pages are missing
(`mincore`) and reads them back before the first prefill ("static weights
prefaulted X of 9.37 GiB"). This costs about 0.1 s when nothing is missing
and 1.8 s cold. The first prefill is then 16% sooner cold and 7% sooner with
a full file cache, and the output is bitwise identical
(`DS4_METAL_DISABLE_STREAMING_STATIC_PREFAULT=1` turns it off). A long-lived
server keeps its static weights between requests: the `750` server test
paged none back in after 2000 generated tokens. So the start state matters
only to a fresh process. Measure one from a fixed state: drop the GGUF
(`speed-bench/residency/touch.py <gguf> evict .`) and read the statics back
(`touch.py <gguf> warm`). No root is needed.

Engines open one at a time, and since `795` `ds4_engine_close` gives back
what the engine wired. Before, it dropped the cache slabs with their slots
still mlocked. Every closed engine stayed wired until the process exited, so
a test that reopened the engine stacked caches: three 16 GiB engines in turn
measured +9.4, +19.7 and +26.7 GiB, and two-engine `ds4_test` entries at the
automatic cache froze the machine twice. Metal returns the pages, and the
machine's wired counter shows them, 0.8-1.6 s after close. So the next open
in the same process waits, at most 5 s, until the counter is back to what was
wired before the previous engine opened. A process that exits after close
does not wait. An engine that does not fit does not start. Lock-ahead
refuses the open when what is already wired (other processes, this engine's
statics), the full cache, the prefill reserve and a 6 GiB margin would pass
`vm.global_user_wire_limit`, and the error names both sides. It does not
shrink the cache: engines run one at a time. Before it refuses, it reads the
counter again for up to 5 s, since a process that has just exited returns its
pages 1-2 s late (the harness's back-to-back runs met this). `82GB` and the automatic cache
fit on an idle machine. A manual `90GB` does not, and neither does a second
engine next to the sfctl service.
`make test-deepseek41-engine-reopen` checks both (16 GiB engines; the
refusal through `DS4_METAL_TEST_WIRE_LIMIT_GIB`).
`ds4_test` in streaming uses a 32 GiB cache unless
`DS4_TEST_SSD_STREAMING_CACHE_GB` asks for another. At the automatic cache,
one engine of its two-session entries wires about 100 GiB (two contexts on
top of 75 GiB of cache) and reaches the user wire limit by itself.

The time to first token is set by the prefill schedule (`ds41_prefill_count`).
A prompt runs as SSD layer sweeps, and a remainder under 256 tokens after the
first sweep runs token by token at the decode rate. Batched and token-major
kernels round differently, so the schedule decides the output. It follows
upstream's except for appends: upstream runs any append under 1024 tokens
token by token once the session holds context and the cache has half the
experts (7680 slots), which `80GB` and `82GB` both pass. Here a sweep cost
about 6.3 s whatever its length (whole-layer reads, before `840`'s selective
delivery below) and a token 31 ms, at 2K and 8K of context,
so since `770` single-box streaming keeps the 256-token minimum for appends
too. A 1000-token chat turn takes 7 s instead of 33, and the harness
`append +300` +52%. `DS4_METAL_V41_WARM_APPEND_MIN=1024` restores upstream's
schedule, bitwise. Since the `b3f5018` sync (upstream `5382eac`), a 2049-8191-token
remainder whose final tile has at least 256 rows is one sweep, so a 5000-token
prompt or a +2500 append no longer ends in a token-major tail
(`DS4_METAL_DISABLE_V41_MEDIUM_SWEEP=1` restores it, with the warm minimum
at 1024: at 256 the short sweep below merges a 3072-8191-token remainder
anyway). Since `850` (upstream `4dd489e`), a remainder of 8192 rows or more
whose last partial tile reaches the warm minimum runs that tile in the same
SSD pass, with the matrix partitions and decoder-suffix bounds a second pass
would have used, so the output is bitwise the two-pass schedule's: a cold
10000-token prompt went from 27.2 to 22.8 s (harness medians, perf-record
"850"). `DS4_METAL_DISABLE_V41_LAST_TILE_PASS=1` restores two passes; `make
test-deepseek41-last-tile-pass` compares them. Since `840` (upstream
`5cbfdf9`), a 32-255-row tail after whole tiles also rides the pass, with the
single-token kernels it would have run afterwards, so its arithmetic is
unchanged. The decode cache is then seeded from the last whole tile too:
a cold 2300-token prompt went from 19.1 to 12.6 s, and the first generated
token costs 0.15 s more, since the tail no longer warms the cache
(`DS4_METAL_DISABLE_V41_ROW_TAIL=1`, `make test-deepseek41-row-tail`).

Since `840` (upstream `977ed6d`, `95dcfa3`, `2c2efba`, rewritten on the
explicit buffers below), a one-tile sweep of up to 1024 rows routes each
layer first and reads only the experts its rows selected
(`ds41_selective_deliver`). 64 rows select 21-27% of a layer's experts and
512 rows about half, and on a warm cache a chat-sized append needs 4-25% of
what a whole layer read: `append +300` went from 6.2 to 2.6 s and a cold
512-token prompt from 11.6 to 8.0 s, bitwise. Above 1024 rows the whole
layer is read while the previous one computes: 2048 measured 3.5% slower on
`append +1500`. `DS4_METAL_V41_SELECTIVE_SWEEP_MAX` sets the limit (0: whole
layers). A session's first prompt of 64-255 tokens is one such pass with the
single-token kernels instead of token by token, so its output is unchanged:
+17-20% at 96-150 tokens, and the first generated token about 100 ms later
(`DS4_METAL_DISABLE_V41_SHORT_GROUPED=1`). Appends under 256 tokens stay
token by token: grouped, as upstream does, they were 6-27% slower here.
Since `910` (upstream `f45833a`) such a sweep also runs the next layer's
router on the current FFN input and reads the experts it guesses while the
layer computes: a cold 512-token prompt went from 7.6 to 6.1 s and 96-150
tokens gained 36-43%, bitwise. A wrong guess costs a read, never output
(`DS4_METAL_DISABLE_V41_SHORT_FORECAST=1`).
`make test-deepseek41-selective-sweep` compares both with whole-layer
delivery while every undelivered expert is overwritten
(`DS4_METAL_V41_SELECTIVE_SWEEP_POISON`), so a read of one would show.

Since `60-prefill-sweeps`:
- a 3072-8191-token remainder runs as one wide sweep when its last partial
  tile is one the plain schedule would batch anyway (0 rows, or at least the
  warm minimum: 256, 1024 in upstream), so 3.5K and 7.5K prompts pay one sweep instead of two;
- below 8192 rows the decoder layers (20-39) of a wide sweep compute only the
  rows the last token depends on, from 2048-row tiles;
- sweeps of 32 rows or more read each layer's experts into two locked
  Metal buffers inside the 7.12 GiB prefill reserve, reading the next layer
  while the current one computes; a slot stays bound through every tile of
  its layer (stderr: "V4.1 prefill reads experts into two explicit layer
  buffers"). Wide sweeps joined in `100-prefill-weight-delivery`; only
  the deferred-decoder sweeps (a 16384-row sweep with 8192 or more tokens
  still to come, so prompts from about 24.5K) page their layers in through
  mmap. These reads use `F_NOCACHE`, which on APFS still leaves about a
  quarter of a read in the page cache unless it starts on a 16 KiB page.
  Expert ranges start every 3041280 bytes. A leaking sweep pushed the decode
  statics out, so `ds41_prefill_expert_pread` reads the partial first page on
  its own (`268-aligned-uncached-reads`).

`DS4_METAL_DISABLE_V41_SHORT_SWEEP=1` restores the plain schedule and
`DS4_METAL_DISABLE_V41_DECODER_SUFFIX=1` turns the suffix off. The explicit
buffers have no switch; they fall back to mmap when the reserve cannot hold
them. All three keep the output bitwise identical. The suffix's token-by-token
branch (batch attention off) folds each reconstructed row with that row's
carried split since `401`; before, the graph copy it loops with still pointed
at the decode scratch, and `--decoder-suffix` was not exact although it is
the test that claims it. A row copy of the graph re-aims only the fields it
assigns: check them against `DS41_PREFILL_ROWS` before trusting a per-row loop.

`DS4_METAL_PREFILL_REPLICA=<path>` (`140-dual-ssd-prefill`, off by default)
names a byte-identical copy of the GGUF on a second drive. The explicit prefill
buffers then read routed `up` from it on 3 of their 8 readers and gate/down
from the model on the others, so both drives read at once; decode, Engram and
every other read keep the model file. At engine open it compares the header
and the 43.51 GiB of routed up against the model (about 7 s with the copy on
the TB5 drive) and refuses to start on a difference, a missing file, the model
file itself, or anything but single-box Metal SSD streaming with the Q2
experts. A later change to the copy stops the next prefill with an error.
Since `265-replica-check-stamp`, a pass is recorded in an extended attribute
on the copy (`com.starforge.sf-ds4-1flash.replica`: both files' device,
inode, size and mtime). The next open skips the comparison while they match
("replica check: stamp matches, comparison skipped").
`DS4_METAL_PREFILL_REPLICA_FULL_CHECK=1` forces it. A tool that rewrites the
copy and restores its mtime defeats the stamp: after such a copy, force the
check once or run `xattr -d com.starforge.sf-ds4-1flash.replica <copy>`.
Output stays bitwise identical (`make test-deepseek41-prefill-replica
REPLICA=<path>`); measured gains are in `speed-bench/perf-record.md`.

Since `145-dual-ssd-decode-misses`, a decode layer with even one missing
expert computes its resident experts in a separate stage while the miss loads
(the split-deferred path used to start at three misses). It measured +0.5%
decode. The same change measured and dropped three other ideas:
- reading misses partly from the TB5 copy;
- a CPU-guessed next-layer prefetch;
- starting an expert before its bytes arrive.

The figures are in `speed-bench/perf-record.md`, Decode misses after 140.
Prefetch with a cheaper guess is change `170`.

`--boost` (`220-decode-keepalive`, off by default) does two things:
- **Fan hint.** It runs `fanboost max` (`/usr/local/bin/fanboost`, sources
  and installer in `fanboost/`,
  on a background queue) from `ds4_gpu_begin_commands`, at most once a second, so
  the fans run at 100% while the GPU has work. The engine never touches
  fanboost's lease itself: how a request reaches the daemon is fanboost's. In
  request-shaped sessions this kept the machine out of Heavy: requests were
  4.7% faster. Engine open runs `fanboost check` first (`290`) and refuses to
  start, with the cause and `./fanboost/install.sh` on one line, when fanboost
  is missing or its daemon is down; a later failed `max` warns once. The
  engine reads only those commands' exit status. For the keep-alive alone,
  without fanboost, set `DS4_METAL_V41_DECODE_KEEPALIVE=1`.
- **GPU keep-alive.** It runs the TP keep-alive kernel on its own queue only
  while a decode token waits in `ds4_gpu_stream_expert_pread_pool_wait`, in
  200 us bursts. This measured +0.5% decode at thermal pressure Nominal and 0
  at Heavy. `DS4_METAL_V41_DECODE_KEEPALIVE=0|1` overrides the flag per
  token, and `_BURST_US` sets the burst.

The server's `--boost-on-max-effort` (`670`) runs the same check at open and
then switches boost per request: on while a job at effort level 100
(`ds4_think_mode_effort_level`) is generating, off when the last one ends
(`boost_jobs` in `generate_job`, `ds4_engine_set_boost`). It excludes
`--boost`.

`fanboost/` is a copy of the owner's `fanboost` repository: `fanboost.c`, the
`Makefile` and the launchd plist verbatim (their comments and messages stay
Italian), plus an English `README.md` and `install.sh` written here. When
fanboost changes, copy those three files again and update the README; never
copy its `.claude/` or agent notes.

Harness A/B runs never pass `--boost`: the fans of one run would cool the
next.

The same change measured and dropped a keep-alive for the whole decode token
and a CPU spinner; the figures are in `speed-bench/perf-record.md`, Decode
keep-alive after 210.

Since `70-decode-glue-fusions`, a decode token issues fewer, larger kernels
per layer, and its Engram rows are read on workers while the first layers
encode. The fusions are:
- experts selected in one dispatch;
- BF16 rounding inside the producing kernels;
- the HC block input in one dispatch;
- paired q_a/kv projections and norms, and q_b with RoPE;
- RoPE + quantize + store;
- attention staged with its gather;
- attention output and shared down expanded straight into the HC streams;
- the shared gate/up SwiGLU in one dispatch.

The token-major prefill tails use the same graph, so they speed up too.
These switches turn fusions off, and each one keeps the output bitwise
identical (`make test-deepseek41-decode-switch SWITCH=<env>`):
- `DS4_METAL_DISABLE_V41_ROUTER_ONE`;
- `DS4_METAL_DISABLE_V41_HC_BLOCK_INPUT`;
- `DS4_METAL_DISABLE_V41_ROPE_QUANTIZE` (since the `b3f5018` sync only the
  separate quantize kernel divides exactly, as upstream: the two can round an
  FP4 midpoint differently: `check_rope_quantize` in
  `tests/test_deepseek41_metal.c` allows exactly those elements, and the
  model-backed switch test passes; see `docs/upstream-prs.md`, `97e3276`);
- `DS4_METAL_DISABLE_GATHERED_KV_STAGE`;
- `DS4_METAL_DISABLE_V41_EXPAND_FUSION`;
- `DS4_METAL_DISABLE_V41_DECODE_PIPELINE_FAST_LOOKUP` (the allocation-free
  pipeline lookup of `130-m5-decode-submission`);
- `DS4_METAL_DISABLE_V41_READBACK_POLL` (the bounded status poll at the
  selected-id readback, `131-decode-readback-spin-wait`);
- `DS4_METAL_DISABLE_V41_READBACK_SPLIT` (the router committed alone, so the
  shared expert runs while the CPU reads the ids,
  `132-gpu-all-hit-continuation`);
- `DS4_METAL_DISABLE_V41_READBACK_MAILBOX` (the router batch publishes the ids
  to a shared box the CPU polls instead of the batch's status,
  `210-decode-router-mailbox`; it rides on the split, so the split switch
  turns it off too).
- `DS4_METAL_DISABLE_V41_ROUTER_BF16`, `_ENGRAM_E4M3`, `_INDEXER_E4M3`
  (decode reads exact narrow copies of the router, the Engram projection and
  the indexer q_b, upstream `7d9903b`/`55b1e75`, taken at the `b3f5018`
  sync) and `_NARROW_BLEND` (their 16-byte-load kernels);
- `DS4_METAL_DISABLE_V41_SCORE_ROWS4` (four indexer rows per SIMD group,
  upstream `345d7f4`; `make test-v41-indexer-score` checks it on 1M rows).
- `DS4_METAL_DISABLE_V41_DECODE_TOPK` (the decode top-512: prefix merges
  that keep only each pair's best 512, and a 512-wide sort of the radix
  winners, upstream `4ff3af6`, `690`; same ids, from about 2K tokens).
- `DS4_METAL_DISABLE_V41_LITERAL_SHAPES` (the q_a/kv pair and the output-B
  expand with V4.1's shapes compiled in, upstream `b66c926`, `700`) and
  `DS4_METAL_DISABLE_V41_SPLIT_REDUCE` (the Engram gate over 256 threads,
  upstream `e99dc21`); `check_literal_shapes` and `check_engram` compare them
  with the generic kernels bit for bit.
- `DS4_METAL_DISABLE_V41_DEFERRED_HC` (`720`, upstream `26335c7`'s attention
  half: the block input's collapse and norm run first, then its
  hyper-connection weights run in the query projection's dispatch, with the
  KV row's store; a steered layer keeps the separate path) and
  `DS4_METAL_DISABLE_V41_ROPE_TABLE` (upstream `f0b4f55`: one cos/sin table
  per token; the attention reduce writes its heads already rotated back, the
  index query is rotated and quantized in one dispatch). Upstream runs both
  only with the model resident. `test_deepseek41_metal --decode-overlap`
  compares the kernels.
- `DS4_METAL_DISABLE_V41_STREAM_PAIRS` (progressive dispatch of a decode
  miss, `920`, upstream `a804790`/`a6de644`: a missing expert's gate/up runs
  as soon as its two reads finish, on the pending-load buffers, and down runs
  early over the resident router prefix with each lane's sum carried in the
  MoE down scratch; decode 2048 +2.5%, 8192 +1.2%, perf-record "920").
  `make test-v41-ssd-pairs` compares every decode logit with it on and off
  on a cold 16 GiB cache and fails if the path did not run.

Above 32K tokens of context the decode indexer follows upstream (`690`): from
8192 index rows the FP4 keys are scored one key per thread
(`DS4_METAL_DISABLE_V41_INDEX_SCORE_WIDE`, same bits as rows4), from 16384 rows
the top-k is a radix select (`DS4_METAL_DISABLE_V41_TOPK_SELECT`; it orders
exactly tied scores by id, so it changes the output, as upstream's does), and
above 2048 blocks the index layers after layer 20 score only their 2048
candidate blocks (`DS4_METAL_DISABLE_V41_INDEX_CANDIDATES`, same ids).
`tests/test_deepseek41_metal.c` checks each against the path it replaces
(`--topk-select`, `--decode-topk`, `--index-score-wide`, `--index-candidates`).

The narrow copies are GPU memory on top of the model (0.48 GiB on the 1017
Q2), wired with `mlock` and taken out of the streaming cache target: with
`82GB` the dynamic cache is 74.40 GiB, not 74.88 (`narrow decode copies
reserved` on the loader's cache line). Left unreserved they pushed the
pageable static weights out of memory and prefill read them back from the
SSD (TTFT -13.5% at 3500 tokens; perf-record, Sync b3f5018). They also sit in
their own Metal residency set on the queue
(`DS4_METAL_DISABLE_V41_NARROW_RESIDENCY=1` turns it off). The A/B against `main`
measured the first decode token after a prefill sweep 60-90 ms slower with the
bundle; isolated probes traced none of it to the copies, the rows4 scorer or
the smaller cache (perf-record, First token after the b3f5018 sync).

`DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS=N` (`230`) sets the
expert cache's hotness decay interval; output bitwise identical. The default
is 96 since `810` (upstream `23d2654`, 16 before): decode 2048 +1.8%, decode
8192 +1.6%, append +1500 +3.0% on 1214 (perf-record, 810). Upstream's 1..8
seed weight of the same commit was measured and not taken (appends -0.6 to
-1.4%). On 1017, `230` measured 128 at decode 2048 +0.5%, decode 8192 -0.8%,
and the first token after an 8192 prefill 1290 -> 342 ms.

The alternative to streaming is not more RAM in one box but **two 128 GB Macs
with TP/RDMA** (`docs/DISTRIBUTED.md`), which holds about 81 GiB of main weights
per rank and drops `--ssd-streaming`. A 256 GB or larger machine can hold the
main weights resident; the Engram tables still stay on disk.

## What is NOT here (do not re-add)

- `ds4-agent` and agent-only code (`ds4_agent.c`, `ds4_web.c`, its tests/docs).
  Use `sf-ds4-1flash-server` with an external agent (see `docs/CLIENTS.md`).
- CUDA / ROCm / multi-GPU placement, Linux memory helpers, DGX/Strix docs. That
  includes CUDA tensor parallelism inside the Metal graph (`cuda_tp_*`), the
  layer packer (`ds4_layer_pack.*`, `tests/test_layer_pack.c`), `ds4_gpu_mgpu.h`,
  decode-island graph capture and the CUDA profiler hooks in the bench.
- GLM and Qwen code that V4.1 never reaches: the GLM-DSA session graph and its
  streaming budget, the GLM/Qwen image preprocessors, and the Metal kernels and
  pipelines only a GLM or Qwen graph dispatched.
- Every other model: shapes, kernels, tokenizer tables, tests, docs, download
  targets. In files that remain, every non-obvious cut or conflict resolution
  that discards upstream code has a marker at the exact site:
  `/* sf-ablate(<area>): <what was removed; why this child does not need it> */`.
  Whole-file deletions have no marker-only replacement file. Where we were
  unsure and kept code: `/* sf-keep: ... */`.
- Features the registry marks as absent for this model (see Identity).

## Rules that keep upstream merges alive

1. **Never rename `ds4_*` files or `ds4_`/`DS4_` identifiers.** Only the
   outside is renamed: binaries (`BIN` in the Makefile), default paths, help.
2. **`git config rerere.enabled true`** must be on (it is; check with
   `git config rerere.enabled`). Ablated regions conflict at every upstream
   sync and rerere replays the resolution.
3. **Delete, don't `#ifdef`.** This repo is smaller code, not the same code
   behind flags.
4. **Docs follow code**: a paragraph about something not in this repo is
   deleted, not adapted. Docs are in English.
5. **Never `git merge -X ours/theirs`.**
6. **Never commit or push without an explicit user request.** Editing, testing,
   staging, or reading a checklist is not permission.
7. Commit subjects: `ablate(<area>):`, `simplify(<area>):`, `sync: upstream <sha7>`,
   `fix(<area>):`, `perf(<area>):`, `sf:`. Tags `sync-<sha7>` on `main` after
   every landed sync.

## Child-specific values

All in one block of the `Makefile`, each read at exactly one place:

| Define | Value |
|---|---|
| `SF_DEFAULT_MODEL` | default for `-m` |
| `SF_DEFAULT_PORT` | `8002` |
| `SF_HOME` | `~/.sf/ds4-1flash` |
| `SF_LOCK_FILE` | `/tmp/sf-ds4-1flash.lock` |

`DS4_*` environment variables are upstream's and are **not renamed**. Set them
inline (`DS4_METAL_CB_TIMES=1 ./sf-ds4-1flash ...`), never `export`.

Each name the sources read has one line in `ds4_env.def`: category
(`operational`, `tuning`, `disable`, `enable`, `probe`, `test`), normal-use
state, and what it does. At engine open the CLI, server, bench and eval print
`ds4: env NAME=value is set (category): description` for every set variable
whose normal state is `unset`, and `... is set but this build never reads it`
for a `DS4_*` name not in the file; a clean terminal prints nothing
(`ds4_env.h`, included by `ds4.c`).
`make env-check`, the first step of `make test`, fails on a read name missing
from `ds4_env.def` and on a line nothing reads any more. A sync that brings a
new upstream switch stops there until the switch is classified.

## Speculative decoding: none

This child has no speculative decoding at all, and it is the only one of the
four where that is true. `--mtp`, `--mtp-model`, `--mtp-draft`, `--mtp-margin`,
`--mtp-timing`, `--mtp-exact-sampling`, `--dspark`, `--dspark-confidence` and
`--dspark-strict` do not exist in any frontend, and neither do the matching
`ds4_engine_options` fields.

Do not reintroduce them, and do not infer a mechanism from an identifier's
name: `glm_mtp` was the built-in-MTP switch every MTP model shared, not a GLM
thing, and it is gone here (engine fields `glm_mtp`/`glm_mtp_timing`/`dspark*`
and the support-kind enum were removed).

The DSpark draft/verify engine, the support-GGUF loader, the DSpark hidden-state
capture in the Metal graph and the speculative API
(`ds4_session_eval_speculative*`, `ds4_sessions_eval_batch_speculative_argmax`,
the TP spec cycles, the TP RDMA verify-block window and the session-level
capture/scheduler stubs) are gone. The server batches every pending decode as one
plain batch, `session_concurrency_bench` has no `--spec` mode, and a TP worker
refuses VERIFY and GLM_MTP frames, which only a drafting leader sends. What remains of the generic
`ds4_gpu_graph` (`s->graph`, `metal_graph_*`) is either shared with the V4.1
graph (stream/page-in helpers, `metal_graph_matmul_dense_quant_kslice`)
or reached only by the pipeline layer-slice entry
points, which are kept on purpose (see the Identity table).

## Names that lie: do not remove by name, verify by reachability

Upstream grew several models in one tree, so many identifiers carry the name of
the model they were written for, not of the code they now serve. What this
child has established:

| Name family | What it really is here | Evidence |
|---|---|---|
| `glm_graph_*` | **dead in this tree and removed** (the `ds4_glm_gpu_graph` session struct, its dense cache and its streaming budget), unlike in `sf-q3-8flash` where it is the shared Metal graph host. V4.1 uses `ds41_graph_alloc` | `ds4.c` `ds4_session_create`: the DEEPSEEK41 early-return precedes any glm_graph code |
| `glm_graph_env_value`, `glm_graph_host_memory_bytes`, `qwen4_prefill_chunk_tokens` | shared helpers wearing a foreign name, called from live V4.1 paths | a prefix sweep over `glm_graph_*`/`qwen4_*` breaks memory admission |
| `ds4_gpu_mgpu.h` | removed once the multi-GPU placement it served was gone. It used to be the only definer of `DS4_MAX_GPUS` and `struct ds4_gpu_tensor` for both builds: the Metal build now takes `DS4_MAX_GPUS` from `ds4_gpu.h`, and the CPU build forward-declares the opaque tensor type | deleting it first broke the CPU build on `ds4_gpu_tensor` |
| `ds4_gpu_args.c/.h` | the opposite trap: the name says CUDA, `nm` says two pure-C string functions. Removed because the `--gpu*` flags went, not because it was CUDA code | `nm -u` resolved no CUDA symbol |
| `metal_graph_cuda_*`, `engine_cuda_tp_*` | **dead, and removed.** Earlier notes called them live because they had live call sites, which was the wrong test: on Apple each returned a constant (`#if defined(__APPLE__) return false`) or read a `cuda_tp_*` field that nothing assigns. The branches they guarded never ran. A call site is not proof of liveness; read what the callee returns | the fold removed ~3k lines and parity stayed token-identical |
| `*_by_tier[]` graph arrays | the per-device slot of every graph tensor. With one Metal device only slot 0 is used, but they are reached through `name##_by_tier` accessor macros and are kept: collapsing them would touch hundreds of upstream lines | a field-name search does not see macro-pasted names |
| `pro_q4_*` (`ds4.c`, `ds4_metal.m`) | named after V4 PRO, but the shape gate `n_total_expert == 384 && n_expert == 6` is exactly V4.1's: env-gated Q4 expert-table paths for a V4.1 Q4 GGUF | `DS4_SHAPE_FLASH41` has `.n_expert = 384`, `.n_expert_used = 6` |
| `DS4_GLM_LOGIT_DUMP`, `glm_debug_dump_prefill_logits` | a model-agnostic dump of the post-prefill logits | it writes `s->logits`, which every model fills |
| `metal/deepseek4_vision.metal`, `metal/glm53_bf16.metal`, `metal/glm53_vision.metal` | required by the V4.1 vision encoder; only the kernels it dispatches remain (`glm53_mul_mv/mm_bf16_f32`, `glm53_vision_add_bias`, `_rms_bf16`, `_bias_residual`; attention is `deepseek4_vision_flash_attn`) | deleting them breaks vision, not GLM |
| `glm53_vision_dispatch_*`, `ds4_gpu_glm53_matmul_bf16` (in `ds4_metal.m`) | helpers of `ds4_gpu_deepseek4_vision_encode` | its only callers; `nm` keeps them |
| `ds4_gpu_glm_indexer_score_one_tensor` | the V4.1 indexer scorer without the wide path (rows4 or one row); the graph calls `ds4_gpu_dsv41_indexer_score_one_tensor`, which adds the wide scorer from 8192 rows, as upstream splits them | called from `tests/test_v41_indexer_score.c`, which checks rows4 on 1M rows |
| `append_glm_tag_body_text` (`ds4_server.c`, under `DS4_SERVER_TEST`) | test fixture that exercises the live `ds4_tool_text_unescape` and stream-safe length helpers | only the server unit tests call it |
| `sample_build_probabilities` (under `DS4_NO_GPU`) | CPU and test-hook sampling; the Metal build samples elsewhere | removing it breaks `make cpu` and the sampling tests |
| `tests/vision-fixtures/glm53/` | plain PNG/JPEG test data read by four kept tests | see that directory's README |
| `tests/test-vectors/flash-0731/` | a **prompt index** for `--metal-tensor-equivalence` and `--streaming-decode-prefill-correctness`, which compare two compute paths on *this* model. The expected logprobs inside `official.vec` are DeepSeek V4 Flash's and are never read by those tests | restored verbatim from upstream after deleting the tree broke both tests with `fp != NULL` |

Two oracles that the compiler cannot give you:

- `-Wunused-function` is a front-end diagnostic. A call inside a branch the
  optimiser folds away still counts as a reference, so a guard has to be
  removed as **text** before anything downstream falls out. And only `ds4.o`
  reports: `ds4_cpu.o` and `ds4_cpu_test_hooks.o` compile the same source with
  `-Wno-unused-function`, so they are verifiers, not oracles.
- `ds4_metal.m` separates models by function **name**, not by any family test,
  and its functions are exported. There the linker is the oracle: `nm -g` on
  `ds4_metal.o` against `nm -u` on every other object, with references internal
  to the same object closed over first.
- Three kinds of dead code no diagnostic reports. A static function marked
  `DS4_MAYBE_UNUSED` (strip the attribute in a scratch copy and let the loop
  run). A struct field or a type nothing reads, since assignments and
  declarations still count as uses. A stub that only `(void)`s its arguments and
  returns a constant, which keeps every caller "live". Shaders have the same
  problem one level down: a pipeline that is created at init and freed at
  cleanup but never dispatched keeps its kernel alive.

The Metal library is assembled at **runtime** by concatenating `metal/*.metal`
from a hard-coded table in `ds4_metal.m`. A deleted kernel file must lose its
row there or startup fails with "Metal source not found", and no build step
catches it. `make test-mxfp4-metal` compiles the library and dispatches, so it
is the runtime oracle for that table.

## Models, build, test, verify

Models live once in the shared Hugging Face cache, not in this repo.
`download.sh <component>` calls `hf download` for this child's fixed Hub repo
and filename, then creates/updates a component symlink in `gguf/`. For the
main model it also updates the root default-model symlink to that component.
The cache location is `$HUGGINGFACE_HUB_CACHE`, else `$HF_HOME/hub`, else
`~/.cache/huggingface/hub`. Never use `curl`/`wget` or copy a GGUF into this
repo. `hf download` handles cache reuse, resume and verification.

```sh
make                 # the four binaries
make test            # model-less tests: seconds, run after every change
make help            # remaining targets (model-backed tests follow gguf/ symlinks)
./download.sh        # lists components; ./download.sh <component> fetches/symlinks one
```

A runtime switch that claims identical output is checked with
`make test-deepseek41-decode-switch SWITCH=<env>`. It decodes 65 tokens with
and without the switch and compares logits, Engram history and KV state
bitwise.

Model-backed checks before a PR: the kernel tests of this model, `ds4_test`,
the exact speculative mechanism in Identity (DSpark, MTP, or none),
`./sf-ds4-1flash-eval`, and the **parity oracle** run from the StarForge orchestrator
(`tools/parity-check.sh sf-ds4-1flash`): upstream at our merge-base vs this repo,
same GGUF(s), same prompts (`tests/parity_prompts.txt`), greedy,
token-identical output, speed within ±2%.

## Removing code (ablation)

> Remove what is unreachable for this model on Metal, by reasoning. Small
> batches, `make test` after each. If a doubt is high and no test resolves it,
> leave the code with an `sf-keep` marker.

Order of tools: (1) the compiler — with the shape frozen, `-Wunused-function`
lists dead functions; (2) `make test`; (3) model-backed tests; (4) parity
oracle. Do not ablate in a first pass: the CPU forward code in `ds4.c`;
kernels shared with removed models (only clearly-tagged kernels go).

A constant fold inside a mixed `&&`/`||` expression must keep the original
grouping. The deep prune replaced the CUDA-only `shared_queued` in
`ds41_moe_partial` with `false` in place and lost the parentheses:
`shared_here && !shared_queued && (gate || up || ...)` became
`(shared_here && !false && gate) || up || ...`. One box was unaffected, but
the TP rank that does not own the shared expert ran four wasted kernels per
layer, and no test reaches that path. Check each fold site with a diff
against upstream at the site, not by reading the child alone; fixed in
`15-shared-expert-guard`.

## Serving (sfctl)

`sfctl/` runs this model as an on-demand launchd service from a serve worktree,
`~/.sf/ds4-1flash/serve`, detached at local `main`. A request to "sync sfctl" or
"sync serve" means the "Syncing serve" procedure in `sfctl/README.md`, run only
after the change is merged into `main`; never update serve from a work branch
and never edit it. `install` and `uninstall` change the machine: ask the owner
first. `sfctl/sfctl`, `sfctl/README.md` and `tests/test_sfctl.sh` are the same
files in every child that has them; only `sfctl/sf-ds4-1flash.conf` is this
model's. `sfctl/` stays generic: no user name or machine path in it
(`tests/test_sfctl.sh` checks).

## Syncing with upstream

Done from the orchestrator (`SYNC.md` there), summarized:

```sh
git fetch upstream
git checkout -b sync/<sha7> main && git merge upstream/main
# modify/delete where we deleted → keep deleted (git rm)
# content conflicts → rerere first, then by hand; dropped code in a live file → sf-ablate marker
make test  →  model-backed tests  →  parity oracle
# commit/push/PR/main/tag only after the user explicitly asks
```

If upstream renamed or split a `ds4_*` file: stop and ask a human.

## When to stop and ask

- A conflict in `ds4.c` / `ds4_metal.m` on code not clearly tagged for a removed model.
- `make test` green but parity oracle red.
- You are about to remove steering, TP/RDMA, the CPU path, or anything in the Identity table.
