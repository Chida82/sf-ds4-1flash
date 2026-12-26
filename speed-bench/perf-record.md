# Performance record

> **Hardware.** Every performance number in this repository was measured on
> one machine: an Apple **M5 Max with 128 GB** of unified memory, with the
> DeepSeek V4.1 Flash Q2 GGUF streamed from its internal SSD. Other Macs will
> give different absolute numbers.

Where the performance work on this child started, and where it has got to.
Each row is one `speed-bench/ab_bench.py` run, pasted from the `record row:`
line of its summary. A cell reads `B median (gain)`: the candidate's absolute
median under SSD streaming with the fixed 75 GiB expert cache, and its gain
against the segment's start commit, measured in the same session; positive is
faster for every metric (tokens/s up, seconds down). The gain is the figure to
read; the absolute numbers depend on the page cache, the room and the
machine's power mode.

## Rejected ideas

Measured on this machine and dropped. Read this before proposing one of them
again: a retry needs a reason the measurement below does not cover. The full
figures are in the named section.

| Idea | Why it does not help here | Section |
|---|---|---|
| A fixed share of the prefill experts read through the file cache (`990`, 8/14/20 GiB) | First 2048 prompt of a process +6.7 to +8.1%, but in a server that stays up prefill -1% and decode -1.5 to -2.7%: the decode cache already supplies half of each layer, and the share takes the file cache from decode misses. | 990 |
| Grouping 64-255-row appends into one selective pass (upstream `977ed6d`/`95dcfa3`, change `840` S2 on warm sessions) | Bitwise, but slower at every size: +64 -27%, +128 -15.8%, +150 -7.5%, +192 -5.9%, and the first token about 100 ms later. With the 82GB cache warm a token costs about 28 ms, less than a pass. Kept for first prompts only (+17-20%). | 840 short prompts and selective delivery |
| Selective delivery for one-tile sweeps above 1024 rows (`DS4_METAL_V41_SELECTIVE_SWEEP_MAX=2048`) | append +1500 -3.5% (-3.8 .. -3.3), bitwise: that many rows select enough experts that reading them after the router loses to reading the whole layer during the previous one. | 840 short prompts and selective delivery |
| Seed priority 1..8 after a prefill sweep (upstream `23d2654`'s seed half, change `810` S2) | On top of the 96-token decay: bitwise, decode +0.8/+0.5% (CIs crossing zero), appends -1.4% (+300, CI -1.9 .. -1.1), -0.6% (+1500) and -1.0% (+512 at 1024). The 1..32 rank priority stays. | 810 expert cache decay and seed weight |
| Attention committed on its own before the router batch in streamed Q2 decode (upstream `7ee4189`, change `820`) | Bitwise, decode neutral (2048 -0.1%, 8192 +0.1%, CIs within +-0.2%, 14 pairs) and the first token at 2048 3.3% slower (CI -5.8 .. -1.6). The router batch here already commits on its own (`132`/`210`), so a third commit per layer only adds CPU work. | 820 attention submitted before the router |
| GPU route forecast with read-ahead hints in decode (upstream `a646358`, `da02932`, `cabeccf`, change `830`) | Upstream's own build loses with it on 1214: decode with `DS4_METAL_V41_SSD_LOOKAHEAD=1` against `=0`, 4 A B B A pairs, median ratio 0.980 at 2048 and 0.976 at 8192, against a port gate of 1.02. This child's decode is 22-35% faster than upstream's already (`800`). | 830 decode read-ahead |
| Decode Q8 matvecs: rows per threadgroup (NR0 1/2/4), output exact | The gap to the vocabulary head's 605 GB/s comes from NSG and dispatch size. Changing NSG changes the summation order. The best row mix predicted 0.16 ms per token and measured decode 2048 -0.57% (CI below zero). | Decode kernels after 70 |
| Long decode index rows scored from bf16 keys (upstream `64ceeea`, change `740`) | Bitwise and ported, but neutral: after 40000 / 72000 tokens the steady decode stayed within 0.3% of `690`'s over clean A B B A pairs, while the copy costs 256 bytes per index key. The scorer is not on the critical path at these lengths. | 690 long-context index |
| Untracked model views and narrow copies (upstream `890898c`/`9fe88cd`, change `710`) | Bitwise and decode-neutral (ABBA, 32 pairs: +0.3% / -0.1%). With a fixed start state (`purge`, then every static tensor read; 3 rounds, each change switched on one binary) the prefill to 2048 and the +300 append were unchanged, and the +2952 medium-sweep append took 1% longer: 7.55-7.64 s tracked, 7.59-7.72 s untracked. No gain to pay for it. | Sync b3f5018 |
| Faster decode indexer scorer (#1061 rewrite) | 0.18 ms per token at 2K and 0.45 ms at 8K, under the harness resolution. It matters only past 32K. | Decode kernels after 70 |
| Faster routed-expert kernels for 2048-row prefill sweeps (prompts up to about 5K) | The sweep waits on SSD reads: about 250-330 ms per layer against about 100 ms of GPU. Any kernel gain becomes read wait. | Prefill routed experts after 80 |
| Expert-local / Morton threadgroup order in `kernel_mul_mm_id_mpp_packed` | The routed share is 3-5% slower at every chunk shape (CI below zero). The default order already reuses well. | Prefill routed experts after 80 |
| Cooperative-tensor (register) weight inputs for the packed MPP kernel | Exact, but it needs four per-simdgroup ops: the routed share is 2.3-3x slower and ttft 7500 -26%. | Prefill routed experts after 80 |
| Paired gate/up MPP with a fused SwiGLU epilogue | Ceiling about 0.2 s of ttft 10000 and nothing at 2048-row sweeps. Register headroom cannot be shown with the installed tools. | Prefill routed experts after 80 |
| Live-entry index for expert-cache victim scans (#621 `61e35e2`) | A scan of 15360 entries costs 0.05 ms, at most 0.7% of a short-answer token and 0.1% of a long one; the upstream index is 722 lines. | Expert cache after 100 |
| Global LRU instead of decayed hotness for expert-cache victims | Never fewer misses (decode +0.6%, append +0.2%, long answer equal). The avoidable misses come from seeds and decode replacing each other, which only route foresight could prevent. | Expert cache after 100 |
| Faster Engram conversion (lookup table, NEON) | Conversion costs under 1 us of a row whose read costs 0.66 ms; a few ms per sweep. | Engram reads after 110 |
| Engram cross-partition dedup or a raw-row cache | Duplicates are 4-8% of rows and already read once per partition; the sweep waits 0.2-0.8 s on Engram in total. | Engram reads after 110 |
| More Engram readers (32 or 64 instead of 16) | Exposed wait 0.37-0.40 s against 0.43 s on `cold-2500`, inside noise: the drive is shared with expert reads at full rate. | Engram reads after 110 |
| Expert pass pre-committed behind a CPU-signalled shared event | The GPU restarts 102-105 us after the signal, like after a commit; the encode it would save is about 8 us per layer. | Expert pass submission after 131 |
| Routed pass committed ahead of the selected ids, ungated (`680`: GPU-side ids and address table, CPU only on miss layers) | Closed at its gate: since `210` the CPU commits the routed batch about 25 us before the shared batch drains and the GPU starts it 2.3 us (p50) after, so all-hit layers have no restart to remove (gaps under 10 us are 0.3% of decode). Decode idle is in miss loads (9.4%) and the token boundary (about 2%). | Expert pass ahead of the ids after 675 |
| GPU kernel spin-waiting on a CPU store (or the CPU on a GPU store) in shared memory | Neither side sees the other's store while the kernel runs; the CPU sees a GPU store about 20 us after the end of its command buffer, not of its kernel (`210` gate). | Expert pass submission after 131; Selected-id mailbox after 200 |
| Starting a decode expert's compute before all its bytes arrive (first bytes from one drive, last from the other) | One expert's decode compute is about 29 us (gate/up 18, down 11); each extra GPU restart costs about 100 us. | Decode misses after 140 |
| Minimal decode route-prediction prefetch (CPU guess from the layer before, 1 read per layer, layers 20-39) | Catches 0.48 misses per token, but decode 2048 -2.1% and 8192 -1.7% (CIs below zero): the guess (85 us per layer, 7.9 MB of router weights) and the wasted reads cost more than the hidden reads. | Decode misses after 140 |
| Reading part of each decode miss from the external TB5 copy (family split, up from the copy) | decode 8192 -1.7% (CI below zero): a single miss is latency-bound, and the copy's floor of about 0.6-0.7 ms for 2-3 MiB is slower than the internal drive's whole expert. On APFS (`250`) the copy delivers up in 0.634 ms and a probe takes 30% off a miss read against a 0.971 ms internal-only baseline (the `145` baseline included page-cache hits): `260` retested it: up from the copy with its advice on the copy, in pieces or whole, on ExFAT and APFS, decode +0.2..+0.3% with CIs across zero; the engine's advice cost grows as the read shrinks. | Decode misses after 140; Decode misses split across drives after 250 |
| Decode misses in `PREAD_SPLIT` pieces (`260` S1a: the early-load path splits each family in 4) | decode 2048 -0.2%, 8192 -0.7% (CIs across zero): the read shrinks 4% and preparation grows as much. | Decode misses split across drives after 250 |
| Engram rows from a copy on the external drive (`150`) | With the `140` copy admitted the sweeps wait 0.00-0.03 s on Engram, 0.37 s at 10000; checking both tables (188.83 GiB) costs about 30 s per engine open. | Engram placement after 145 |
| Decode route-prediction prefetch with a cheap guess (`170`: int8 router copy, one background core) | The guess alone costs decode 0.7% (CI below zero), more than a third of what the sustainable policy hides; the policy that would pay needs about 8 GB/s of wasted reads. | Route guess cost after 160 |
| Re-warming the decode statics with `WILLNEED` at the end of a sweep (`200` S1) | On one drive the reload costs drive time wherever it is issued: synchronous, it moved the first token's wait into the sweep (ttft 10000 -8.8%, append +1500 -8.3%, CIs below zero); asynchronous, the 1.5-1.7 s of reads outlast the last layer and the first token still waits. The eviction came from unaligned uncached reads, which `268` removes at the source. | Static weights after a sweep; Uncached reads from a page boundary |
| Dual-drive prefill in upstream ds4 through its mmap path (`190` approach A: up warmed from the copy, GPU binds up from the copy's mapping) | Bitwise identical and the page-in waits vanish, but the routed `up` stage runs about 2x slower from the copy's mapping (cause not traced) and prefill loses 13-38% against original ds4. | Dual-drive port to upstream ds4 |
| GPU keep-alive for the whole decode token (`220` S1: the TP keep-alive kernel, one threadgroup, 1 ms bursts back to back on its own queue) | During decode the GPU is already at its top clock and 100% active at Nominal, and at the same clock and watts as without it at Heavy: decode -1.6% at Nominal and -2.0%/-1.8% at Heavy (CIs below zero). The kernel only takes ALU time from the decode. Argodrive found the same for its continuous mode; its gain came from a keep-alive only while the CPU waits on reads. | Decode keep-alive after 210 |
| CPU keep-alive during decode (`220` S2: one user-interactive thread spinning with `yield` for the whole token) | The decode thread already spins on the Super cluster at its top clock; the spinner lands there too and takes package power from the GPU: decode -0.4% at Nominal, -1.7%/-2.6% at Heavy (CIs below zero) with GPU 15.5 W against 16.5 W at the same clock. Argodrive's gain came from a cluster that was not at its top. | Decode keep-alive after 210 |
| Lending the prefill reserve to the expert cache between sweeps (`230` S1: one slab of 767 slots allocated after a sweep, released before the next) | decode +0.6%/+2.3% (CIs touching zero), but the first token after an 8192 prefill went 753 -> 1208 ms (CI below zero): the 200 ms allocation sits at the end of the sweep, and the shrink drops 767 entries per sweep. A retry needs the allocation off the critical path and a slab that survives sweeps. `860` retried it as upstream `bc6d1c6` does (slabs allocated lazily during decode, returned at the next sweep): decode +4.4%/+2.5% (CIs crossing zero, decode hit rate 0.903 -> 0.905), first token after a sweep 12-34% slower (CIs below zero). | Expert cache growth after 225; 860 prefill reserve lent to decode |
| Decode miss reads through an uncached descriptor (`240`, `F_NOCACHE` on a second fd for the pread pool) | Closed at its gate on `225`'s evidence, not run: the file cache serves 20-28% of today's decode miss reads at about half the drive's time, so the estimate is decode about -0.8% and appends worse. The memory it returns pays only if it becomes cache slots, and `230` S1, the lever that would take it, was dropped. A retry needs that consumer first. | Memory levers |
| Reading `DS4_*` switches once per process (`280` S1: `getenv` redirected to a snapshot of the `DS4_*` entries) | The `130` profile had `getenv` at 0.5% of decode on the main thread, but two pooled invocations against `main` measured decode 2048 +0.13% (CI across zero) and decode 8192 -0.29% (CI below zero). The lookups are not on the path that sets the token rate. | DS4_* switches classified and reported |
| Judging a kernel from back-to-back single timeline runs | Thermal drift is larger than the effect: the same baseline read 29 and 39 ms per dispatch. Use the harness's sections mode. | Prefill routed experts after 80 |
| DSpark speculative decoding (#1073) under streaming, single session | One verify row costs about 0.6 of a decode token bitwise (attention +0.33, MoE +0.30 ms a layer): the rows of one user share few experts. Main projects to about 0.85x on code; an exact batched attention to 0.96x at best. | DSpark verify cost under streaming |
| N-gram prompt lookup (#1167) under streaming | The verify row costs as in DSpark: on main 0.78-0.98x with #1167s rule, 1.21x only on whole-file rewrites, about 1x on edit blocks, prose and reasoning even with long matches. | Prompt lookup under streaming |
| Approximate decoder prefill (`530`, DeepInfer's YOCO truncation: layers 21-39 on the last 128 rows of a sweep), opt-in, output not identical | A layer's expert read was paid whatever the row count, since delivery was whole layers (the `840` count: 64 rows select 21-27% of a layer's experts and 512 rows about half, so selective delivery could lift this): ceiling 0 on `cold-2500` and `cold-5000`, about 3% of ttft on `cold-10000`. Re-evaluate without SSD streaming, where the read-free ceiling is 9-23%. | Approximate decoder prefill ceiling |

## Situation 0 (2026-09-27, `main` at `a60b8ee`)

Three readings taken before any measurement, on the M5 Max 128 GB with the
Q2 GGUF on the internal SSD, nothing else resident.

**Parity.** `SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh
sf-ds4-1flash` with the loader's auto budget (76.62 GiB total, 69.50 GiB
dynamic, 7498 slots): `PARITY OK (10 prompts)`, token-identical on all ten.
The CLI's generation figure read 8.9-15.4 tokens/s on the child against
7.4-13.8 upstream: the child runs second and finds the page cache warm, so
its edge (up to +28%) is order, not code.

**Speed against upstream at the merge-base** (`tools/speed-compare.sh` with
`SF_SPEED_FLAGS="--ssd-streaming --ssd-streaming-cache-experts 82GB"`, the
child first, 180 s of cooldown, upstream `0aaea5a` second; informational):

| ctx | new tokens | prefill up | prefill child | steady decode up | steady decode child |
|---|---|---|---|---|---|
| 2048 | 2048 | 122.3 t/s | 137.4 (+12.3%) | 15.09 t/s | 17.74 (+17.6%) |
| 4096 | +2048 | 114.9 | 120.4 (+4.8%) | 17.38 | 17.95 (+3.3%) |
| 8192 | +4096 | 206.6 | 208.9 (+1.1%) | 17.50 | 17.80 (+1.7%) |
| 16384 | +8192 | 360.3 | 361.1 (+0.2%) | 16.92 | 17.40 (+2.8%) |
| 32768 | +16384 | 492.5 | 515.6 (+4.7%) | 17.01 | 16.80 (-1.2%) |

The child is never slower than upstream by more than 2%; the first frontier
of each process is the noisiest. The cache flag `82GB` gives, on this
machine, `74.88 GiB dynamic cache (8078 experts, 9.49 MiB each)`: inside the
harness's 74.5-75.5 GiB window, above the 7680-slot threshold that keeps
appends under 1024 tokens token-major. Sweep times read from the child's
rows: 14.9 s for 2048 rows, 17.0 s for a +2048 chunk, 19.6 s for 4096 rows,
22.7 s for 8192 rows, 31.8 s for +16384 (two 8192-row sweeps).

**The 6, 13.39 and 17 tokens/s figures.** Every figure below is the child
at `82GB` (74.88 GiB dynamic cache) and ctx 32768, greedy, `--nothink`;
"cold" adds `--ssd-streaming-cold` (no popularity preload; the OS page cache
stays warm across runs either way). The CLI's `generation` divides every
generated token, the first included, by the time from the end of prefill; the
bench's `gen_steady_tps` excludes the first token.

| Figure | Where it comes from | Prompt | Generated | Conditions |
|---|---|---|---|---|
| 5.4-6.0 t/s | CLI `prefill:` of a 20-token prompt (token-major, fresh process, the cache holds only the preload) | 20 | - | warm 5.38, 5.91; cold 5.75, 5.97 |
| 11.6-12.7 t/s | CLI `generation:` after a 20-token prompt | 20 | 128 / ~170 (EOS) | warm 11.60, 12.63; cold 12.07, 12.68 |
| 15.6-16.8 t/s | CLI `generation:` after a 2783-token prompt (a 2048-row sweep plus 735 token-major) | 2783 | 128 / ~280 (EOS) | warm 15.56, 16.70; cold 15.59, 16.75; prefill 47-49 t/s = 57-59 s |
| 16.8-18.0 t/s | bench `gen_steady_tps` at 2048-32768 of context, 128 tokens | 2048+ | 128 | speed-compare table above |
| 12.8-14.0 t/s | bench `gen_tps`, the same runs with the first token included | 2048+ | 128 | first token after a sweep 2.1-2.4 s |
| 12.62 -> 13.39 | upstream `077a257`, "warm M5 Max SSD decode" | ? | ? | a CLI-style figure: it sits between the 20-token and the 2783-token rows |
| about 6 t/s | `AGENTS.md` at bootstrap | ? | ? | not reproduced under any condition above; the nearest number is the CLI's prefill rate of a short prompt, printed first on the same line as `generation:` |

Two shapes matter more than the figures. The first decode token after a
layer sweep costs 1.4-2.4 s (`gen_first_ms` 2126-2436 ms in the sweep, 1404
ms after the +1500 chunk of `append`), against 58-81 ms after a token-major
tail: a sweep leaves the decode path with a cold first layer. And a
token-major tail runs at the decode rate: `append +300` prefilled at 17.4
tokens/s, so a 452-token tail costs 27 s of the 42.9 s time to first token at
2500, and a 904-token tail 53 s of the 70.9 s at 5000, while one more sweep
would cost 15-17 s. `60-prefill-sweeps` reads this.

**Baseline decomposition** (2026-09-27, one probe run per shape with
`DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY`, `_LAYER_STATS`,
`DS4_METAL_GPU_BUSY_PROFILE`, `DS4_METAL_V41_STAGE_PROFILE` and
`DS4_METAL_CB_TIMES`; walls from the harness's A/A runs where the probes
perturbed them). The expert-path times are the streaming timing summary's
per-frontier deltas divided by the frontier's tokens; the stage times are the
V4.1 stage profile's host-timed sums over the 40 layers; "outside stages" is
the chunk's wall minus that sum.

| Shape | Wall | Where the time goes |
|---|---|---|
| decode token at 8K (hit rate 0.932, 16 misses of 240 lookups) | 56 ms (17.7 t/s) | expert path 44 ms = 78%: `sync` 38.0 (the GPU finishing the layer up to the router before the selected ids are read back; not the loads, see Read path below), bind 4.3, readahead 1.8, buffer prepare 0.2; the rest 12 ms is attention, Engram rows and host work. GPU busy 62% of the frontier (sweep included) |
| decode token at 2K (hit rate 0.868, 32 misses) | 58 ms (17.3 t/s) | the same path with twice the misses; the probe run itself read 5.1 t/s because `DS4_METAL_CB_TIMES` waits on every command buffer, so its split is not reported: never combine that probe with a timing |
| token-major prefill tail (904 tokens of `cold-5000`, hit rate 0.948) | 58 ms per token | expert path 43 ms = 74%: sync 35.1, bind 4.3, buffer prepare 2.2, readahead 1.8. A tail runs at the decode rate |
| first tokens after a wide sweep (16 tokens of `cold-10000`) | first 2.2 s, then 87 ms | per-layer hit rate 0.33-0.54 (mean 0.51): a wide sweep leaves the decode cache half cold, and the first token pays sync 131 ms and buffer prepare 109 ms per layer sweep-equivalent. After a token-major tail the first token costs 60-85 ms |
| 2048-row sweep from empty | 14.9-17.9 s | stages 9.1-10.2 s: shared/routed FFN 4.0-4.8, attention core/index 2.1-2.2, attention projections 1.0-1.3, HC/Engram 1.1-1.2, attention output 0.4-0.5, norms 0.3; outside stages 6-8 s (layer page-in and prepare between layers). GPU busy 45% of the `cold-2500` frontier |
| 6144-row wide sweep (`decode`'s +6144) | 26.9 s | three 2048-row tiles of 11.8, 5.3 and 5.7 s of stages (the first tile carries the Engram and projection costs, the later ones about 5 s: routed FFN 2, attention core 2); outside stages 4 s |
| 8192-row wide sweep plus 1808 chunk (`cold-10000`) | 41.4 s | two 4096-row tiles of 6.1 and 5.0 s of stages, the decoder suffix's per-layer shrinking tiles about 4 s, the 1808 chunk 10.3 s (routed FFN 5.0, attention core 2.0, Engram 1.3); GPU busy 45% |

Per-layer hit rate at 8K: 0.897 (layer 39) to 0.957, the last layers lowest;
at 2K: 0.824 (layer 0) to 0.886, the first layers lowest. Reads are page
cache warm: a miss's `pread` averages 0.54-0.68 ms for 9.49 MiB.

What the start gates read (corrected by `40`'s Read path below): the 38 ms of
`sync` per decode token are GPU work, the domain of `70-decode-glue-fusions`
and of the per-layer readback round trip; the missing experts' reads and
buffer preparation are about 4 ms of a token, the most `40` and
`50-ssd-miss-overlap` can recover; `60-prefill-sweeps` the 6-8 s outside the
stages of a sweep, the tail policy (a 904-token tail costs 53 s against 20 s
for one more sweep) and the half-cold cache a wide sweep leaves behind.

**Routing trace.** `cold-5000` with 2000 generated tokens and
`DS4_MOE_RECORD_SELECTED_IDS`: 116160 routed calls = 2904 tokens (the 904
token-major plus the 2000 decoded) over 40 MoE layers, 696960 lookups,
11088 distinct (layer, expert) pairs against 8078 slots. Replayed from an
empty cache by `speed-bench/expert_cache_sim.py`: LRU 12869 misses, Belady
11088 (every distinct pair once: with foresight the working set fits), the
run itself 15386 (hit rate 0.978). The current policy misses 20% more than
LRU and 39% more than the optimum: 1.5 misses per token out of 5.3. A miss
costs about 1 ms of host time (pread 0.5, buffer preparation 0.5; `sync` does
not grow with misses, see Read path), so a perfect policy is worth about
1.5 ms of a 52 ms token, 3% of decode, and an LRU about 2%. Not opened as
a change by this one: it is a candidate (`45-expert-cache-policy`, small,
bitwise by construction) to weigh after `50-ssd-miss-overlap` has changed
what a miss costs.

## Read path (2026-09-29, `40-ssd-expert-reads` S0)

`main` at `5410123` plus #570's pool counters, bench runs with
`DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY=1 --cache-stats`, same streaming
configuration as the harness. Decode figures are the difference between a
256-token and a 16-token run at the same frontier, so the prefill, its seed
misses and the first token drop out.

| Shape | Per token | Where the time goes |
|---|---|---|
| decode at 2K (240 tokens, 4.4 misses per token, hit rate 0.982) | 51.8 ms (19.3 t/s) | `sync` 38.9 ms; pread 2.1 ms (4.0 dispatches of 0.51 ms, 41 MiB); buffer preparation 2.0 ms; the rest about 9 ms of encoding and bind |
| decode at 8K (256 tokens with the first, 2.4 misses per token) | 48.9 ms (20.5 t/s steady) | `sync` about 39 ms once the first token's 2 s is taken out; pread 1.9 ms (4.2 dispatches of 0.46 ms) |
| token-major tail of `cold-5000` (904 tokens plus 16 decoded, 4.2 misses per token) | about 50 ms | `sync` 42.8 ms; pread 2.2 ms; buffer preparation 2.0 ms |

The pool runs at `qd_avg` 2.2-2.4 with 3.3 tasks per dispatch and
`workers_avg` 3.3, so the 9-thread limit never binds in decode; it moves
19-24 GB/s (`pool_gbps`) and 9-10 GB/s per task, page cache included.

After `40` (`main` at `b044217`: split 4, 18 threads, slab residency; same
method, `50-ssd-miss-overlap` S0):

| Shape | Per token | Where the time goes |
|---|---|---|
| decode at 2K (240 tokens, 4.4 misses per token) | 45.6 ms (21.9 t/s) | `sync` 36.3 ms; pread 2.2 ms (4.0 dispatches of 0.55 ms); buffer preparation 1.6 ms |
| decode at 8K (256 tokens with the first) | 47.1 ms (21.2 t/s steady) | `sync` 41.2 ms with the first token; pread 2.1 ms; buffer preparation 2.5 ms |
| token-major tail of `cold-5000` (4.2 misses per step) | about 45 ms | `sync` 38.5 ms; pread 2.3 ms; buffer preparation 1.9 ms |

The split raised the pool's `qd_avg` from 2.2 to 6.8 (12.8 tasks, 12.4
workers per dispatch) without shortening a dispatch (0.51 -> 0.55 ms): the
pool moves about 20 GB/s either way, the rate of copying from the page cache.
The token got shorter by the residency set, not by the reads. `50`'s S2 gate
(`0.46 x pread >= 2 x 1.5% of the token`): 1.03 ms against 1.37 ms, closed.

`sync` is the wait at the per-layer selected-id readback
(`ds4_gpu_routed_moe_one_tensor`: `end_commands` or the shared-event wait,
then `tensor_read` of the ids), timed before any load starts. It is the GPU
finishing the layer's queued work up to the router, and it does not grow
with misses: 38.9 ms at 4.4 misses per token, about 39 ms at 2.4. Situation
0 had called it the wait for the missing experts' loads; the loads are the
pread and buffer preparation after it, about 4 ms a token (8%). That bounds
what read-path tuning can recover in decode and in token-major tails.

## Decode kernels after 70 (2026-10-03, `80-m5-decode-kernels` S0)

`main` at `6da9533`, harness streaming flags. Kernel times come from
`DS4_METAL_ENCODER_TIMELINE` (one compute pass per dispatch group, so each
duration is an upper bound), 64 decoded tokens per frontier; the waits and
reads from an uninstrumented `DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY=1`
run, 256 tokens minus 16. Every figure is per token.

| | 2048 | 8192 | 32768 (diagnostic) |
|---|---|---|---|
| uninstrumented decode | 40.9 ms (24.5 t/s) | 41.5 ms (24.1 t/s) | 48.4 ms (20.7 t/s, instrumented run) |
| GPU busy, sum of passes | 32.9 ms | 35.5 ms | 35.5 ms |
| q_b + RoPE, 1280 -> 32768 (`bf16_rope`) | 3.61 ms, 494 GB/s | 3.88 ms | 3.77 ms |
| output_b and shared down + HC expand (`bf16io_hc_expand4`, 80 per token) | 4.90 ms, 466 GB/s | 5.10 ms | 5.04 ms |
| grouped output_a, 8 x 4096 -> 1024 (`attn_out_low`) | 2.74 ms, 520 GB/s | 2.85 ms | 2.83 ms |
| shared gate/up SwiGLU, 5120 -> 2 x 2304 (`shared_mid_swiglu`) | 2.55 ms, 393 GB/s | 2.61 ms | 2.58 ms |
| q_a/kv pair, 5120 -> 1280 + 512 (`bf16_pair`) | 0.99 ms, 393 GB/s | 1.05 ms | 1.04 ms |
| vocabulary head, 5120 -> 129280 (NSG 8) | 1.16 ms, 605 GB/s | 1.21 ms | 1.19 ms |
| routed experts (IQ2_XXS gate/up + Q2_K down) | 6.71 ms | 8.08 ms | 6.82 ms |
| indexer scorer (`glm_indexer_score_one_direct`, 8 per token) | 0.18 ms | 0.45 ms | 1.37 ms |

At 2048 the per-layer wait at the selected-id readback (`sync`) is 32.7 ms
of the 40.9, pread 2.9 ms (968 dispatches of 0.71 ms over 240 tokens) and
binding 4.2 ms: decode is the GPU running, and kernel time reaches the
token.

The gate (design D1: an optimistic removal bound above the A/A resolution):
- **dense rows, open.** The five per-layer Q8 families take 14.8 ms at
  2048. They read 6.9 GB per token at 390-520 GB/s; the vocabulary head
  shows the same Q8 walk reaching 605 GB/s. At 600 GB/s they would take
  11.5 ms, 3.3 ms (about 8%) less.
- **indexer rows, closed.** The scorer is 0.4% of the token at 2048 and
  1.1% at 8192; removing a third of it is 0.1-0.4%, under the harness
  resolution. It only grows past 1 ms at 32K, outside the target mix, so
  `80`'s indexer step (tasks 3.x) does not run.

Current noise, an uninstrumented A/A on `6da9533` (`--kinds decode,append
--bitwise --budget 1800`, 10 valid pairs, bitwise, thermal state Heavy,
GPU median 1242 MHz): decode 2048 -0.9% (-2.6..+0.6), decode 8192 -0.9%
(-1.6..+0.0), append +300 +0.2% (-0.1..+0.4), append +1500 +0.3%
(-1.3..+0.7). A step therefore needs about 1-1.5% on decode to show in
one invocation.

The dense step (design D2) made the five families templates over output
rows per threadgroup (1, 2, 4; RoPE 2, 4), with the K walk, NSG 4,
reduction and BF16 stores unchanged. A fixture showed every grouping
bitwise against the two-row kernels, odd tails and edge values included.
Kernel time at 2048 (timeline, two runs per grouping, change against 2 rows):

| Family | 1 row | 4 rows |
|---|---|---|
| q_b + RoPE | - | -1.4% |
| output_b / shared down + HC expand | +2.3% | +1.2% |
| grouped output_a | -1.5% | -0.6% |
| shared gate/up SwiGLU | -1.2% | +1.5% |
| q_a/kv pair | -4.0% | -3.0% |

The best mix (RoPE 4, expand 2, the rest 1) predicts about 0.16 ms per
token. Row grouping does not close the gap to the vocabulary head's rate:
what separates them is NSG (K partitioning, so the summation order) and
the size of the dispatch, neither of which an exact change may touch.

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 output rows per threadgroup, RoPE 4 / expand 2 / output_a, shared, pair 1, against `6da9533` | 2 (6 + 20 pairs) | decode 2048 -0.57% (-1.00..-0.10), decode 8192 +0.14% (-0.24..+0.51) | append +300 -0.05% (-0.28..+0.07), append +1500 +0.22% (-0.83..+1.94); guards once: ttft 2500 +2.4%, 3500 +2.2%, 5000 +0.6%, 7500 +3.3%, 10000 +2.7%, guard ttft 16896 -2.7%, guard decode +0.8%; bitwise | dropped (decode 2048 below zero) |

Runs: `80-s1.1` (`--guards cold,guard-16896,guard-decode`, budget 3000)
and `80-s1b.2` (decode, append, budget 3600), both with
`--b-env DS4_METAL_V41_Q8_NR0=42111`. With both gates closed, `80` lands
no runtime code: this section is its record.

## Prefill routed experts after 80 (2026-10-03, `90-m5-prefill-tensor-locality` S0)

`main` at `cc511df`, harness streaming flags, 16 generated tokens. V4.1
prefill passes `force_resident` to the routed batch, so every chunk of
512-8192 rows runs `kernel_mul_mm_id_{iq2_xxs,q2_K}_mpp_packed`; streaming
chunks stop at 4096 rows, so the `_m32n128` variants are never dispatched
here. Per-layer read wait (`map`) and GPU drain come from
`DS4_METAL_GRAPH_PREFILL_PROFILE`, kernel times from
`DS4_METAL_ENCODER_TIMELINE`, the routed stages from
`DS4_METAL_MOE_STAGE_PROFILE`, all summed over the 40 layers of a sweep.

| Prompt | Sweeps | Read wait | GPU drain | Routed gate / up / down | ttft (that run) |
|---|---|---|---|---|---|
| 2500 | 2048 rows, then 452 tokens at decode rate | 3.29 s | 4.33 s | 0.51 / 0.59 / 0.51 s | 31.1 s |
| 5000 | 2 x 2048 rows, then 904 tokens | 2.16 s | 6.06 s | 0.89 / 0.82 / 0.82 s | 55.5 s |
| 10000 | 8192-row wide sweep (4096-row chunks), then 1808 rows | 2.79 s, about 0 in the 4096-row chunks | 26.5 s | packed kernels 5.40 s, RHS packing 0.23 s | 38.7 s |
| append 5300 -> +1500 | 1500 rows | 3.58 s | 4.12 s | - | - |

The gate (design D1):
- **2048-row sweeps, closed.** Reading the next layer's experts takes
  about 250-330 ms against about 100 ms of GPU work plus the cache seed;
  the read wait is above zero in 33 of 40 layers. A faster routed kernel
  only lengthens the wait, so ttft 2500, 3500 and 5000 cannot move.
- **wide sweeps, open.** At 4096-row chunks the GPU is the critical path
  and the packed kernels are about 14% of ttft 10000; ttft 7500 is one
  wide sweep of the same kind.
- Outside `90`'s zone, for `100`: in the serialized section profile of the
  1808-row sweep that follows the wide one, `attention projections` take
  9.3 s of 15.8 s (59%), against 6.6% in the 4096-row chunks.

Back-to-back single timeline runs cannot judge a kernel step: two runs of
the same baseline read 29.0 and 39.2 ms per 4096-row gate dispatch, and a
first D2 run that looked 24% faster was the machine running cooler. Every
step below was decided by the sections mode (`--sections "shared/routed
ffn"`, kinds `cold-2500,cold-7500,cold-10000`, `--bitwise`, 3600 s). A
negative gain means the routed share of GPU time grew.

| Step (B) against `cc511df` | Invocations | Routed share | Other | Verdict |
|---|---|---|---|---|
| S1 expert-local traversal (D2): consecutive threadgroups take every output tile of one work item | 1 (43 pairs) | 2048 rows (`cold-2500`) -5.2% (-8.8..-4.0), 1356 rows -4.0% (-5.2..-1.2), 1808 rows -4.8% (-5.6..-2.9), 4096 rows -3.2% (-4.4..-2.3) | ttft 2500 +1.5% (-0.2..+2.6), ttft 7500 -1.2% (-2.9..+0.4), ttft 10000 +0.4% (-1.8..+0.9); bitwise | dropped |
| S2 cooperative-input weights (D3): four per-simdgroup 32x16x32 matmuls fed from registers, no threadgroup staging or barrier | 1 (41 pairs) | 2048 rows -69.3% (-71.0..-68.4), 1356 rows -61.1%, 1808 rows -60.9%, 4096 rows -63.7% (-63.8..-62.8) | ttft 2500 -6.1%, ttft 7500 -26.4%, ttft 10000 -20.3%; bitwise | dropped |

S2 was exact. A probe showed the per-simdgroup ops bitwise against the
`execution_simdgroups<4>` op, and the fixture passed every shape with a
planted wrong element caught. The right-input layout gives each lane two
rows (r, r+8) times two runs of four K values (k, k+16), so the weights
were dequantized by fours with the arithmetic of `dequantize_*`. The
pipelines report 1024 threads per threadgroup before and after, so the cost
is instructions, not occupancy. The Metal compiler silently omits a kernel
instance whose template argument is a `static` function: the library
builds and the lookup fails at run time.

The paired gate/up epilogue (D4) did not run. Its ceiling is the
`swiglu_weight_f16` pass (77 ms), the mid packing (29 ms) and the f32
gate/up stores inside the matmuls: about 0.2 s of ttft 10000 and nothing at
2048-row sweeps. The register headroom it requires cannot be shown with the
installed tools. `90` lands no runtime code: this section is its record.

## Prefill weight delivery after 90 (2026-10-03, `100-prefill-weight-delivery` S0)

`main` at `86bac78`, harness streaming flags, 16 generated tokens, one run
per shape with `DS4_METAL_GRAPH_PREFILL_PROFILE` and a temporary probe that
counted, when each layer's read starts, how many of the next layer's 384
experts are ready in the decode cache (valid, not in flight). A layer's
routed experts are 3.56 GiB (384 x 9.49 MiB). All times are summed over the
40 layers of a sweep; `map` is the exposed wait for the layer's weights.

| Sweep | Weights | map | GPU drain | seed | next layer in RAM |
|---|---|---|---|---|---|
| 2500: 2048 rows | explicit buffers | 3.75 s | 4.36 s | 3.65 s | 0 of 384 |
| 3500: one wide sweep, 2048-row tiles | mmap page-in | 2.34 s | 8.35 s | 4.19 s | 0 |
| 5000: 4096-row wide sweep | mmap page-in | 2.70 s | 8.66 s | 4.24 s | 0 |
| 7500: one wide sweep, 2048-row tiles | mmap page-in | 1.86 s | 12.8 s | 4.10 s | 0 |
| 10000: 8192-row wide sweep | mmap page-in | 2.65 s | 13.7 s | 3.41 s | 0 |
| 10000: then 1808 rows | explicit buffers | 0.33 s | 14.7 s | 0.33 s | 201 |
| append 5300 -> +1500: 1500 rows | explicit buffers | 4.51 s | 6.23 s | 0.18 s | 102-161, about 135 |

Two facts set the stages:
- **The decode cache starts empty.** V4.1 has no popularity preload (the
  hotlist belongs to the old `ds4_gpu_graph`), so in a fresh process the
  only entries are those the current sweep's seeds wrote, all for layers
  already passed. The first sweep of every `cold` kind finds none of the next
  layer in RAM. A later sweep finds the 201 experts per layer the previous
  seed kept (52%), fewer after decode has replaced some (about 35% after
  the 300-token append and 16 generated tokens).
- **Reads still bound the explicit sweeps.** At 1500-2048 rows a layer
  read takes about 280 ms (13.6 GB/s) against 170-300 ms of engram, GPU and
  seed; the wait is above 5 ms in 32 of 40 layers.

Recoverable cost per stage:
- **D2, wide-sweep lifetime:** the mmap page-in sweeps of 3500, 5000, 7500
  and the first 10000 sweep wait 1.9-2.7 s for weights, mostly in the
  decoder layers where few suffix rows leave little GPU work to hide the read,
  and their seed reads mapped pages. At 2048 rows the explicit buffers
  gained 14.2% ttft 2500 over the same page-in (`60` S3). Open.
- **D3, RAM before disk:** zero for every `cold` kind (nothing of the next
  layer is cached), about a third of each layer's bytes for append +1500
  (4.51 s of waiting at about 280 ms per read), and about half for the
  second 10000 sweep, whose 0.33 s wait leaves little. Open for append only.
- **D4, native I/O:** decided after D2 and D3, on the wait that remains
  (closed, below).

Each step against the previous kept state, `ab_bench.py`, `--bitwise`, 3600 s:

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 explicit buffers for wide sweeps (D2): admission drops the 2048-row and non-wide limits, a slot stays bound through every tile of its layer | 1 (34 pairs) | ttft 3500 +23.3% (+22.0..+25.0), ttft 5000 +8.5% (+7.9..+9.7), ttft 7500 +19.0% (+17.5..+20.8), ttft 10000 +23.9% (+21.9..+25.7) | first token after the sweep 3500 1373 -> 258 ms, 7500 1372 -> 297 ms, 10000 164 -> 125 ms; guards once: decode 2500 +1.3%, append +300 -1.6%, append +1500 +1.7% (unchanged paths), 16896 pair dropped (GPU clock); hit rates equal | kept |
| S2 RAM before disk (D3): ready, not in-flight cache entries of the next layer are blitted into its slot without a hit, recency or hotness update; the workers read only the remaining experts, adjacent ones merged; the seed and every join wait for the copy | 1 (28 pairs) | append +1500 +34.8% (+25.6..+37.2) | append +300 -0.1% (-0.5..+0.3), prefill 5000 +0.3%, ttft 2500 +0.2% (-0.1..+0.5), ttft 7500 +0.5% (+0.2..+1.6); guards once: decode 2500 +0.5%, 16896 -0.7%; hit rates and the `--cache-stats` counters equal | kept |

In the append +1500 sweep S2 copied 63.3 GiB from RAM and read the other
79.1 GiB of its 40 layers from disk (44% and 56%); the exposed wait fell
from 4.51 s to 0.87 s in a profiled run. The `cold` sweeps copy nothing (the
cache holds no later layer), and their unchanged ttft shows the reworked
worker split costs nothing.

D4 (native Metal I/O) closed at its gate. A timer in the readers of a
`cold-2500` sweep measured 245.7 ms per layer (175-274), against 230-257 ms
for a bare `F_NOCACHE` pread of the same 3.82 GB with 8, 18 or 32 threads
(15-16.6 GB/s). The reads already run at the drive's rate; an I/O queue
could remove only host scheduling, which is not there. What remains of the
wait is bandwidth: a cold 2048-row sweep needs 40 x 3.82 GB from disk.

## Expert cache after 100 (2026-10-04, `110-expert-cache-efficiency` S0)

`main` at `896785c`, harness streaming flags, one run per shape with
`DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY`, `DS4_MOE_RECORD_SELECTED_IDS`
and a temporary probe that marked every evicted (layer, expert) and counted
the later misses on a marked one ("re-misses"). Misses are deterministic:
two runs of a shape read the same counts. The cache report's misses include
the prefill seeds' installs; the decode misses below exclude them.

| Shape | Victim scans | Scan time | Decode misses | Re-misses | Replay from empty: distinct pairs / LRU / Belady |
|---|---|---|---|---|---|
| decode 2048 + 8192, 256 tokens each | 3135 x 15360 entries | 162 ms (0.05 ms each) | 2197 | 943 (705 after the 8192 sweep) | 7852 / 7852 / 7852 |
| append 5000 -> 5300 -> 6800 | 5878 | 255 ms | 5500 | 2707 | 10088 / 11054 / 10088 |
| decode 8192, 2500 tokens | 1817 | 80 ms | 2499 | 285 | 7556 / 7556 / 7556 |

The gates (design D1):
- **D2, live-entry index, closed.** A scan costs 0.044-0.052 ms; at most
  0.3 ms of a 42 ms token in short answers (0.7%) and 0.03 ms in the long
  one. An index halves the entries a scan visits but cannot reach the
  harness's resolution, and #621 `61e35e2` changes 722 lines of
  `ds4_metal.m`, so it would need +1.5%. Not implemented.
- **D3, global LRU, tried and closed.** The re-misses bound what any
  eviction policy could save: about 1.8 per token after a sweep in short
  answers and 3.1 in the 300-token append (a few percent at about 0.7 ms a
  miss), 0.1 in the long answer. They come from the prefill seeds replacing
  decode-hot experts and back. The simulator starts empty and sees no seeds,
  so its bounds do not apply: production misses fewer than its compulsory
  count. LRU (hotness held at zero, so every victim comparison falls to
  `last_used`) missed 13977 against 13892 in decode, 16016 against 15979 in
  append and the same 9985 in the long answer: never fewer, so it cannot be
  faster, and no harness run was spent on it. Avoiding the re-misses needs
  to know the future routing, which the design excludes.

`110` lands no runtime code: this section is its record.

## Engram reads after 110 (2026-10-04, `120-engram-read-efficiency` S0)

`main` at `631fdda`, harness streaming flags, one run per shape with
`DS4_METAL_GRAPH_PREFILL_PROFILE` and temporary timers in `ds4_engram.c`
(time in `pread` and in conversion per row, summed over the 16 readers, and
the rows served by the in-partition duplicate copy) and around the two
decode joins. Rows are 264 bytes (256 E4M3 codes and 8 E8M0 scales).

| Shape | Rows read | Duplicates | `pread`, thread sum | Conversion, thread sum | Exposed in the sweep | Decode wait per token |
|---|---|---|---|---|---|---|
| cold-2500 (2048-row sweep, 452 token-major) | 115787 | 4981 (4.3%) | 75.9 s (0.66 ms/row) | 0.10 s (0.86 us/row) | 0.43-0.76 s (layer 1 and 14) | 0.054 ms |
| cold-7500 (one wide sweep) | 334616 | 26152 (7.8%) | 52.6 s | 0.24 s | 0.19 s | - |
| append 5000 -> 5300 -> 6800 | 309383 | 19321 (6.2%) | 91.7 s | 0.26 s | 0.16 s, then 0 at +1500 | 0.037 ms |
| decode 2048 + 8192, 256 tokens each | 387989 | 29803 (7.7%) | 115.3 s | 0.32 s | 0.44 s, then 0.05 s | 0.016 ms |

Each row costs 0.66 ms of read latency against under 1 us of conversion: a
prefill's Engram reads share the drive with the expert reads, which run at
its full rate. What the sweep waits for is that latency, mostly at layer 1
(only layer 0 hides table 0) and layer 14.

The gates (design D1), all closed:
- **D2, conversion:** under 0.5% of the readers' time, a few ms of wall
  time per sweep. A lookup table or NEON cannot move ttft.
- **D3, deduplication and row cache:** duplicates are 4-8% of rows and are
  already read once inside each of the 16 partitions; a cross-partition run
  can only repeat at the 15 boundaries of a 2048-token batch. A cross-batch
  cache could save at most a similar share of a wait that is 0.2-0.8 s per
  sweep: below the harness's resolution.
- **D4, prefetch lifetime:** the prefix-sized output is
  `carry_cap x 24 x 256 x 4` bytes, 768 MiB at ctx 32768, inside the static
  context. A two-tile ring would only save memory, and the harness holds
  the expert cache fixed, so it cannot win on speed.
- **Decode:** `70`'s asynchronous reads leave 0.02-0.05 ms per token.

Outside the design, a probe with 32 and 64 readers on `cold-2500` read
0.37-0.40 s of exposed wait against 0.43 s with 16: inside run-to-run noise.
Taking Engram reads off the expert drive is `150`'s question.

`120` lands no runtime code: this section is its record.

## Decode submission after 120 (2026-10-04, `130-m5-decode-submission` S0)

`main` at `bfa0ef2`, harness streaming flags. `DS4_METAL_GPU_BUSY_PROFILE`
over 16- and 272-token runs isolates 256 decoded tokens; `DS4_METAL_CB_TIMES`
(print limit lifted) and a probe stamping the CPU's return from each wait
against the command buffers' GPU times split the gaps; `sample` profiled the
main thread for 15 s of decode.

| Frontier | Token | GPU busy | GPU idle |
|---|---|---|---|
| 2048 | 40.9 ms | 28.5 ms | 12.4 ms (30%) |
| 8192 | 41.8 ms | 30.6 ms | 11.2 ms (27%) |

A token is 81 command buffers, two per layer. A (attention and router,
about 430 us of GPU) is waited so the CPU can read the six selected ids; B
(the routed experts and the rest of the layer, about 200 us) is encoded only
then. Nearly all idle time sits in front of B, 310 us on average per layer:

| Component | Per layer |
|---|---|
| CPU wake: A's `GPUEndTime` to the return of `waitUntilCompleted` | 76 us |
| CPU work: ids, cache peek, bindings, encode of B, commit | 111-118 us |
| Commit of B to its `GPUStartTime` | 103 us |

The main thread waits 90.7% of the time. Of its CPU samples, the pipeline
lookups (`stringWithFormat` in `ds4_gpu_get_mul_mv_pipeline` and the plain
getter) are about 1% of wall time, `getenv` 0.5% spread over many callers,
`F_RDADVISE` read-ahead 0.9% (dropped once by `40`). The gates:
- **D2, allocation-free lookup:** open. The fast-lookup cache existed but
  only the pre-M5 MXFP4 graph armed it; V4.1 decode inserts 21 pipelines,
  well inside its 64 slots.
- **D3, coalescing:** closed. Between B and the next A the gap is 1 us (A is
  committed while B runs); the only gap is the selected-id readback, which
  coalescing cannot cross.
- The wake and commit-to-start components are outside this design: `131`
  (bounded poll at the readback) and `132` (expert pass committed ahead and
  gated by a shared event) are written for them.

Each step against the previous kept state, `ab_bench.py`, `--bitwise`, 3600 s:

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 allocation-free pipeline lookup for V4.1 decode (D2, #1067 `d1738d2`'s plain getter): the step arms the existing fast cache, plain names keyed with a sentinel nsg | 2 pooled (22 pairs) | decode 2048 +0.42% (+0.28..+0.63), decode 8192 +0.23% (+0.02..+0.67) | append +300 +0.46% (+0.00..+0.69), append +1500 +1.75% (+1.46..+3.41), prefill 5000 +0.08% (-0.06..+0.37); guards once: decode 2500 +0.6%, ttft 2500 -0.1%; hit rates equal | kept |

## Readback wait after 130 (2026-10-04, `131-decode-readback-spin-wait`)

`main` at `b59c5dd`, `130`'s probe (CPU return from the wait against the
command buffers' GPU times), decode 2048 and 8192 with 256 tokens: per layer
72 us wake, 120-128 us CPU work, 104 us commit to GPU start. The gate
(over 20 us of wake) is open.

Primitives tried at the selected-id readback, single runs:
- **Polling `cb.status`** with `yield` for up to 2 ms before
  `waitUntilCompleted`: wake 72 -> 48 us. The status turns Completed about
  45 us after the GPU ends, so this is the floor for any command-buffer wait.
- **The shared-event path** that Q4 uses (`ds4_gpu_signal_batch_and_wait_event`),
  blocking or polled: decode fell to 2.8 tokens/s on the IQ2/Q2 path. Not
  investigated further; dropped.

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 bounded status poll (2 ms) before the blocking wait, only at the streaming decode's selected-id readback | 1 (18 pairs) | decode 2048 +2.8% (+1.0..+3.8), decode 8192 +3.1% (+2.2..+4.8) | append +300 +4.5% (+3.3..+5.0), prefill 5000 +2.1% (+1.3..+3.6), append +1500 -0.4% (-1.9..+6.6); guards once: decode 2500 +3.7%, ttft 2500 +0.1%; hit rates equal | kept |

The gain exceeds the 24 us x 40 of shorter wake alone (about 2.3%): a
thread that does not sleep also resumes on a warm core.

## Expert pass submission after 131 (2026-10-05, `132-gpu-all-hit-continuation`)

Two standalone Metal probes (a busy command buffer, then a tiny kernel that
writes a flag the CPU spins on; 400 iterations):
- **CPU-signalled shared event.** A command buffer committed early behind
  `encodeWaitForEvent` starts 102-105 us (median) after the CPU sets
  `signaledValue`. A plain encode and commit takes 103-107 us. Pre-committing the
  expert pass therefore saves only its encode, not the GPU restart.
- **Spinning on shared memory inside a kernel**, in both directions: a GPU
  store (relaxed atomic plus device fence, or volatile) becomes visible to the
  CPU only when the kernel ends, and a running kernel never sees a CPU store
  (shared and write-combined buffers alike). A GPU-side wait is not available.

A probe on the split tree (below), decode 2048, 256 tokens, per layer, medians:

| Layers | wake | id read | cache peek/load/prune | expert encode | rest-of-layer encode | commit to B start | GPU idle before B |
|---|---|---|---|---|---|---|---|
| all six cached (8739) | 43.6 us | 0.6 | 1.5 | 4.4 | 3.6 | 115.8 | 121.6 |
| with a miss (989) | 43.6 us | 0.7 | 994.5 | 8.8 | 6.7 | 93.2 | 1098 |

The CPU work between the readback and the commit is about 10 us on all-hit
layers. `130`'s probe read 115-128 us for that span, before `131`'s poll;
the difference was not traced, as that probe is gone. The remaining idle is the
GPU restart. The event-gated pass (design D2 as first written) could save
about 8 us per layer, under 1%; closed.

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 commit the router alone before the selected-id readback, so the shared expert runs while the CPU reads the ids | 2 (6 + 20 pairs) | decode 2048 +2.20% (+1.55..+2.45), decode 8192 +1.60% (+1.47..+2.29) pooled | append +300 +1.66% (+1.37..+1.86), append +1500 +1.29% (-7.47..+5.20) pooled, prefill 5000 +1.3% and +1.6%; guards once per invocation: decode 2500 +2.3%/+1.6%, ttft 2500 +0.8%/+0.8%; hit rates equal | kept |

## Dual-drive prefill after 132 (2026-10-05, `140-dual-ssd-prefill`)

The gate, on `main` at `67b75b8` with the internal SSD only, harness
streaming flags, one run per shape with `DS4_METAL_GRAPH_PREFILL_PROFILE`
(`map` is the exposed wait for a layer's weights, summed over the run):

| Shape | ttft (that run) | map | first token after |
|---|---|---|---|
| 2500 (2048 rows, then 452 tokens) | 31.0 s | 3.09 s (above 5 ms in 30 of 40 layers) | 105 ms |
| 7500 (one wide sweep, then 1356 rows) | 16.2 s | 0.84 s | 310 ms |
| 10000 (8192-row wide sweep, then 1808 rows) | 26.8 s | 2.70 s | 344 ms |
| 5000 (2 x 2048 rows) | 50.3 s | 1.23 s | 49 ms |
| append 5300 -> +1500 | 8.7 s | 1.24 s | 230 ms |

Decode (design D5), decode 2048 and 8192 with 256 tokens,
`DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY`: 1032 and 970 layers with a miss,
0.69 ms of `pread` each, so 2.8 and 2.6 ms per token of 42.3 and 41.8 ms
(6.6% and 6.2%). Above the 5% line: not a rejected idea, and outside this
change. A second drive taking a third of the miss bytes would save about 2%.

The copy is a `cp` of the GGUF to the TB5 drive (ExFAT, 208 s). With
`DS4_METAL_PREFILL_REPLICA` the 2500 sweep's `map` fell to 0.84-0.98 s; 2, 3
or 4 of the 8 readers on the copy gave the same wait, so the split is 3.

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 routed up read from a checked copy on the second drive (`--b-env DS4_METAL_PREFILL_REPLICA=...`), gate/down from the model, at once | 2 (26 + 26 pairs) | ttft 2500 +6.80% (+6.41..+7.10), ttft 10000 +8.32% (+6.60..+12.28), append +1500 +24.18% (+17.75..+46.72) pooled; once: ttft 3500 +2.8% (+1.9..+4.4), ttft 7500 +1.5% (+1.3..+2.7), ttft 5000 +0.8% (-0.5..+1.7) | decode 2048 -0.33% (-1.03..+0.86), decode 8192 -0.06% (-0.55..+0.37), append +300 +2.12% (+1.50..+2.56), prefill 5000 +1.11% (-0.03..+2.38) pooled; guards once: ttft 16896 +0.6%, decode 2500 +1.4%; hit rates equal; bitwise | kept |

The first invocation read decode -1.5% (-4.3..+0.2) and -0.9%; the second
+0.1% and +0.0%. Pooled, decode is unchanged. The harness emits no record
row for a B-only environment. Not in the ttft figures: the check of 43.51
GiB at every engine open, 12.1 s in these runs and 6.7-6.8 s once four workers
read both drives at once (kept: same bytes compared). A one-shot CLI run pays
it in full, a server once.

Fresh process, `cold-2500` shape with one generated token, two runs per
mode alternated: wall time 30.2 / 30.9 s without the replica and 34.8 / 36.7
s with it (prefill 27.9 / 29.2 s against 26.4 / 28.4 s). One request pays
the check; at the A/B savings (about 2.1 s for 2500 and 10000, 1.7 s for
append +1500) an engine breaks even after 3-4 prompts that run an explicit
sweep.

## Decode misses after 140 (2026-10-05, `145-dual-ssd-decode-misses` S0)

The gate (design D1), on `main` at `50ff39c` with the TB5 copy admitted
(`DS4_METAL_PREFILL_REPLICA`), decode still reading only the model. Decode
2048 and 8192, 256 tokens, `DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY`, on a
cool evening (decode 26.2 and 26.1 tokens/s):
- 1032 of 10240 layer steps load a miss: 4.0 per token, 1.09 experts each.
  Only 8 layers ran the split-deferred path (3 or more misses).
- `pread` takes 0.667 ms per miss layer, so 2.7 ms of a 38 ms token (7%).
- Prepare takes 0.40 ms per miss layer, before the reads start. 0.31 ms of it
  is the three `F_RDADVISE` calls, which `40` found neutral to turn off: they
  start the I/O, they do not waste it.

A standalone probe (`missbench`, scratchpad) read random experts as decode
does: 4 pieces aligned to 16 KiB per family range, all concurrent on GCD,
`F_NOCACHE` on both files, 300 alternated iterations per mode. `k/4` is how
many of up's 4 pieces come from the copy:

| Missing experts in the layer | 0/4 (today) | 1/4 | 2/4 | 3/4 | 4/4 (family split) |
|---|---|---|---|---|---|
| 1 | 0.772 ms (p10 0.335, p90 1.009) | 0.750 | 0.728 | 0.713 (p90 0.919) | 0.736 (p10 0.693, p90 0.860) |
| 2 | 1.231 | 1.087 | 1.035 | 0.986 | 1.055 |
| 3 | 1.544 | 1.496 | 1.409 | 1.352 | 1.505 |

The copy has a floor of about 0.6-0.7 ms for 2.2-2.9 MiB in 4 pieces, while
the internal drive alone sometimes finishes a whole 9.49 MiB expert in 0.33
ms. With one missing expert, the typical case, the best split (3/4) saves
about 0.06 ms: about 0.25 ms per token, 0.6% of decode. That is at the
harness's decode resolution (the pooled CIs of `140` were 0.9-1.9% wide).
The ideal "a third of `pread` removed" (2.4%) does not survive the copy's
latency.

GPU time of one decode routed pass (`DS4_METAL_ENCODER_TIMELINE`, 16
tokens after 2048): gate/up pair with SwiGLU 108.7 us, down with the sum of
six 66.7 us, so about 29 us per expert. Starting one expert's compute before
its bytes are complete (D5) could hide at most those 29 us, against about
100 us for each extra GPU restart (`132`): rejected. The split-deferred path
on a single miss could hide the five resident experts (about 145 us) behind
the read, minus one restart: at most about 45 us per miss layer, 0.5% of
decode.

Route-prediction probe (S4 gate, design D7). A probe tree, never landed,
logged at every decode layer `il`:
- the selected ids and which of them missed;
- the top 16 of layer `il+1`'s and `il+2`'s routers (bias included) applied
  on the CPU to `il`'s router input, with whether each was cached at that
  moment.

Run: decode 2048 and 8192, 256 tokens each (512 tokens, 19968 layer steps,
3.91 misses per token). In the policy rows below, prefetch reads the first
uncached predicted expert per layer.

| Prediction from the layer before (lead about 1 ms) | Value |
|---|---|
| Selected experts in the predicted top 6 / top 12 | 70.4% / 83.2% |
| Misses caught, top-6 window, 1 per layer | 0.95 per token (24%), 7.3 wasted reads per token |
| Same, only with a score margin of at least +0.05 over rank 6 | 0.56 per token (13%), 3.1 wasted |
| Top-12 window, 2 per layer | 1.82 per token (47%), 36.5 wasted |
| Top-6, 1 per layer, layers 20-39 only | 0.51 per token, 1.9 wasted |
| Two layers ahead, top 6 | 64.3% of selected, 17% of misses |

The misses are the hard experts: 70% of all selections are predicted, but
only a quarter of the misses. Caught misses are worth about 0.8 ms each if
the read and its 0.40 ms prepare both leave the critical path. That makes
the best low-waste policies worth about 0.4-0.8 ms per token (1-2% of
decode), at the cost of 2-7 extra 9.49 MiB reads per token on the drive
that serves the demand misses. Verdict: a marginal go. The ceiling is near
the harness resolution, and the mechanism (staging slots, promotion,
eviction protection) is the largest piece of code in this change.

| Step (B) against `50ff39c` | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S4 minimal route-prediction prefetch: layer `il`'s router (F32, 5120 x 384) applied in the background, on 8 GCD workers, to layer `il-1`'s router input; the first uncached expert of the predicted top 6 loads through the pending-load slot; settled before the lookup (installed if selected, buffers returned otherwise); layers 20-39 | 1 (20 pairs) | decode 2048 -2.1% (-2.7..-1.1), decode 8192 -1.7% (-2.4..-1.0) | append +300 -0.7% (-1.3..-0.4), append +1500 +0.3%, prefill 5000 -0.3%; guard decode 2500 0.0%; bitwise (and decode-switch 65 steps at 511 and 2047) | dropped |

It did what the probe said: layers with a miss fell from 1032 to 909 in
decode 2048 (0.48 per token), and settling cost nothing (prefetches had
finished: 3-6 us). The guess is the cost. It takes 85 us per layer on the
main thread (7.9 MB of F32 router weights read per guess), plus 18 us to
start the load. In the background it still lost about 2%. The likely causes
are 8 busy CPU cores competing with the GPU for power and memory, and 1.9
wasted 9.49 MiB reads per token on the drive that serves the demand misses.
A caught miss is worth about 0.8 ms, at 0.48 per token, so prefetch only
pays with a guess that costs well under 1 ms per token in total (change
`170`).

| Step (B) against `50ff39c` | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S2 split-deferred path from one miss instead of three: the resident experts run in their own stage while the missing one loads | 2 (20 + 30 pairs) | decode 2048 +0.45% (+0.14..+0.65), decode 8192 +0.55% (+0.46..+0.76) pooled | append +300 +0.6% (+0.4..+1.0), prefill 5000 +0.5% (+0.4..+0.8), append +1500 +0.8% (+0.0..+2.3); guard decode 2500 +0.9%; hit rates equal; bitwise | kept |

The first invocation alone read decode +0.1% (-0.5..+0.9) and +0.4%
(-0.1..+0.8); a decode-only repeat with 30 pairs read +0.5% and +0.6%. The
gate bounded S2 at about 45 us per miss layer (0.5%); the measurement lands
there. The threshold function goes: both masks nonzero is now the whole
condition.

| Step (B) against the S2 state | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 family split: a decode miss reads routed up from the TB5 copy and gate/down from the model, on the existing pread pool (the copy's fd per task; a change to the copy fails the read) | 1 (20 pairs) | decode 2048 -1.0% (-2.3..+0.2), decode 8192 -1.7% (-2.1..-0.4) | append +300 -0.9% (-1.2..-0.8), prefill 5000 -0.7% (-1.1..-0.1), append +1500 +1.1%; guard decode 2500 +1.1%; bitwise | dropped |

The probe had put the best split at 0.6% faster. With S2 kept, a lone miss
now goes through the early-load path, where up is one 2.9 MiB task on one
thread: on the copy, that is about 0.6 ms of latency against the internal
drive's gate/down. A single decode miss is latency-bound, and the second
drive only adds latency. S3 (byte-proportional or miss-count placement,
needing the whole tables checked at every start) is not tried: it would
spread the same misses over the same slower device.

## Engram placement after 145 (2026-10-06, `150-engram-storage-isolation` S0)

The gate (design D1), on `main` at `99bfc74`, harness streaming flags, one
run per shape with `DS4_METAL_GRAPH_PREFILL_PROFILE`. `engram` is the
exposed wait for a sweep's Engram rows, summed over the run:

| Shape | Internal only: engram / map | With the `140` copy: engram / map |
|---|---|---|
| 2500 | 0.36 s / 2.55 s | 0.00 s / 1.04 s |
| 7500 | 0.26 s / 1.23 s | 0.03 s / 0.44 s |
| 10000 | 0.56 s / 2.16 s | 0.37 s / 0.95 s |
| 5000, then 5300 and 6800 | 0.25 s / 2.19 s | 0.00 s / 0.38 s |

With `140`'s copy admitted, the normal setup with the external drive, the
expert reads leave the internal drive sooner, and the Engram rows are ready
in time except in the 10000 sweep (0.37 s of about 25 s). Gate closed, no
runtime change:
- Isolation (Engram from a copy on the external drive) could win at most
  those 0.37 s, on the drive that already carries `140`'s up reads during
  the sweeps.
- It would need both tables, 188.83 GiB, checked at every engine open:
  about 30 s, paid back after about 80 prompts of 10K tokens.
- Without the `140` copy the exposed wait is 0.25-0.56 s. `140` takes the
  external drive for more (ttft +7-8%, append +1500 +24%).
- Decode cannot gain: a token waits 0.02-0.05 ms on Engram (`120`).

## KV cache placement after 150 (2026-10-06, `160-kv-cache-external-ssd`)

Diagnostic, not a harness row: `ab_bench.py` does not drive the server.
`sf-ds4-1flash-server --ssd-streaming --ssd-streaming-cache-experts 82GB
--ctx 32768 --kv-disk-space-mb 4096`, with the `140` copy admitted in both
arms. Only `--kv-disk-dir` differed: `~/.sf/ds4-1flash/kv-bench160` on the
internal SSD, or `/Volumes/ExFAT-TB5/sf-ds4-1flash/kv-bench160` on the TB5
drive. Runs were in ABBA order with a server restart per arm, using
`serve_concurrency_bench.py` at concurrency 1, 4096-token prompts and 256
generated tokens. Two shapes:
- cold: fresh-nonce prompts, 4 requests per arm, each storing a cold and an
  evict checkpoint;
- hit: the shared prompt with a restart before every request, so each
  request loaded its 6144-token checkpoint from disk (`kv cache hit` lines,
  8 per arm).

| Figure | Internal | TB5 drive |
|---|---|---|
| Checkpoint stores, median size / save | 36.4 MiB / 20.1 ms (max 35.4) | 36.5 MiB / 21.9 ms (max 41.2) |
| Disk hits, median load | 16.3 ms | 16.4 ms |
| cold, E2EL median of run medians | 27.4 / 31.4 s | 29.4 / 27.5 s |
| hit, E2EL median | 29.1 s | 27.6 s |

The request times move by up to 15% between runs of the same arm. The
end-to-end comparison is noise: the external arm reads 5% faster on hits, with
a 95% CI of -12.9..+9.2%. The work actually moved is measured directly: about
1.8 ms more per stored checkpoint and 0.1 ms per load. That is about 4 ms
per request, about 0.01% of a 28 s request, within the owner's -0.2%
allowance. Accepted. Each request writes 1-2 checkpoints of 23-49 MiB, which
now land on the replaceable drive. `README.md`, `docs/SERVER.md` and
`AGENTS.md` give the command.

## Route guess cost after 160 (2026-10-06, `170-decode-route-prefetch` S0)

Design D1: measure the cheapest guess first, and stop if it costs more than
a third of the time it could hide. The guess:
- an int8 copy of each layer's router rows (2 MB per layer, built once,
  scaled per row), with the router input quantized per token;
- scored for all 384 experts on one background GCD serial queue, from layer
  `il-1`'s readback on;
- 52 us per layer on one core, against 85 us on 8 cores for `145`'s F32
  guess.

A guess-only build (no reads started), A/B against `cc71085` with the shared
replica environment, `decode`, 30 pairs, bitwise: decode 2048 -0.7% (-0.9..-0.5),
decode 8192 -0.7% (-1.0..-0.5). That is about 0.3 ms per token.

| Policy (`145` probe) | Hideable per token | A third | Guess cost | Wasted 9.49 MiB reads per token |
|---|---|---|---|---|
| top 6, 1 per layer | 0.76 ms | 0.25 ms | 0.30 ms | 7.3 |
| top 12, 2 per layer | 1.46 ms | 0.49 ms | 0.30 ms | 36.5 (about 8 GB/s, beyond either drive) |

Gate closed, no runtime change. The policy the drives could sustain does not
pay for even this guess. The one that would pay for it needs more read
bandwidth than the machine has. Reading prefetches from the TB5 copy (D4)
would spare the internal drive, but not the 8 GB/s, and would need the whole
expert tables (142 GiB) checked at every start.

## External SSD evidence after 170 (2026-10-06, `180-external-ssd-evidence`)

**Cost of `140`'s code without the drive (design D1).**
- A: `main` (`31c05e0`) with `ds4.c`, its graph test and the Makefile target
  from `67b75b8`, so `140`'s replica code is gone (ds4.c 161 lines shorter)
  and `145`'s change stays.
- B: `main`.
- Neither sets `DS4_METAL_PREFILL_REPLICA`. Kinds `cold,append,decode`,
  three invocations, 114 pairs, none dropped, bitwise.

Pooled, B against A: decode 2048 +0.07% (-0.22..+0.26), decode 8192 -0.44%
(-0.63..+0.20), ttft 2500 +1.08% (+0.15..+1.57), ttft 3500 +0.28%
(-0.22..+0.51), ttft 5000 +0.21% (-0.32..+0.67), ttft 7500 +0.66%
(+0.43..+0.83), ttft 10000 +0.93% (-0.32..+4.36), prefill 5000 +1.03%
(-0.02..+1.78), append +300 +0.46% (-0.11..+1.27), append +1500 +3.71%
(-0.53..+16.08).

Under D1 that is inconclusive: no CI lies wholly below -0.1%, but several
lower bounds do. Without the variable the code runs only a few comparisons
per prefill layer, and decode does not reach it. The owner accepted the
result.

**With and without the drive (D2).** A: `main` without the variable. B: the
same tree with `--b-env DS4_METAL_PREFILL_REPLICA=<TB5 copy>`. Two
invocations (24 + 30 pairs), pooled:

| Metric | Gain | 95% CI |
|---|---|---|
| ttft 2500 | +10.16% | +9.35..+10.55 |
| ttft 5000 | +4.58% | +4.10..+5.17 |
| ttft 7500 | +14.18% | +13.87..+14.62 |
| ttft 10000 | +15.26% | +11.38..+17.34 |
| prefill 5000 | +5.07% | +4.09..+5.90 |
| append +300 | +0.76% | -0.13..+3.53 |
| append +1500 | +17.08% | +13.46..+28.34 |
| decode 2048 | +2.56% | +0.80..+3.04 |
| decode 8192 | -2.17% | -2.60..-1.64 |
| e2e (estimate) | +3.2% | |

ttft 3500 lost every pair to the clock check in both invocations. Two
reruns of `cold-3500,decode` (32 + 44 pairs):
- ttft 3500 +16.81% (+15.79..+18.26), 32 pairs;
- decode 2048 +1.08% (+0.80..+1.45), decode 8192 -1.94% (-2.14..-1.65),
  pooled over all four invocations, 52 pairs.

The first token after the 8192 frontier (a 6144-row sweep) took 1300-1426 ms
without the copy and 180-190 ms with it, in every invocation. Over 256 tokens
that is 12.8 s against 11.9 s (+7.5%). The break-even is an answer of about
1300 tokens. Decode does not read the copy.

Diagnosis, single runs:
- Expert misses are identical in both modes (970 miss layers at 8192). The
  first token's extra 1.2 s is all readback wait.
- In the 6144-row sweep, the per-layer GPU drain sums to 12.9 s without the
  copy against 10.0 s with it.
- In the 3.5 s after the sweep ends, `vm_stat` counts 7.35 GiB of page-ins
  without the copy against 3.7 GiB with it. Memory use climbs about 8 GiB in
  both modes, over 1.2 s without the copy and 0.5 s with it. Meanwhile the
  GPU is 19-50% active, and the internal drive reads 3-5 GB/s.

So the first token waits for model pages to come back from the internal
drive after the explicit buffers are released. With the copy, half of them
are still resident. A direct test excluded the obvious culprit: `F_NOCACHE`
preads leave nothing in the page cache, on APFS or ExFAT. Open:
- why more model pages stay resident with the copy;
- whether the same effect causes the steady -1.9%: decode miss preads
  averaged 0.76 ms with the copy against 0.73 ms without.

Avoiding the 7 GiB re-read after a long sweep could be worth up to 1.2 s of
first token without any second drive.

The prefill gains are larger than `140`'s own A/B against `67b75b8`, and
`145`'s change sits between them. The 5000 shape gains least: most of its
time is a 904-token tail at decode speed, which the copy does not touch. The
README table quotes these figures.

## Static weights after a sweep (2026-10-06, `200-post-sweep-page-reload` S0)

With the harness cache flag the engine leaves the decode static spans
pageable ("static weights remain pageable to preserve runtime headroom",
9.38 GiB). A probe tree, never landed, read their `mincore` residency at
sweep start, at layers 10/20/30, at sweep end and around the first token,
on `main` at `57b6f11`:

| Sweep (frontier) | Without the copy: resident at end / first token | With the TB5 copy |
|---|---|---|
| first sweep, 2500 or 5000 | 8.82-8.93 GiB / 44-61 ms | 8.72-8.99 GiB / 47-61 ms |
| 6144 rows after decode at 2048 (8192) | 5.49 GiB / 1180 ms | 9.37 GiB / 524 ms |
| append 1500 after 5300 (6800) | 7.52 GiB / 846 ms | 9.37 GiB / 537 ms |
| 10000, second sweep | 7.71 GiB / 776 ms | 9.36 GiB / 507 ms |

Without the copy, later sweeps evict up to 3.9 GiB of the statics, mostly in
their last ten layers, and the first token pages them back to 9.38 GiB. That
is 0.3-0.65 s of the first token after a long sweep. With the copy they stay
resident; why is not traced. Gate open (D1). The first token after a sweep is
also inside every reply that follows a long prompt or append.

**S1, re-warm the statics at the end of a sweep (D2).** `posix_madvise(WILLNEED)`
over the decode static spans. A/B against `d700a32` (same code as `57b6f11`),
`decode,append,cold-10000` plus `guard-decode`, 3600 s, bitwise PASS each time:

| Variant | first token 8192 | first token 2048 | decode 2048 | append +1500 | ttft 10000 |
|---|---|---|---|---|---|
| S1a: from layer 30, every third layer, and at the end | 1139 -> 183 ms | +24% (CI crosses 0) | +2.8% (+2.1..+3.0) | -9.3% (-12.8..+1.6) | -9.2% (-18.0..-4.8) |
| S1b: once, after the last layer's experts arrive | 990 -> 184 ms | 227 -> 133 ms | +1.0% (+0.1..+2.3) | -8.3% (-9.9..-5.2) | -8.8% (-12.1..-3.9) |
| S1c: as S1b on a GCD worker, last sweep of a prompt only | 1017 -> 1086 ms | 252 -> 155 ms | +0.6% (-0.4..+1.2) | +0.4% (-11.2..+3.5) | -7.0% (-7.8..+4.5) |

Darwin's `WILLNEED` reads before it returns. Timed in a probe, it took
0.41 s after a 4096-row first sweep and 0.74 s after the 1500-row append. In
S1a and S1b that wait sat in front of the last layer's encode, so the
sweep's time grew by about what the first token saved. On a worker (S1c) it
overlaps the sweep's end and the first token. But after 256 decode tokens at
2048, the 6144-row sweep leaves 1.5-1.7 s of reads, and the first token waits
on them anyway (1.05-1.26 s, against 1.20-1.29 s without). With one drive
the reload costs drive time whenever it is issued. The last layer's compute
is the only free window, and it is too short. Dropped.

**S2, keep the statics resident (D3): not tried, needs the owner.** The lock
is refused by the admission check at engine open (`ds4.c`, "Metal SSD static
weights"): `static + dynamic cache + prefill headroom` must fit in
`ds4_streaming_manual_cache_safe_bytes`, 7/8 of Metal's 107.52 GiB working
set less the context buffers.

| Configuration | Dynamic cache | Statics |
|---|---|---|
| harness flag `--ssd-streaming-cache-experts 82GB` | 74.88 GiB (8078 slots) | pageable, 9.38 GiB |
| automatic cache (no flag), ctx-alloc 32768 | 69.50 GiB (7498 slots) | locked, 9.37 GiB |

Locking them at the harness's cache would admit 9.4 GiB more than the
check allows. The fitting alternative is the automatic cache: 580 fewer
slots, statics locked. Either changes memory admission or the measurement
configuration, which design D3 leaves to the owner.

**S3, the copy's steady decode (D4): open.** No state was kept to measure
it against. The gate showed the copy keeps the statics resident, so the
copy's -1.9% steady decode is not the same eviction, and its cause is not
traced.

No runtime change from `200`.

## Dual-drive port to upstream ds4 (2026-10-07, `190-upstream-dual-ssd-port`)

Approach A in the owner's ds4 fork, branch `dual-ssd-prefill-v41` (local
commit `683e062` on `0aaea5a`, not pushed). It is `140`'s split adapted to
ds4's mmap prefill:
- the copy is checked at open and mmapped;
- 3 of the 8 layer page-in workers `pread` routed up from the copy, and 5
  read the rest from the model;
- the batched routed MoE binds up from the copy's mapping.

Design D5 in the archived change has the binding point.

Checks:
- the fork builds without warnings;
- its model-less tests pass;
- `test-deepseek41-metal` passes;
- a missing file, the model itself and a wrong-size file are refused;
- the TB5 copy is accepted (43.51 GiB checked in 6.7 s);
- the frontier logits at 2500/5000/7500/10000 are bitwise identical across
  upstream `0aaea5a`, the port without the copy and the port with it.

`ds4_test` needs the V4 Flash GGUF, which is not on this machine, on `main`
as on the branch.

Measurement (design D3): upstream `ds4-bench` at `0aaea5a` (A) against the
port with the copy (B):
- same GGUF;
- `--ssd-streaming --ssd-streaming-cache-experts 82GB --ctx-alloc 32768`;
- one untimed pair, then 2 alternated rounds (AB, BA).

Prefill in tokens per second, both rounds:

| Shape (upstream bench) | A | B | B against A |
|---|---|---|---|
| cold 2500 | 55.2, 57.8 | 47.0, 45.8 | -18% |
| cold 5000 | 70.5, 69.6 | 61.4, 60.6 | -13% |
| cold 10000 | 251.3, 241.7 | 161.9, 165.6 | -34% |
| append 5000 -> 6800 (+1800) | 101.9, 94.3 | 60.2, 61.5 | -38% |
| 2048, then append to 8192 (+6144) | 124.4/256.7, 126.4/249.3 | 79.6/166.7, 79.1/163.8 | -37%, -35% |

Steady decode and the first token are within run-to-run spread.

Why it loses:
- The page-in works: a 2500 sweep waits 0.2 s on its layer maps instead
  of 3.5-3.8 s.
- The GPU drain grows from 6.7-7.6 s to 16-20 s.
- `mincore` just before each layer shows gate, down (model) and up (copy)
  fully resident.
- `DS4_METAL_MOE_STAGE_PROFILE` puts the extra time in the routed `up`
  stage: 1.07 s against 0.49 s per 2500 sweep, with gate and down unchanged.
- The rest of the drain growth is not attributed.
- Not the filesystem: a standalone Metal read of 1 GiB of `pread`-warmed
  pages costs the same from the APFS model and the exFAT copy, about 13 ms
  sequential and 30 ms scattered.
- Not `F_NOCACHE`: toggling it back on, or an uncached descriptor on the
  same file, still lets `pread` fill the mmap-visible cache.

The cause is open. Approach A is a net loss on this machine.

`140` reads the same split into locked explicit buffers, so its kernels
never touch the copy's mapping. That is why it gains here (`180`: ttft
+4.6..+16.8%, append +1500 +17.1%). The D4 nice-to-have, porting the
explicit buffers of `60`/`100` and then `140`, is what would carry the gain
to ds4. It is a much larger diff and was not started.

## Selected-id mailbox after 200 (2026-10-07, `210-decode-router-mailbox`)

The gate, a standalone Metal probe on `main` at `efe02ac` (a busy kernel of
about 400 us, then a one-thread kernel storing six ids, a checksum and a
sequence into a shared buffer; the CPU spins with `yield`; 400 iterations;
serial encoder), medians:

| Layout | flag seen after the CB's GPU end | status `Completed` after the GPU end |
|---|---|---|
| publish last in the CB | 20.6 us (p90 21.4) | 47.9 us |
| publish, then 80 us more work in the same encoder | 20.7 us | 47.9 us |
| publish, then that work in a new encoder of the same CB | 20.7 us | 48.3 us |
| publish ends the CB, the work in the next CB | 19.5 us (p90 20.2) | 47.1 us |

Without `yield` the flag times are the same and the status comes later
(55 us). No checksum mismatch in 3200 records. A store is published by the
end of its command buffer, not of its kernel: in the second and third rows
the flag arrives 20 us after the end of the work that follows it. This
corrects `132`'s reading ("visible when the kernel ends"), which came from a
kernel that was the last of its command buffer. The mailbox therefore keeps
`132`'s split and replaces only the wait on the router's batch. The decode
batch's encoder is serial outside the parallel-FFN and kv-task sections,
which do not enclose the router.

A CLI decode of 64 tokens with `DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY=1`
printed `selected-id mailbox hits=4319 fallbacks=1`. The fallback was the
second readback of the process: the router batch sat behind about 100 ms of
queued work, so the 20 ms poll ran out and the waited path took over at no
extra cost.

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 the router batch publishes the ids to a shared box as its last dispatch; the readback polls the box instead of the batch's status, waits only the older buffers and skips the tensor read | 1 (18 pairs, thermal Heavy, 1000-1206 MHz) | decode 2048 +5.5% (+4.3..+5.8), decode 8192 +6.2% (+5.6..+7.8) | append +300 +5.8% (+5.3..+6.3), prefill 5000 +4.7% (+3.9..+5.6), append +1500 -0.8% (-1.7..+0.3); guards once: decode 2500 +7.9%, ttft 16896 +1.8%, ttft 2500 +2.7%; hit rates equal; bitwise | kept |

The gain is about twice the 25 us of wake per layer (about 2.3%); as with
`131`, a thread that spins instead of sleeping in the kernel also resumes
the layer's CPU work sooner. Folding the publish into the router kernel
would save one one-thread dispatch per layer, below the harness's
resolution, and would touch a kernel shared with prefill rows; not tried.

## Decode keep-alive after 210 (2026-10-08, `220-decode-keepalive` S1)

S1 runs `kernel_dsv4_tp_keepalive` (one threadgroup, ALU only) on its own
queue for the whole of every streaming decode token, in 1 ms bursts back to
back (duty 100; the burst is calibrated at start, about 22 iterations per us
under decode). `DS4_METAL_V41_DECODE_KEEPALIVE=1`; bitwise with
`make test-deepseek41-decode-switch` at duty 100, 50 and 25.

Nominal, short runs from a cool machine: before every run the gate waited for
thermal pressure Nominal and the GPU below 50 C (35-71 s), then ran one bench
decode (frontier 2048, 256 tokens, the harness's streaming configuration),
off and on alternating, 6 pairs. Medians over the decode window (mactop, 7
samples per run); every run stayed Nominal and the tokens were identical:

| Keep-alive | decode t/s | GPU MHz | GPU active | GPU W | CPU W | Performance cluster MHz | GPU max | fan rpm |
|---|---|---|---|---|---|---|---|---|
| off | 31.86 | 1620 | 100% | 47.4 | 7.8 | 2248 | 80 C | 1530 |
| on | 31.20 | 1620 | 100% | 46.8 | 8.0 | 2347 | 80 C | 1495 |

On/off per pair: 0.978 0.989 0.993 0.978 0.979 0.988, mean 0.984 (bootstrap
95% 0.980..0.989). The idle share the proposal read from the `210` logs
(80-87% active at Nominal) is the whole run's; inside the decode window the
GPU has no gap a power state could close.

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 keep-alive for the whole decode token, duty 100, B only (`--b-env`) on one tree | 1 (12 pairs, 300 s preheat, thermal Heavy, 926-1034 MHz) | decode 2048 -2.0% (-2.7..-1.4), decode 8192 -1.8% (-2.4..-1.4) | GPU W median A 19.5, B 19.7; hit rates equal; bitwise | dropped |

The duty sweep was not run: with the GPU 100% active, a lower duty can only
lose less. CPU clusters inside the decode window, both modes alike: Super
(6 cores, where the decode thread spins) 4.6 GHz, its top step, 95% active;
Performance (12 cores) 2.2-2.3 GHz, 46% active (2.9 GHz seen elsewhere in
the log). A CPU keep-alive (`220` S2) can only gain through the Performance
cluster or the Metal driver's threads.

S1b runs the same thread and kernel only while a decode token waits in
`ds4_gpu_stream_expert_pread_pool_wait` for missing experts, in short bursts
back to back (`DS4_METAL_V41_DECODE_KEEPALIVE_BURST_US`, default 200,
calibrated from the fastest of the first three bursts). A 128-token decode at
2048 waits 3.8 times and 2.5 ms per token (the `--cache-stats` line
`decode keep-alive`), about 7% of the token. The same gate, 6 pairs per row.
The first run of a gate session that follows other work reads slow (29.4-30.2
t/s at 44 W) whatever the mode; it was always an `off` run, so a first pair
that follows other work is left out below, and the gate now starts with a
discarded warm-up run:

| Burst, threadgroups | off t/s | on t/s | GPU W off/on | on/off mean (95% CI) | pairs |
|---|---|---|---|---|---|
| 200 us, 1 | 31.8 | 32.0 | 47.2 / 47.5 | +0.56% (+0.12..+0.98) | 5 |
| 200 us, 8 | 31.8 | 32.0 | 47.3 / 47.6 | +0.55% (-0.75..+1.8) | 6 |
| 100 us, 1 | 31.7 | 31.7 | 47.2 / 47.2 | +0.26% (-0.64..+1.5) | 5 |
| 500 us, 1 | 31.7 | 31.9 | 47.4 / 47.3 | +0.38% (+0.28..+0.50) | 6 |

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1b keep-alive only while the decode waits on miss reads, 200 us bursts, one threadgroup, B only (`--b-env`) on one tree, thermal Heavy | 1 (12 pairs, 300 s preheat, 961-1054 MHz) | decode 2048 -0.0% (-0.2..+0.5), decode 8192 +0.1% (-0.1..+0.2) | GPU W median A 19.1, B 19.4; hit rates equal; bitwise | neutral at Heavy; with the Nominal gain, kept (default on) |

S2 is a CPU spinner: one thread at user-interactive QoS spins with
`yield` for the whole decode token and blocks between tokens
(`DS4_METAL_V41_DECODE_CPU_KEEPALIVE=1`, bitwise). The gate, after a
discarded warm-up run (its first pair also followed a slow first `off` run
and is left out):

| Spinner | decode t/s | GPU W | CPU W | Super cluster | Performance cluster |
|---|---|---|---|---|---|
| off | 31.8 | 47.0 | 7.8 | 4604 MHz, 95% | 2241 MHz, 45% |
| on | 31.7 | 47.3 | 12.9 | 4608 MHz, 100% | 1728 MHz, 42% |

On/off over the last 5 pairs: 0.994 0.994 0.995 0.998 0.997 (-0.4%).

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S2 CPU spinner for the whole decode token, B only (`--b-env`) on one tree, thermal Heavy | 1 (12 pairs, 300 s preheat, 854-1026 MHz) | decode 2048 -1.7% (-3.4..-0.6), decode 8192 -2.6% (-4.1..-1.2) | GPU W median A 16.5, B 15.5; bitwise | dropped |

Request-shaped sessions (task group 5). One server per configuration, the
same 20 requests in the same order: prompts of 1.5-10K tokens, answers of
238-1880 tokens (greedy, `ignore_eos`), idle gaps of 5-60 s, about 30
minutes, each session started from a cool machine. "Fans" means the owner's
`fanboost` daemon at 100% while a request runs: its lease is renewed every
2 s and lapses 10 s after the request ends. Request time is ttft plus the
answer's decode; the changes are paired by request, with a bootstrap 95% CI
over the 20 pairs:

| Configuration | to Heavy | Nominal / Moderate / Heavy s in requests | decode median | ttft median |
|---|---|---|---|---|
| base | 86 s | 79 / 318 / 540 | 26.70 | 24.1 s |
| fans | never | 758 / 142 / 0 | 27.60 | 24.2 s |
| keep-alive (S1b) | 104 s | 106 / 341 / 499 | 26.57 | 24.5 s |
| keep-alive and fans | never | 771 / 136 / 0 | 27.70 | 23.6 s |

| Against | Configuration | request time | decode | ttft |
|---|---|---|---|---|
| base | fans | +4.7% (+2.5..+6.9) | +3.9% (+2.6..+5.2) | +5.1% (+1.2..+8.9) |
| base | keep-alive | -1.4% (-3.2..+0.3) | -0.3% (-0.9..+0.2) | -2.4% (-5.5..+0.4) |
| base | keep-alive and fans | +3.8% (+1.3..+6.4) | +4.1% (+2.8..+5.5) | +3.0% (-1.1..+7.1) |
| fans | keep-alive and fans | -0.8% (-2.5..+0.4) | +0.2% (+0.0..+0.4) | -1.9% (-4.6..+0.2) |

Without fans the machine reaches Heavy inside the first request and stays
between Moderate and Heavy. With them it never reaches Heavy. The keep-alive
is idle during prefill by construction, so its ttft rows are the spread
between sessions (one session per configuration), which bounds what a single
session can resolve. Its decode effect under fans, +0.2%, matches the
Nominal gate. `--boost` turns on both: the fan hint is sent from
`ds4_gpu_begin_commands` at most every 2 s while the GPU has work. During a
10000-token prefill and 64-token decode the lease was never older than 2 s.

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| `220` default (no `--boost`, both levers off) against `main` (`ac350d8`) | 1 (20 pairs, `decode,append`, guards once, thermal Heavy, 935-1056 MHz) | decode 2048 +0.1% (-0.3..+0.5), decode 8192 +0.2% (-0.9..+0.7) | append +300 +0.5% (-0.1..+0.6), append +1500 +2.8% (-4.5..+13.4), prefill 5000 +0.4%; guards once: ttft 16896 +0.8%, decode 2500 +1.1%; GPU W A 20.8, B 20.4; bitwise | neutral, as expected: the default path is unchanged |

## Memory levers (2026-10-09, `225-mac-memory-evidence`)

Measurement only: the limits, a memory timeline of one run, the source of
the decode miss reads, and a curve of misses against cache size from a
replay of the selected expert ids.

**Limits.** `iogpu.wired_limit_mb` is 0 (system default); Metal recommends
107.52 GiB; `vm.user_wire_limit` is 108.8 GiB. Without a cache flag the
engine prints a 76.62 GiB cache target: the binding term is
`floor_GiB(7/8 x 107.52 - 8.07 GiB of context buffers) = 86 GiB` (model
plus cache), less 9.37 GiB of non-routed weights; 86% of the recommended size
(92.5 GiB) does not bind. Of the 76.62 GiB, 7.12 go to the prefill reserve
and 69.50 to 7498 dynamic slots, so the harness's `82GB` (74.88 GiB, 8078
slots) is above the automatic budget and about 4 GiB under the cap. The static
weights are locked only when they fit the same 86 GiB beside the cache
(9.37 + 82 GiB do not: "remain pageable to preserve runtime headroom"); the
automatic budget locks them.

**Timeline**, one bench run at the harness configuration (frontiers 5000 and
10000, 256 tokens each), `vm_stat` once a second, `footprint` every 3 s,
GiB:

| Phase | s | free | file-backed | wired | compressor occupied / stored | compressed in phase | swapouts | bench footprint | available (min) |
|---|---|---|---|---|---|---|---|---|---|
| prefill 5000 | 43 | 1.2 | 23.0 | 88.8 | 3.9 / 8.6 | 3.8 | 0 | 90 (peak) | 18.1 |
| decode 5000 | 9 | 1.1 | 23.5 | 88.8 | 3.8 / 8.5 | 0 | 0 | 83 | 19.0 |
| prefill 10000 | 43 | 1.2 | 24.3 | 88.8 | 4.6 / 9.9 | 10.7 | 0 | 90 | 19.4 |
| decode 10000 | 9 | 1.1 | 25.2 | 88.8 | 4.3 / 9.2 | 0 | 0 | 83 | 25.3 |
| after exit | | 74.9 | 34.6 | 3.9 | 3.8 / 8.7 | | | | 64.4 |

- **The engine's pages.** The bench owns no compressed or swapped page: its 82 GB are dirty `IOAccelerator` memory with 0.85 GB reclaimable. The compression during each prefill is other processes' memory, pushed out by the 7 GiB of explicit prefill buffers.
- **The prefill-only context buffers (about 7.7 GiB) stay resident through decode.** The footprint is 83 GB in decode against 90 at the prefill peak.
- **The real headroom is the file cache.** Free memory is about 1 GiB in every phase, and the file cache grows over the run.

**Miss source.** A scratch build of `main` logged every decode read (layer,
bytes, ms). One read is one expert, 9.5 MiB, median 0.70 ms:

| Run | reads | under 14 GB/s | 14-20 GB/s | over 20 GB/s (file cache) |
|---|---|---|---|---|
| `decode` 2048 + 8192, 256 tokens each | 2002 | 40% | 40% | 20% |
| `append` 5000/5300/6800 | 5076 | 38% | 34% | 28% |

**Miss curve.** The same build dumped the selected ids of every decode layer
and a cache snapshot (entries, route hotness, last use) at the start of each
decode segment. A CPU replay of the victim policy matches the measured hit
rate at 8078 slots exactly (decode 0.9821, append 0.9817, over 122868 and
300468 lookups; the harness's 0.90 also counts the prefill tails); extra
slots start empty:

| Slots | decode miss layers / token | append miss layers / token |
|---|---|---|
| 8078 | 3.91 | 4.05 |
| 8463 (+385) | 3.33 | 3.52 |
| 8848 (+770) | 3.07 | 3.05 |
| 9128 (+1050) | 3.07 | 2.81 |
| 9678 (+1600) | 3.07 | 2.45 |

Decode saturates at +770: what is left are first-time misses that no cache
size prevents.

**Ranking.** The expected decode gain is the miss-layer reduction divided by
the miss layers per token, times the miss share of a token (about 7%):

| Lever | Slots | Memory | decode | append | Note |
|---|---|---|---|---|---|
| `230` S1, the prefill reserve lent to the cache between sweeps | +770 | none beyond today's prefill peak | +1.5% | +1.7% | first |
| An explicit flag at the cap (`86GB` against `82GB`) | +420 | 4 GiB of file cache | +1.0% | +0.9% | no code, but it changes the fixed measurement configuration; the owner's call |
| `230` S2, the prefill-only context buffers lent too (with S1) | +1600 in total | none beyond the peak | +1.5% (saturated) | +2.8% | only after S1 is kept; pays on appends and long contexts |
| `iogpu.wired_limit_mb` | | | | | does not bind with an explicit flag. For the automatic budget to reach `82GB` + 770 slots, the recommended size would need about 122 GiB (`iogpu.wired_limit_mb` about 125000), leaving about 6 GiB for macOS on a box with 1 GiB free today. Not recommended |
| `240`, decode misses uncached | | returns the file cache the misses fill | about -0.8% | worse | the file cache serves 20-28% of today's miss reads at about half the drive's time. It pays only if the memory it returns becomes slots, so it is ranked last, after `230` |

## Expert cache growth after 225 (2026-10-09, `230-expert-cache-growth`)

The gate reads `225` (Memory levers):
- **S1 (lent reserve) is sized to the full 770 slots.** The box never goes above today's prefill peak (90 GB footprint, about 18 GiB available, no swapouts), and the curve gives decode 3.91 -> 3.07 miss layers per token, append 4.05 -> 3.05.
- **S2 (prefill-only context buffers) is admissible.** The buffers stay resident, not compressed, through decode, so lending them frees real memory; it still waits for S1 to be kept.

Hotness decay, screened on the `225` replay at 8078 slots before any run
(the snapshots carry hotness built at 16, so a longer run may drift):

| Decay interval (tokens) | 4 | 8 | 16 | 32 | 64 | 128 | 256 | never |
|---|---|---|---|---|---|---|---|---|
| decode miss layers / token | 3.99 | 3.99 | 3.91 | 3.77 | 3.62 | 3.63 | 3.66 | 3.66 |
| append miss layers / token | 4.07 | 4.07 | 4.05 | 3.99 | 3.91 | 3.84 | 3.68 | 4.41 |

The A/B therefore runs 64 and 128 against 16, instead of 8 and 32: 8 is worse
than 16 in the replay, and 32 sits too close to 16 for the harness to resolve.
`DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS` overrides the interval per
call. The decode-switch test is bitwise with it set to 16 and with it set to
1 (decay every token).

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| Hotness decay 128 against 16, B only (`--b-env`), `--cache-policy-change` | 1 (10 pairs, `decode,append`, thermal Heavy, 982-1018 MHz) | decode 2048 +0.6% (+0.4..+0.7), decode 8192 -0.5% (-1.0..+0.1) | first token after the 8192 prefill 1175 -> 378 ms (+128..+290%), prefill 5000 +1.1% (+0.3..+2.1), append +300 +0.1%, append +1500 +1.5%; decode hit rate 0.900 -> 0.913; reads per decode run 10.37 -> 9.56 GiB; bitwise | inconclusive on decode 8192: to repeat once, decode only, with a longer budget |
| Repeat, decode only | 1 (20 pairs, 300 s preheat, thermal Heavy, 951-1052 MHz) | decode 2048 +0.5% (+0.1..+0.7), decode 8192 -0.8% (-1.0..-0.5) | first token after the 8192 prefill 1290 -> 342 ms (+212..+292%); decode hit rate 0.900 -> 0.913; bitwise | not kept as the default: decode 8192 below zero in both runs. The override stays as a tool |

The trade is real: at an 8K context the first token comes about 0.95 s
sooner, while a 1000-token answer decodes about 0.3 s slower. The keep rule
judges decode alone, so the default stays 16; changing it is the owner's call.

The 64-against-16 run was refused by the harness preflight (GPU at 61 C
after the bitwise test) and was not repeated: in the replay 64 and 128 are
equal on decode, and 128 is better on append. The first-token gain comes
from experts that stay hot across the prefill sweep.

S1 lends the prefill reserve to the cache between sweeps:
- after a sweep frees its explicit buffers, one slab of 767 slots (7.12 GiB) is allocated, registered in the residency set, and its slots pushed on the free list, so decode misses fill it before evicting;
- before the next sweep, the engine drains, drops every entry in that slab, removes it from the residency set and releases it.

Measured with `DS4_METAL_CB_TIMES`:
- the allocation takes 190-215 ms with one slab and 272-286 ms with two;
- the release takes 10 ms with one slab and 39 ms with two.

All S1 tests passed: `make test`, `test-metal-ssd-experts`, `test-metal-command-memory`, `--stream-decode-queue-parity`, and a two-sweep bench run with 2 grows, 1 shrink and 0 fallbacks.

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 one lent slab of 767 slots between sweeps, against `8d58bc5` | 1 (20 pairs, `decode,append`, guards once, thermal Heavy, 933-1115 MHz) | decode 2048 +0.6% (+0.0..+1.8), decode 8192 +2.3% (-0.1..+3.0) | first token after the 8192 prefill 753 -> 1208 ms (-47.5..-15.0%), first token 2048 132 -> 222 ms (-42.6..+7.2%), append +300 +2.0% (+1.4..+2.3), append +1500 -10.8% (-21.2..+3.0), prefill 5000 +0.7%; guards once: ttft 16896 +0.1%, decode 2500 +1.1%; decode hit rate 0.900 -> 0.903; GPU W A 21.0, B 21.7; bitwise | dropped, code removed |

The decode gain is about half of what the replay predicts (+1.5%). The
first token pays for the allocation at the end of the sweep (about 200 ms)
and, after a long prefill, for the 767 entries the shrink drops. The tail of
a 1500-token append mixes both costs. Over 256 tokens the decode hit rate
moves only 0.3 points, because most of the lent slots are still empty when
the next sweep takes them back.

## External drive on APFS (2026-10-09, `250-external-apfs-evidence`)

The TB5 drive was reformatted from ExFAT to APFS on 2026-10-08. On this
macOS, ExFAT runs in user space (an FSKit extension) and APFS runs in the
kernel. The copy is now at `/Volumes/ExtSSD/sf-ds4-1flash/`.

The two probes (tasks 1.1 and 3.2) ran with the machine in light use, at
thermal pressure Nominal. The harness rows and the KV diagnostic ran later
the same day on an otherwise idle machine.

**Copy latency** (`missbench`, rebuilt in the scratchpad from the `145`
description):
- random layer and experts, read as decode reads them: 3 family ranges, 4
  pieces each aligned to 16 KiB, all 12 concurrent on GCD;
- `F_NOCACHE` and `F_RDAHEAD 0` on both files;
- 300 alternated iterations per cell.

"Internal done" and "copy done" are the medians of the moment each drive's
last piece lands. Two runs agreed within 1%; run 1, ms:

| Missing experts | Pieces from the copy | Wall median (p10, p90) | Internal done | Copy done |
|---|---|---|---|---|
| 1 | none (today) | 0.971 (0.935, 1.103) | 0.971 | |
| 1 | up 1/4 | 0.851 | 0.851 | 0.237 |
| 1 | up 2/4 | 0.790 | 0.790 | 0.351 |
| 1 | up 3/4 | 0.737 | 0.737 | 0.502 |
| 1 | up 4/4 (family) | 0.684 (0.641, 0.824) | 0.676 | 0.634 |
| 1 | 2 of 12, spread | 0.806 | 0.806 | 0.386 |
| 1 | 3 of 12, spread | 0.746 | 0.746 | 0.470 |
| 1 | 4 of 12, spread | 0.675 (0.640, 0.729) | 0.674 | 0.607 |
| 1 | 6 of 12, spread | 0.815 | 0.544 | 0.815 |
| 2 | none (today) | 1.722 | 1.722 | |
| 2 | up 4/4 | 1.206 | 1.206 | 1.068 |
| 2 | 4 of 12, spread | 1.189 | 1.189 | 1.056 |
| 2 | the second expert whole | 1.595 | 1.009 | 1.594 |
| 3 | none (today) | 2.471 | 2.471 | |
| 3 | up 4/4 | 1.727 | 1.727 | 1.555 |
| 3 | 4 of 12, spread | 1.697 | 1.697 | 1.522 |
| 3 | the third expert whole | 2.353 | 1.732 | 2.352 |

The rows left out (up 1/4 to 3/4, and 2-3 spread pieces, at 2 and 3
missing experts) fall between the rows shown, in the same pattern.

**The baseline check fails, and the old figure was the wrong one.** The
internal-only column reads 0.971 ms against `145`'s 0.772. `145`'s p10 of
0.335 ms for 9.49 MiB is 29.7 GB/s, twice the internal drive's peak. Part of
its reads came from the page cache: `F_NOCACHE` bypasses the cache, but it
does not evict pages already there. This run's p10 is 10.6 GB/s, the drive's
speed. The ExFAT split columns were compared against that optimistic
baseline.

**Was the floor the file system?** Mostly not:
- On APFS the copy delivers up's 2.9 MiB in 4 pieces at 0.634 ms. On ExFAT
  the family split measured 0.736 (p10 0.693).
- That is 4.6 GB/s, a bandwidth figure close to the enclosure's 6.4 GB/s
  cap, not a latency floor.
- One 0.73 MiB piece lands at 0.237 ms.

**D3 verdict per row.** The copy lands before the internal drive's
remaining pieces for up 1/4 to 4/4 and for 2-4 spread pieces, at every
count, so those splits shorten a miss. With 6 spread pieces or a whole
expert, the copy lands last.

The best rows (up 4/4, or 4 of 12 spread) take 30% off a miss read at 1, 2
and 3 missing experts: 0.97 -> 0.68, 1.72 -> 1.19 and 2.47 -> 1.70 ms.

**For `260`, the gate opens.** In decode, 20-28% of miss reads come from
the file cache (`225`) and gain nothing. On the rest, 30% of the 7% of a
token spent in `pread` puts the ceiling at about 1.5% of decode, before the
split's own costs. The harness decides.

**mmap from the copy** (`mapprobe`, scratchpad):
- one layer's routed up (384 experts, 1.11 GiB) is bound with
  `newBufferWithBytesNoCopy` straight from a `MAP_SHARED` mapping;
- a kernel reads it, either sequentially or expert by expert in a random
  permutation;
- cold means 0% resident by `mincore`; warm means `pread`-filled first,
  median of 7 dispatches.

| Source | State | Order | Wall ms | GPU ms |
|---|---|---|---|---|
| model (internal) | cold, 3 layers | rand, seq, rand | 123.7, 107.7, 109.0 | 3.3, 3.5, 3.4 |
| copy (ExtSSD) | cold, 3 layers | rand, seq, rand | 213.8, 210.3, 210.8 | 2.8, 3.4, 3.2 |
| model | warm | seq / rand | 8.2 / 6.9 | 3.1 / 2.0 |
| copy | warm | seq / rand | 7.4 / 6.8 | 2.6 / 2.0 |

What the table shows:
- **Warm, the two mappings are equal**, as `190` found on ExFAT with its own
  read kernel.
- **Cold, binding pages the layer in before the GPU starts, at each drive's
  speed:** the model at 9.4-10.9 GB/s, the copy at 5.5 GB/s.
- **Neither probe reproduces `190`'s 2x in the in-engine routed `up` stage.**
  That slowdown happened with the pages resident. Checking it on APFS needs
  the `190` port rerun with its stage profile, which was not done here.

**Note, deferred-decoder sweeps.** These sweeps (prompts from about 24.5K)
page each layer in through the model mapping: 3.64 GiB of experts, about
0.35 s at 10.5 GB/s. Paging up from the copy (1.11 GiB at 5.5 GB/s, 0.21 s)
alongside gate and down from the model (2.53 GiB, 0.24 s) would cut that to
about 0.24 s, a third less. It holds only if the two page-ins overlap and
the GPU reads the copy's resident pages as fast as the model's: the
standalone probe says yes, `190` in-engine said no, cause open. It stays a
note, not a proposal.

**With and without the copy, harness** (tasks 2.1 and 2.2):
- A and B are the same tree (`main` at `8e9a954` plus this change's
  documents); B adds `--b-env DS4_METAL_PREFILL_REPLICA=/Volumes/ExtSSD/...`.
- Kinds `cold,append,decode`, `--bitwise`, 3600 s, two invocations, 30 + 35
  pairs, 3 dropped by the clock check.
- Both started at Nominal and ran their timed rounds at Heavy (GPU median
  995 and 1013 MHz).
- Bitwise in both; hit rates equal.

Pooled, with the ExFAT figures of `180` (External SSD evidence after 170)
beside them. That run was on an older tree, before `200`-`230`:

| Metric | APFS gain | 95% CI | n | ExFAT (`180`) |
|---|---|---|---|---|
| ttft 2500 | +10.42% | +9.81..+11.43 | 12 | +10.16% |
| ttft 3500 | +19.73% | +16.72..+20.12 | 9 | +16.81% |
| ttft 5000 | +4.52% | +3.35..+5.91 | 10 | +4.58% |
| ttft 7500 | +12.77% | +11.95..+13.06 | 10 | +14.18% |
| ttft 10000 | +6.52% | +3.35..+11.44 | 8 | +15.26% |
| prefill 5000 | +4.03% | +2.70..+6.51 | 8 | +5.07% |
| append +300 | +0.41% | -1.04..+1.20 | 8 | +0.76% |
| append +1500 | +11.97% | +4.56..+37.69 | 8 | +17.08% |
| decode 2048 | -0.20% | -0.83..+0.13 | 8 | +1.08% |
| decode 8192 | -0.56% | -0.98..-0.26 | 8 | -1.94% |
| first token after 8192 | +40.43% | +26.09..+43.47 | 8 | 1300-1426 -> 180-190 ms |
| e2e (estimate) | +2.5%, +3.0% | | | +3.2% |

The first token after the 8192 frontier: medians of 1278 and 1237 ms
without the copy, 920 and 875 ms with it. On ExFAT the copy took it to
180-190 ms. Over 256 tokens after 8192 that is +1.9% and +2.5% (the two
invocations), against +7.5% on ExFAT. At the pooled figures the
break-even moves from about 1300 to about 1500 tokens of answer.

What moved and what did not:
- The sweep-bound shapes (2500, 3500, 5000, 7500) gain what they gained on
  ExFAT: the enclosure's bandwidth sets them, not the file system.
- 10000 and append +1500 read lower, but with 8 pairs and wide intervals.
- The steady decode cost at 8192 shrank from -1.9% to -0.6% and is still
  below zero.
- Most of the first-token gain after a long sweep is gone. The copy is
  opened with `F_NOCACHE` and `F_RDAHEAD 0` (`ds4.c`, replica check), so its
  reads do not fill the page cache. The cause is not traced, and the tree
  changed since `180`, so the file system is not proven to be it.

**Decode misses with the copy admitted** (task 2.2): single runs of the
decode shape with `DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY`, alternated,
two per mode. The 8192 segment has 970 miss layers in every run, the same
as on ExFAT.

| Run | `load_pread_avg`, 8192 segment | First token after 8192 |
|---|---|---|
| without, 1 | 0.710 ms | 1117 ms |
| with, 1 | 0.794 ms | 947 ms |
| without, 2 | 0.739 ms | 1149 ms |
| with, 2 | 0.805 ms | 1025 ms |

The misses read only the model file in both modes, yet take about
0.08 ms more each with the copy admitted. That is 970 x 0.08 ms over
256 tokens, about 0.3 ms of a 44 ms token (0.7%), the size of the harness
figure. `180` saw the same direction on ExFAT (0.76 against 0.73 ms).
Still open: what the copy leaves behind that slows the internal drive's
later reads.

**KV cache on the APFS drive** (task 3.1), `160`'s method:
- the server with the copy admitted in both arms, `--ctx 32768
  --kv-disk-space-mb 4096`;
- only `--kv-disk-dir` differs: `~/.sf/ds4-1flash/kv-bench250` against
  `/Volumes/ExtSSD/sf-ds4-1flash/kv-bench250`;
- ABBA order, `serve_concurrency_bench.py` at concurrency 1, 4096-token
  prompts, 256 tokens;
- cold: 2 fresh-nonce requests per block, a restart per block;
- hit: the shared prompt, a restart before every request, 8 `kv cache hit`
  lines per arm.

| Figure | Internal | APFS drive | ExFAT drive (`160`) |
|---|---|---|---|
| Checkpoint stores, median size / save | 36.6 MiB / 22.5 ms (max 39.4) | 36.5 MiB / 16.0 ms (max 32.6) | 36.5 MiB / 21.9 ms |
| Disk hits, median load | 9.8 ms | 13.6 ms | 16.4 ms |
| cold, E2EL median | 31.5 s | 34.3 s | |
| hit, E2EL median | 31.1 s | 30.5 s | |

Request times move by more than 10% between runs of the same arm, as in
`160`, so the end-to-end figures are noise. The work moved is measured
directly:
- a store on the APFS drive takes 6.5 ms less than on the internal one;
- a load takes 3.8 ms more.

At 1-2 stores and at most one load per request, the drive costs nothing,
and the `160` placement stands.

**The same tree with the copy on ExFAT** (2026-10-09, evening):
- The drive was reformatted to ExFAT after the APFS rows, the GGUF copied
  and `cmp`-checked, and the harness rerun on the same tree and the same
  kinds.
- Two invocations, 31 + 36 pairs, bitwise, timed at Heavy.
- Pooled:

| Metric | APFS | ExFAT, same tree | ExFAT 95% CI |
|---|---|---|---|
| ttft 2500 | +10.42% | +10.20% | +9.64..+10.44 |
| ttft 3500 | +19.73% | +19.67% | +15.89..+21.32 |
| ttft 5000 | +4.52% | +4.71% | +4.09..+5.13 |
| ttft 7500 | +12.77% | +13.18% | +9.76..+14.30 |
| ttft 10000 | +6.52% | +12.90% | +10.86..+15.04 |
| prefill 5000 | +4.03% | +5.21% | +3.65..+5.41 |
| append +300 | +0.41% | +0.90% | -0.09..+1.56 |
| append +1500 | +11.97% | +16.37% | +10.77..+42.05 |
| decode 2048 | -0.20% | -0.35% | -2.31..+1.14 |
| decode 8192 | -0.56% | -2.32% | -4.13..-0.57 |
| first token after 8192 | 1237-1278 -> 875-920 ms | 1140-1350 -> 180-200 ms | |
| e2e (estimate) | +2.5%, +3.0% | +3.3%, +2.7% | |

The `180` ExFAT figures reproduce on the current tree, so the file system
causes the differences, not the tree:
- ExFAT is ahead on the first token after a long sweep (0.7 s), ttft 10000
  and append +1500.
- APFS is ahead on steady decode at 8192 (1.8 points).
- The sweep-bound shapes are equal.

Decode misses, single runs as in task 2.2, 8192 segment (970 miss layers
in every run):

| Run | `load_pread_avg`, APFS | `load_pread_avg`, ExFAT |
|---|---|---|
| without, 1 / 2 | 0.710 / 0.739 ms | 0.719 / 0.714 ms |
| with, 1 / 2 | 0.794 / 0.805 ms | 0.709 / 0.772 ms |

On ExFAT the misses' extra cost with the copy admitted is smaller and
noisier. It does not explain the 1.8 points.

**Why the first token differs** (2026-10-10). A residency probe
(`residency`, scratchpad) sampled every 100 ms during single runs of the
decode shape:
- `mincore` over the 8.79 GiB of decode statics in the model file;
- the routed up of layers 0, 10, 20 and 30 in the copy;
- the system's page-in count.

| Run, 8192 segment | Statics minimum | Copy up resident | Page-ins | First token after 8192 |
|---|---|---|---|---|
| no copy (ExFAT session, 2 runs) | 5.72, 6.97 GiB | | 1.82 M, 1.29 M | 2365, 1029 ms |
| copy on ExFAT (2 runs) | 8.49, 8.27 GiB | 0.00-0.03 GiB | 0.56 M, 0.60 M | 248, 245 ms |
| copy on APFS | 8.09 GiB | 0.72 of 4.44 GiB | 1.61 M | 477 ms |
| no copy (APFS session) | 6.60 GiB | | 1.87 M | 929 ms |

The explicit prefill buffers read through descriptors with `F_NOCACHE`, so
neither drive's reads should stay in the page cache. On APFS they do, when
a read does not start on a 16 KiB page (`nocacheprobe2`, 20 routed-up
ranges, each evicted first):
- as the engine addresses them (every 3041280 bytes): 26% of the pages stay;
- with the partial first page read on its own: none;
- with an unaligned end only: none.

The internal drive is APFS too. Its reads fill the cache during a sweep and
push the statics out, and the first token pages them back: `200`'s
untraced eviction. With the copy on ExFAT, whose user-space file system
leaves nothing behind, the third of the reads that moves there stops
leaking. With the copy on APFS it still leaks. `268` (open) reads the
partial first page on its own.

KV cache on the ExFAT drive, the same method as task 3.1:
- a store takes 32.8 ms against 20.9 internal;
- a load takes 9.1 ms against 8.9.

At 1-2 stores per request that is about 10-25 ms a request: noise, but in
the other direction from APFS.

## Decode misses split across drives after 250 (2026-10-10, `260-dual-drive-split-retune`)

`145` read routed up of a decode miss from the copy and measured -1.7%.
Reading the code showed it had tested one variant:
- the decode miss path (`ds4_gpu_stream_expert_cache_begin_selected_load`)
  advises each family range with `F_RDADVISE` on the model's cached
  descriptor, then hands the pool three whole-family reads;
- the 4-piece split only applies in `ds4_gpu_stream_expert_pread_tasks`,
  which this path skips (3.3 tasks per dispatch in the summary);
- `145` moved up's `pread` to the copy but left its advice on the model.

`260` added two switches, read per load and bitwise by construction
(`make test-deepseek41-decode-switch`, 65 exact tokens at prefixes 511 and
2047):
- `DS4_METAL_V41_DECODE_PIECES=1` splits each family of a miss into
  `PREAD_SPLIT` pieces;
- `DS4_METAL_V41_DECODE_REPLICA_UP=1` reads routed up from the copy, through
  a second, cached descriptor, with its advice on the copy.

**Probes** (scratchpad):
- Each sample is evicted first with `msync(MS_INVALIDATE)`. Without that,
  the internal side read partly from the page cache: a p10 of 0.37 ms for
  9.5 MiB.
- `missbench`: 12 uncached pieces at once.
- `enginebench`: the engine's path, with cached descriptors and serial
  advice.
- Two runs each, agreeing within 1%. One missing expert, ms:

| Mode | ExFAT | APFS |
|---|---|---|
| `missbench` internal only | 0.963 | 0.958 |
| `missbench` up 4/4 from the copy | 0.673 | 0.672 |
| `enginebench` today | 0.981 | 0.959 |
| `enginebench` 145 S1 (advice on the model) | 0.964 | 0.956 |
| `enginebench` up from the copy, advice on the copy | 0.732 | 0.727 |
| `enginebench` pieces, model only | 0.952 | 0.947 |
| `enginebench` advice in the tasks / no advice | | 0.961 / 0.951 |

The file system does not change these reads. In isolation, up from the
copy takes 25% off a miss; pieces alone take 3%.

**In the engine** (single runs, decode shape, 256 tokens, 8192 segment,
970 miss layers, ExFAT):

| Mode | prepare | pread | sum | last landing (model / copy) |
|---|---|---|---|---|
| off | 0.404 | 0.732 | 1.136 ms | |
| up | 0.487 | 0.615 | 1.102 ms | 661 / 364 |
| pieces | 0.468 | 0.699 | 1.167 ms | |
| both | 0.522 | 0.580 | 1.102 ms | 719 / 306 |

The read shrinks as the probe says, but preparation grows:
- `F_RDADVISE` costs 0.108-0.140 ms per call in the engine, against 0.045
  in the probe;
- it grows when the copy or the pieces add requests.

The net is 3% of a miss layer, about 0.3% of a token.

**Harness** (`decode,append`, bitwise, 3600 s, the copy admitted on both
sides, A = the same tree with the switches off):

| B | FS | decode 2048 | decode 8192 | append +300 | append +1500 |
|---|---|---|---|---|---|
| up | ExFAT | +0.2% (-0.7..+1.4) | +0.3% (-0.4..+1.4) | +0.9% (+0.7..+1.1) | -0.1% |
| both | ExFAT | +0.2% (-0.6..+0.8) | +0.2% (-0.3..+0.6) | +0.8% (+0.6..+1.0) | +1.2% |
| pieces | ExFAT | -0.2% (-1.3..+2.8) | -0.7% (-1.0..+0.3) | +0.3% | +0.3% |
| up | APFS | +0.1% (-0.8..+6.2) | +0.0% (-0.9..+1.3) | +0.9% (+0.4..+1.5) | +5.3% (-2.2..+7.2) |

No step meets the keep rule (a decode CI above zero). The switches and the
second descriptor are not landed. During the first APFS single run with up
from the copy, the drive dropped. The miss read failed, and the engine
stopped decode with an error.

## Replica check stamp (2026-10-10, `265-replica-check-stamp`)

The `140` check compares the header and 43.51 GiB of routed up at every
engine open. `265` records a pass in an extended attribute on the copy and
skips the comparison while both files' device, inode, size and mtime match.

Two consecutive CLI opens (`-n 1 -p "Hi"`, `--ctx 4096`), the copy on the
TB5 drive as APFS, wall time:

| Tree | First open | Second open |
|---|---|---|
| `main` | 13.07 s (compared in 6.7 s) | 10.86 s (compared in 6.7 s) |
| `265` | 10.88 s (compared in 6.7 s, stamped) | 4.14 s (stamp matches, comparison skipped) |

The fixture cases (`make test`) cover the rest:
- the stamp is written after a pass;
- a byte changed with its mtime restored is admitted by the stamp;
- the forced check refuses it and removes the stamp;
- a new mtime compares again and restamps;
- a truncated copy is refused and unstamped.

## Uncached reads from a page boundary (2026-10-10, `268-aligned-uncached-reads`)

`250` traced the first token after a long sweep to the page cache. The
explicit prefill buffers read through `F_NOCACHE` descriptors, but on APFS a
read that does not start on a 16 KiB page leaves part of its range cached.
Every routed expert starts at `family_offset + e * 3041280` (or `3870720`),
so almost every run of experts starts mid-page.

`nocacheprobe2` (scratchpad), the internal drive. Each variant reads 20 random
routed-up ranges; every range is evicted first (`msync(MS_INVALIDATE)`) and
counted after the read by `mincore`:

| Read | Pages left in the cache |
|---|---|
| as the engine addresses it | 982 of 3731 |
| partial first page alone, then from the page boundary, partial last page alone | 0 of 3731 |
| page-aligned start, unaligned end | 0 of 3717 |
| unaligned start, page-aligned end | 976 of 3713 |
| page-aligned start, destination off by 2 KiB | 2419 of 3699 |

Only the start matters, in the file and in memory. Every expert tensor
starts on 16 KiB, and the slot buffers are page-aligned. A read from a page
boundary therefore lands on one in memory too.

`268` changes `ds41_prefill_expert_pread`, which every uncached read goes
through (explicit buffers from the model and from the copy, and the replica
check). The partial first page is read on its own, so the rest starts on a
page. Output is bitwise identical: the same bytes land at the same
addresses.

**Residency runs**: the decode shape, `-n 32`, `main` and `268` alternated,
with the residency probe on the statics. 8192 segment:

| Run | Prefill 8192 | First token | Page-ins | Statics minimum |
|---|---|---|---|---|
| `main`, internal only (2 runs) | 341, 312 tok/s | 984, 725 ms | 1.72 M | 6.64 GiB |
| `268`, internal only (2 runs) | 574, 532 tok/s | 102, 353 ms | 0.14 M | 8.01 GiB |
| `main`, copy on APFS (2 runs) | 354, 348 tok/s | 811, 584 ms | 1.75 M | 7.34 GiB |
| `268`, copy on APFS (2 runs) | 457, 432 tok/s | 122, 269 ms | 0.14 M | 8.39 GiB |

With `268` the copy's pages stop growing in the cache: 0.72 -> 0.50 GiB,
left over from the run before, against 0.75 -> 1.02 GiB with `main`. The
2048 segment depends on the page cache that the previous process left
behind, so single runs cannot judge it.

**Requests after a full memory** (internal only, two repetitions): an 8192
prompt and 64 tokens, then two appends of 1100 tokens, each a sweep, with 64
tokens after each:

| | `main` | `268` |
|---|---|---|
| prefill, first / second append | 135-146 / 119-129 tok/s | 168-169 / 160-161 tok/s |
| first token, first / second append | 177-240 / 539-597 ms | 105-137 / 132-139 ms |

Appends under 1024 tokens run token by token: the warm minimum of
`ds41_prefill_count` with the cache at least half full. They read nothing
uncached, and `268` leaves them equal (1000-token appends: 24-25 tok/s,
40-48 ms on both).

**Harness**, `cold,append,decode`, `--bitwise`, 3600 s, A = `main`,
B = `268`:

| Metric | internal only | copy on APFS (`--env` on both) |
|---|---|---|
| pairs, thermal | 38, Heavy | 32, Heavy/Moderate |
| first token 8192 | 1230 -> 150 ms | 1049 -> 132 ms |
| first token 10000 | 295 -> 110 ms | 193 -> 123 ms |
| ttft 10000 | +5.7% (+2.9..+7.4) | +2.2% (+0.8..+4.7) |
| append +1500 | +12.5% (+10.0..+29.6) | +16.6% (+14.5..+18.3) |
| prefill 5000 | +0.5% (-2.8..+3.0) | +2.3% (+0.2..+3.4) |
| decode 2048 | +3.3% (-0.0..+8.4) | +2.3% (-1.4..+6.4) |
| decode 8192 | -0.6% (-16.0..+0.3) | -1.2% (-1.8..-0.7) |
| other rows | within 0.6%, CIs across zero | within 1.3%, CIs across zero |
| e2e (estimate) | +1.0% | +1.1% |

The keep rule asks for a gain on first token 8192, ttft 10000 or append +1500
with its CI above zero, and no headline below -0.2% with its CI below zero.
One row fails it: decode 8192 with the copy. The follow-up traces that row to
the GPU clock, not to the reads, and the change is kept.

**Decode after 8192, follow-up** (copy on both builds):
- Single runs, `--frontiers 8192 -n 2500`, timing summary, alternated.
  - Misses and their bytes are equal: 9985 misses, hit rate 0.984. The greedy
    output repeats, so this shape is kinder than a real answer.
  - Decode miss wait totals: 67.0 and 67.5 s for `main`, 67.4 and 68.0 s for
    `268`.
  - Steady rate: 32.12 and 31.73 tok/s for `main`, 31.78 and 31.54 for `268`.
- Harness `--kinds decode`, 1800 s, 14 pairs, bitwise:
  - decode 2048 +0.0% (-0.5..+0.6);
  - decode 8192 -1.6% (-2.1..-0.7);
  - first token 8192 844 -> 150 ms.
- The same harness's GPU samples (`gpu.json`) for the last 9 s of each run,
  the decode 8192 window, median of 14 runs per build:
  - `main` runs at 1099 MHz and `268` at 1077 MHz (-2.0%);
  - in the 6 s before that window, the lowest GPU activity is 38% against
    83%, and the GPU is at 71.4 against 72.8 C.

  `main`'s first token leaves the GPU waiting about 0.7 s for the statics. The
  GPU cools, and the next 256 tokens run at a higher clock.
- Harness `--kinds guard-decode` (8192, then 2500 tokens), 2700 s, 10 pairs,
  Heavy, bitwise: guard decode -0.1% (-0.4..+0.4), first token 311 / 317 ms.
  Starting at 8192 with no 2048 segment, `main` does not pause either, and
  the clock is equal through the decode: 1027/1024 MHz in its first 10 s,
  1012/1009 in the next 30 s, 1012/1012 after that.

After the 2048 segment, the first token and 255 more take 10.94 s with
`main` and 10.51 s with `268`.

## External drive after 268 (2026-10-10, README remeasure)

The README's second-drive table rerun on `main` at `1c052a0`, the method of
`250` (External drive on APFS): A and B the same tree, B adds
`--b-env DS4_METAL_PREFILL_REPLICA=/Volumes/ExtSSD/...`, kinds
`cold,append,decode`, `--bitwise`, 3600 s, two invocations, 40 + 38 pairs,
none dropped, thermal Heavy (GPU medians 1073 and 1063 MHz), hit rates equal.

| Metric | Gain | 95% CI | n | `250` (APFS, `8e9a954`) |
|---|---|---|---|---|
| ttft 2500 | +7.44% | +6.91..+7.90 | 12 | +10.42% |
| ttft 3500 | +7.93% | +6.72..+8.25 | 12 | +19.73% |
| ttft 5000 | +1.28% | +0.70..+2.02 | 12 | +4.52% |
| ttft 7500 | +4.79% | +4.43..+5.30 | 12 | +12.77% |
| ttft 10000 | +7.86% | +6.76..+9.02 | 12 | +6.52% |
| prefill 5000 | +2.43% | +1.69..+3.60 | 10 | +4.03% |
| append +300 | +0.53% | -0.04..+0.94 | 10 | +0.41% |
| append +1500 | +13.92% | +13.64..+25.35 | 10 | +11.97% |
| decode 2048 | -0.68% | -2.84..+0.12 | 8 | -0.20% |
| decode 8192 | +0.00% | -0.46..+1.00 | 8 | -0.56% |
| first token after 8192 | 124/132 and 127/136 ms (A/B medians) | | 8 | 1237-1278 -> 875-920 ms |
| 256 tokens after 8192, first included | -0.19% | | 8 | +1.9%, +2.5% |
| e2e (estimate) | +1.8%, +1.3% | | | +2.5%, +3.0% |

Second invocation's medians, A / B: ttft 2500 30.1 / 28.0 s, 3500 13.5 / 12.4,
5000 51.1 / 50.0, 7500 19.4 / 18.5, 10000 27.1 / 25.2, append +300 12.3 /
12.3, append +1500 7.41 / 6.51, decode 2048 24.0 / 23.6, decode 8192 23.9 /
23.9 tokens/s.

The first-token and steady-decode costs of the copy are gone, as `268`
predicted. The sweep gains are smaller. Against `250`, the internal-only
column is faster (3500 13.7 -> 13.5 s, 7500 20.0 -> 19.4, append +1500
10.0 -> 7.41) and the copy column is slower on 3500 and 7500 (11.4 -> 12.4,
17.8 -> 18.5). Not traced; one candidate is that before `265` every B run
compared 43.51 GiB of routed up in both files at engine open, and before
`268` about a quarter of those reads stayed in the page cache for the run
that followed.

## `--boost` in a short sweep (2026-10-10)

The README's ds4 table got a `--boost` column (bench sweep 2048-32768, two
runs). Against the plain column, measured 3.5 h earlier, it read +4.7% and
+6.6% on prefill to 16384 and 32768, -7.0% on the first 2048 tokens and about
-1% at 8192. `fanboost status` every 2 s: plain, the chip reached 100.9 °C with
the fans at 3136 rpm; `--boost`, fans at their maximum throughout (5321/5708
rpm or more), chip 92-95 °C.

The first-2048 row is run position: the first run after an idle period reads
198-200 tokens/s, a run that follows another 174-176, with or without the flag.

Controlled rerun of the first three frontiers (`--ctx-max 8192`,
`--ctx-alloc 32897`): before every run `fanboost max` until the chip was at
most 43 °C (floor 38.7 °C after 60 s at full fans, plus 4), then release and
wait for the Apple curve; one discarded warm-up, then P B F F B P P B F
(P plain, B `--boost`, F `--boost` with `DS4_METAL_V41_DECODE_KEEPALIVE=0`);
mactop every second.

| Metric | P (3 runs, sd) | B | F |
|---|---|---|---|
| prefill 2048 | 173.7 (1.6) | -0.4% | +0.2% |
| prefill +2048 to 4096 | 224.3 (1.5) | +0.5% | +0.7% |
| prefill +4096 to 8192 | 396.6 (0.7) | +0.2% | -0.0% |
| steady decode 2048 | 29.76 (0.07) | +0.4% | -0.3% |
| steady decode 4096 | 30.27 (0.20) | +0.4% | +0.1% |
| steady decode 8192 | 29.16 (0.04) | +0.2% | -0.0% |

Every run stayed at thermal pressure Nominal, GPU median 1486-1538 MHz. The
chip peaked at 95.3-95.6 °C plain and 79.3-81.5 °C with the fans. In the first
45 s of a sweep the fans lower the chip by 15 °C and change nothing; the
`--boost` column's -1% at 8192 is run-to-run noise (a plain full sweep the same
evening read 401.8 there, `--boost` 398.7 and 398.9). This shorter sweep reads
about 1.5% lower at 8192 in all three arms (plain 396.6), for a reason not
traced. The keep-alive makes no difference at Nominal in this shape.

## README sweep protocol (2026-10-11)

The first `readme_bench.py sweep` (00:28-01:14, `main` at `fa51b38`) rotated
all five columns in one sequence, ds4 included: ds4, sf, sf `--boost`, copy,
copy `--boost`, then reversed. Every run started at thermal pressure Nominal
and at most 47.4 °C. Two sf runs out of three followed a ds4 run, and both
lost on the first frontier: 165.3 and 167.1 tokens/s on the first 2048 tokens
against 175.9 for the sf run that followed `--boost`, first token there 242
and 231 ms against 152. The ds4 run that followed another ds4 run read 122.4
against 129.6 and 129.3.

Follow-up, same cool-down, thermal pressure from `notifyutil -g
com.apple.system.thermalpressurelevel` every 2 s, page-cache residency of
the GGUF (`mincore` over a read-only mapping) after every run:

| Run | Before it | prefill 2048 | first token by frontier, ms | resident after |
|---|---|---|---|---|
| sf, mactop | sf (harness shapes) | 179.4 | 190 103 133 109 138 | 20.5 GiB |
| sf | sf | 174.4 | 114 106 107 102 122 | 20.8 GiB |
| sf | sf | 175.0 | 106 130 114 139 137 | 20.5 GiB |
| sf, mactop | sf | 174.3 | 110 115 110 121 120 | 20.4 GiB |
| ds4 | sf | 129.4 | 2089 1999 2028 2174 2686 | 33.3 GiB |
| sf | ds4 | 168.1 | 256 139 149 188 209 | 20.5 GiB |
| sf | sf | 175.6 | 185 176 146 207 202 | 20.6 GiB |
| sf, mactop + `fanboost status` | sf | 174.7 | 184 148 159 161 207 | 20.7 GiB |
| sf | sf | 175.5 | 148 147 156 204 188 | 20.7 GiB |
| sf | sf | 175.6 | 147 152 145 188 204 | 20.7 GiB |
| sf, mactop + `fanboost status` | sf | 175.7 | 149 177 153 189 196 | 20.7 GiB |

- A ds4 sweep leaves 12.8 GiB more of the GGUF in the page cache than an sf
  sweep: its prefill reads still leak the part `268` fixed here. The next run
  of either build loses 4-6% on the first 2048 tokens. The sf run after
  ds4 also went to Moderate for 36 s and Heavy for 4 s although it started
  Nominal at 43.6 °C. So `readme_bench.py` now measures one block per build,
  ds4 first, each after a discarded warm-up of its own build.
- mactop and `fanboost status` sampling change nothing.
- The first token moved from 102-139 ms to 146-207 ms after the ds4 run and
  stayed there for the following sf runs, with the same residency. sf reads
  experts uncached, so pages a ds4 run evicted do not come back; the first
  token then depends on which expert pages earlier processes left in the
  page cache, and three-run medians of it move by tens of milliseconds.
  Against ds4's 2-3 s the comparison holds; between sf columns it is noise.
- ds4 runs 164 s and spends about its last 30 s at Heavy (19-27 of 126-132
  mactop samples; 16 of 82 `notifyutil` samples in the follow-up), which is
  its 32768 frontier: 402-431 tokens/s
  there against 499-524 on 2026-10-10, when the runs were 180 s apart with no
  cool-down and the thermal state was not recorded. sf finishes in 90-95 s at
  Nominal.

The sweep with one block per build (03:15-04:04, data in
`speed-bench/readme-20261011/sweep`) gives the README tables. The sf
warm-up right after the ds4 block read 166.5 tokens/s on the first 2048
tokens and was discarded; the three measured plain sf runs read 175.2-175.9,
the three ds4 runs 119.0-123.0. The worst spread of any column, first token
aside, is 4.9% (sf, steady decode 8192); `--boost` 2.0%.

## DS4_* switches classified and reported (2026-10-11, `280-env-snapshot-and-check`)

**Inventory.** The whole-string `"DS4_[A-Z0-9_]+"` literals in `ds4*.c`,
`ds4*.m` and `tests/*.c` name 594 distinct strings. 73 are not variables this
build reads, and `tests/env_check.pl` leaves them out with the reason:
- 71 `DS4_ROCM_*` names passed first to `glm_graph_env_present`/`_value`,
  which discards that argument;
- `DS4_IMAGE_`, the prefix of the server's image marker text;
- `DS4_METAL_HAS_TENSOR`, a macro of the Metal library source.

Four `DS4_ROCM_*` names are read for real (the layer and decode stage
profiles, through `metal_graph_stage_profile_enabled_for_layer`) and are
classified. That left 521 variables. A reachability pass then removed 20 whose
every read was unreachable, with the code only they guarded:
- one set only by `ds4_test` (`DS4_METAL_DISABLE_STREAMING_COLD_DECODE_PREFILL`);
- six `DS4_CUDA_*` CLI switches of a greedy look-ahead that never produced a
  token, and `DS4_CUDA_GREEDY_TOP1`, whose two arms were the same calls;
- the M5 HC-mix `cluster2` switch (it needed `n == 16384`; V4.1 projects
  20480, so `make test-deepseek41-decode-switch` passed on a no-op);
- eleven switches of kernels that needed 256 experts of width 4096 or
  `hc_dim == 16384`: the pre-M5 MXFP4 fixed-route decode, the M5 IQ2 pair
  pack2, the fused HC norm/mix producers, the concurrent full FFN and the
  pre-M5 Q2 split schedule.

`ds4_env.def` holds 501 lines. Code that a test still reaches (256-expert
router fixtures, the TP MXFP4 static kernels, the 8-expert IQ2 cached path) and
the pipeline and CPU-reference paths stay.

**S1, a snapshot read once per process, against `main`** (`decode,append,cold-5000`,
`--bitwise`, 3600 s, thermal Heavy). `getenv` went through a force-included
header to a copy of the `DS4_*` entries, taken once. Two invocations (974-1060
and 1046-1103 MHz), 26 pairs each, bitwise, pooled with `ab_pool.py`:

| Metric | Gain | 95% CI | n |
|---|---|---|---|
| decode 2048 | +0.13% | -0.91..+0.40 | 20 |
| decode 8192 | -0.29% | -0.61..-0.11 | 20 |
| append +300 | +0.29% | -0.08..+0.45 | 16 |
| append +1500 | -0.32% | -1.77..+0.37 | 16 |
| prefill 5000 | -0.02% | -2.31..+1.05 | 16 |
| ttft 5000 | -0.22% | -0.57..+0.34 | 16 |

The `130` profile had `getenv` at 0.5% of decode on the main thread; no gain
shows end to end, so the snapshot was dropped and switches keep reading the
live environment. The decode 8192 interval is below zero although a lookup
with nothing set got shorter (both go through a symbol stub): more likely code
layout than a cost of the lookup.

**S2, classification, check, report and the cuts, against S1**
(`decode,append`, `--bitwise`, 1800 s, thermal Heavy, 1083-1205 MHz), 12
pairs, bitwise; no interval wholly below zero:

| Metric | Gain | 95% CI |
|---|---|---|
| decode 2048 | -0.5% | -3.8..+1.8 |
| decode 8192 | -0.2% | -1.6..+1.1 |
| append +300 | -0.0% | -0.2..+0.4 |
| append +1500 | +0.1% | -0.7..+2.4 |

**The change against `main`** (S1 dropped: classification, check, report and
the cuts; `decode,append,cold-5000`, `--bitwise`, 3600 s, thermal Heavy,
1062-1261 MHz), 26 pairs, bitwise; no headline interval wholly below zero:

| Metric | Gain | 95% CI |
|---|---|---|
| decode 2048 | -0.7% | -1.5..+0.8 |
| decode 8192 | -0.1% | -0.5..+0.3 |
| append +300 | +0.1% | +0.0..+0.6 |
| append +1500 | +0.0% | -0.5..+0.2 |
| ttft 5000 | -0.1% | -0.6..+0.0 |
| e2e (estimate) | -0.3% | - |

The detail metric `first token 5000 ms` read -0.9% (-1.7..-0.4), 0.4 ms on
46 ms; the S1 invocations read it at +0.8% and -0.8% between builds whose
token path differs no more than this one's. The change claims no speed, so
it adds no Segment 1 row.

## Expert cache above the cap (2026-10-11, `270-max-performance-one-mac`)

**Limit and read-back.** With `iogpu.wired_limit_mb=118000` Metal reports
`recommendedMaxWorkingSetSize` 118000 MiB (115.23 GiB), the sysctl value
exactly. `90GB` at `--ctx-alloc 262144` opens uncapped: 82.88 GiB dynamic,
8941 slots, context buffers 10625.87 MiB; the cap is
`floor_GiB(7/8 x 115.23 - 10.38) = 90`. Under the system limit (107.52 GiB)
`90GB` at 32K is capped to 86, and the harness stops on the `capped to` line
with exit 2.

The limit each value needs is `(C + context buffers) x 8/7 + 0.5` GiB, in MiB
rounded up to the next 100 (the 0.5 GiB keeps the floor from cutting the
flag):

| ctx | context buffers | W for 82 / 86 / 88 / 90 GB (MiB) | cap at W 118000 | macOS keeps at 90 GB |
|---|---|---|---|---|
| 32K | 7.89 GiB | 105800 / 110400 / 112800 / 115100 | 92 GiB | 20.74 GiB |
| 256K | 10.38 GiB | 108700 / 113400 / 115700 / 118000 | 90 GiB | 18.25 GiB |
| 1M | 18.92 GiB | 118700 / 123300 / 125700 / 128000 | 81 GiB | 9.71 GiB |

**Replay.** The `225` id dumps replayed at the slot count of each flag
(107.88 slots per GiB of dynamic cache, after the 7.12 GiB prefill reserve);
8078 reproduces `225`:

| Flag | Slots | decode miss layers / token | append miss layers / token |
|---|---|---|---|
| 82GB | 8078 | 3.91 | 4.05 |
| 86GB | 8509 | 3.28 | 3.46 |
| 88GB | 8725 | 3.10 | 3.19 |
| 90GB | 8941 | 3.07 | 2.96 |

No candidate replays identical to the next smaller one on both kinds (88 to
90 still moves append), so all three run.

**Harness check.** `--b-cache 82GB --kinds decode --bitwise`, an A/A at
W 118000 (1800 s, 14 pairs, thermal Heavy to Nominal, 1007-1617 MHz):
bitwise; decode 2048 -0.1% (-1.4..+1.2), decode 8192 -0.2% (-0.5..+0.8).

**The user wire limit.** The first `86GB` A/B stopped after 678 s, at
thermal Heavy:
- correctness FAIL: append, frontier 5000, token index 11, in one of three B
  append runs;
- in that run the cache's mlock failed with EAGAIN after 78.54 of 78.88 GiB;
- the engine capped the cache, released a margin and ran with 7619 slots,
  fewer than `82GB`'s 8078 (hit rate 0.487 at frontier 5000, mailbox 617
  hits and 63 fallbacks);
- the other two B runs were token-identical to A.

The limit is `vm.global_user_wire_limit`:
- 116823110451 bytes (108.8 GiB), that is 128 GiB less
  `vm.global_no_user_wire_amount` (19.2 GiB);
- an mlock fails when it would take every wired page past it, the GPU's
  included.

`ds41_prefill_seed` fills the cache during the first prefill, one slot and
one mlock at a time. The prefill's explicit expert buffers and its scratch
are wired then.

Single bench runs at `--ctx-alloc 262144` with the copy, wired memory from
`vm_stat` every second:

| Run | Locked at open | Cache | mlock | Peak wired |
|---|---|---|---|---|
| 86GB, prompts 5000 then 10000, 256 tokens | no | 8509 slots | ok | 109.75 GiB (the 10000 prefill, cache already locked) |
| 86GB, first prompt 16896, 16 tokens | no | 8509 slots | ok | 105.39 GiB |
| 88GB, first prompt 16896 | no | 8725 slots | ok | 102.17 GiB |
| 90GB, first prompt 16896 | no | 7367 slots | failed at 75.97 GiB | 106.83 GiB |
| 90GB, first prompt 16896 | yes, 2.1 s | 8941 slots | ok | 104.95 GiB |

Other wired memory at a failing lock was 26.5-32.8 GiB, against about
21 GiB a second after engine open. Wired pages the GPU takes later are not
held to the limit: the 10000 prefill reached 109.75 GiB with the cache
already locked.

**Locked at open, against `main`.** Every slot is now allocated and mlocked
at engine open. Harness at `82GB`, 32K (`decode,append,cold-5000`,
`--bitwise`, 2700 s, thermal Heavy, 1011-1068 MHz):
- 18 pairs, bitwise; hit rates equal;
- no headline interval wholly below zero;
- the first prefill no longer pays the mlock.

| Metric | Gain | 95% CI |
|---|---|---|
| decode 2048 | +2.4% | -0.6..+3.5 |
| decode 8192 | +0.1% | -0.5..+0.3 |
| append +300 | +0.3% | -0.8..+1.3 |
| append +1500 | -0.2% | -1.1..+0.7 |
| ttft 5000 | +1.2% | +0.5..+1.4 |
| prefill 5000 (detail) | +1.8% | +0.4..+2.6 |

At `90GB` the open takes 2.1 s more.

**The first token after a prefill**, checked against locking at open:
- **Harness at `82GB`, 256K, with the copy**, `main` against the change (`decode`, `--bitwise`, 1800 s, 16 pairs, bitwise):
  - first token after 2048: 209.0 -> 190.5 ms, +10.0% (+1.2..+20.7);
  - first token after 8192: 157.5 -> 140.1 ms, +18.3% (+1.8..+44.5);
  - decode 2048 +0.3% (+0.1..+0.5), decode 8192 +0.1% (-0.3..+0.6).
- **Direct bench runs at `86GB`, 256K, with the copy**, one tree, lazy (`DS4_METAL_DISABLE_STREAMING_CACHE_LOCK_AHEAD=1`) against locking at open, ABBA x3, no mlock failure:
  - first token after 2048: median 246 ms (220-362) lazy against 173 ms (123-216) at open, lower in all six pairs;
  - after 8192: 163 ms (120-171) against 153 ms (128-166), lower in four pairs, 3 and 8 ms higher in two.

The slower first token of the larger caches below is the cache's, not the
lock's. Each GiB of cache is a GiB less of file cache for the pageable static
weights, which the first token after a sweep reads back.

**A/B per candidate**, on the tree that locks at open, A `82GB` against B
`<C>GB`, both at `--ctx-alloc 262144` with the copy:
- `decode,append`, guards `guard-16896,guard-decode` once;
- `--bitwise --cache-policy-change`, 3600 s, W 118000.

| B | Pairs, thermal, MHz | decode 2048 | decode 8192 | append +300 | append +1500 | first token after 2048 / 8192 (detail) | Guards (one pair) | Decode reads per run |
|---|---|---|---|---|---|---|---|---|
| 86GB | 22, Heavy, 964-1082 | +0.3% (+0.1..+0.6) | +0.4% (+0.3..+0.8) | +1.3% (+0.9..+1.7) | -1.3% (-2.3..+0.2) | 117 -> 186 ms (-40.9..-24.5%) / 134 -> 157 ms (-25.2..+1.2%) | ttft 16896 -0.6%, decode 2500 +1.3%, its first token 184 -> 252 ms | 10.37 -> 9.01 GiB |
| 88GB | 22, Heavy, 964-1069 | +0.6% (+0.3..+0.9) | +0.8% (+0.5..+1.0) | +1.6% (+1.4..+2.4) | -1.1% (-3.2..+0.3) | 114 -> 202 ms (-46.9..-34.0%) / 137 -> 213 ms (-43.4..-22.3%) | ttft 16896 -0.4%, decode 2500 +1.4%, its first token 254 -> 260 ms | 10.37 -> 8.44 GiB |
| 90GB | 22, Heavy, 964-1081 | +0.6% (+0.4..+0.9) | +1.3% (+0.9..+1.6) | +2.2% (+2.1..+2.4) | -2.4% (-3.6..-1.7) | 113 -> 182 ms (-45.7..-30.8%) / 121 -> 301 ms (-62.2..-52.2%) | ttft 16896 -1.0%, decode 2500 +1.5%, its first token 143 -> 330 ms | 10.37 -> 7.85 GiB |

Every candidate is bitwise. Decode gains 0.3-1.3%; it saturates later than
the replay's +1%, because each GiB of cache also costs file cache. The first
token after a prefill pays for it: the first token after 8192 has its
interval wholly below zero at 88 and 90, and append +1500 at 90.

**Memory check** (D4), one bench run each: frontiers 5000 and 10000, 256 tokens, 256K, with the copy. `vm_stat` every second, mactop memory every second, and the bench's own compressed memory (`top` `CMPRS`) every 3 s:

| Run | Wired peak | Free min | File-backed min | Compressed during the run (all processes) | Bench compressed | Swapouts | Available min (mactop) |
|---|---|---|---|---|---|---|---|
| 82GB, lazy (`main`) | 105.72 | 0.25 | 13.06 | 1.79 | 0.05-0.15 GB | 0 | 10.89 |
| 82GB, locked at open | 105.10 | 0.21 | 13.13 | 2.42 | 0.05-0.15 GB | 0 | 10.66 |
| 86GB, locked at open | 109.55 | 0.14 | 9.42 | 5.20 | 0.78-0.88 GB | 0 | 7.46 |
| 86GB, locked at open, repeat | 103.94 | 0.08 | 10.08 | 10.01 | 0.78-0.88 GB | 0 | 7.62 |

GiB unless marked. Locking at open leaves the memory picture of `82GB`
unchanged. At `86GB` the bench has about eight times as many compressed pages,
and the least available memory falls by about 3.2 GiB, to 7.5 GiB. The static
frame of D1 (128 - C - 10.38 - 9.37 = 22.25 GiB at 86) does not count the
prefill's transient buffers or the file cache the reads need.

**Choice (D5).** `82GB`:
- 88 and 90 fail the first-token rule;
- 86 passes it narrowly (-25.2..+1.2%), but fails the memory check, for decode +0.3-0.4%.

At `82GB` a 256K context needs W = 108700 MiB, under the default 110100. So
the ceiling test needs no `sysctl`, and the limit was reset to 0. The one
change this measurement keeps is locking the cache at open. It makes a flag
above about 84 GB safe to use, at a cost in first token and memory that the
rows above give.

## Non-causal top-k sort after the fc80bd6 sync (2026-10-12, `300-upstream-pr-intake-october`)

#1192 (`d851854`) builds `kernel_argsort_f32_i32_desc` on the
`simd_shuffle_xor` network that the causal prefill variant already uses. V4.1
reaches the non-causal sort only in decode (`ds41_attention_pick`): one row on
each of the 8 index-source layers, plus layer 20's block top-k.

**Micro-bench.** A scratch program ran those 9 calls in one command batch
per token on random scores, without the model. The patched kernel was loaded
through `DS4_METAL_ARGSORT_SOURCE` into the same binary. Over 8 ABBA pairs
the selected indices were identical:

| ctx | B - A per token | 95% CI |
|---|---|---|
| 2048 | -59 us | -66..-49 |
| 8192 | -67 us | -73..-64 |
| 32768 | -64 us | -70..-60 |

That is about 0.13% of a 50 ms decode token, under the harness's resolution.

**Harness, against `ddaddf1`** (`main` with the upstream `fc80bd6` sync;
`decode`, guard `guard-decode`, `--bitwise`, 1800 s, thermal
Heavy/Moderate/Nominal, 845-1160 MHz). 10 pairs, none dropped, bitwise, hit
rate 0.900 on both:

| Metric | A | B | Gain | 95% CI |
|---|---|---|---|---|
| decode 2048 | 22.0 | 22.1 | -0.6% | -5.9..+1.4 |
| decode 8192 | 21.9 | 21.7 | -0.2% | -3.9..+1.8 |
| guard decode 2500 | 21.5 | 21.9 | +1.5% | (one run) |

Neutral end to end. Kept as an exception to the keep rule: the step changes one template line to the shuffle variant the causal prefill sort already uses, the output stays bitwise, and the micro-bench shows the kernel saving.

## DSpark verify cost under streaming (2026-10-28, `310-dspark-streaming-evidence`)

Upstream #1073 (`cad7933`) with a scratch patch so its verify rows read experts through the streaming cache (`ds41_moe_batch` resident flag), 1017 checkpoint, `--ssd-streaming-cache-experts 82GB`, ctx 32768, greedy. Drafter: `kernelpool/DeepSeek-V4.1-Flash-MXFP4-GGUF`, `DeepSeek-V4.1-Flash-DSpark.gguf` (revision `57ddd58e`, 8.6 GB).

**Output.** Verify rows are bitwise against one-row decode only with per-row attention and `DS4_METAL_DISABLE_V41_ROWS_MMA=1` (510 of 510 rows). #1073's default (batched attention, Q8_0 MMA rows from 3 rows) is not.

**Verify cost c** (one extra row as a fraction of a decode token), oracle drafts forced to k, three runs per cell, medians:

| frontier | t_decode | D (drafter) | exact c(1..5) | fast c(1, 3, 5) |
|---|---|---|---|---|
| 2069 | 43.4 ms | 0.32 | 0.65, 0.64, 0.58, -, 0.58 | 0.39, 0.32, 0.39 |
| 8408 | 47.9 ms | 0.31 | 0.66, 0.63, 0.60, -, 0.58 | 0.35, 0.31, 0.28 |

An exact extra row costs +25 ms wall, of which +18 ms GPU, +5 expert misses and 4-5 ms of reader work: compute, not the SSD. Per layer (synced profile) it splits into attention +0.33 ms and MoE +0.30 ms. One user's rows pick mostly different experts, so batching shares little; DeepInfer's gain comes from ~60 sequences a rank reading the same experts.

**Projection onto main** (34 ms a token, design's code acceptance profile 0.82, 0.67, 0.54, 0.45, 0.37): exact about 0.85x at every k; fast at best 1.15x and not bitwise. With an exact batched attention at #1073's speed (+0.18 a row): c about 0.59, 0.89-0.96x. Even with the routed-expert kernels at full bandwidth: about 1.22x. The gate asked +25% and c(3) <= 0.3: stopped. The full tables are in the change's `tasks.md`.

## Prompt lookup under streaming (2026-10-28, `350-ngram-prompt-lookup`, replay only)

#1167's n-gram prompt-lookup drafter, replayed offline on five greedy answers of the 1017 checkpoint (`--temp 0`, streaming 82GB): the last n tokens are looked up in prompt + answer, the tokens after the most recent match are proposed (up to k), and a cycle keeps the accepted prefix plus the target's own next token. A cycle costs 1 + c x k decode tokens, with c from `310`: 0.6 on #1073's tree, about 0.77 on main. Lookup itself costs about 0. Gain on main:

| answer (prompt ~3K tokens) | n = 3, k = 5 (#1167) | best rule found | known accepted length |
|---|---|---|---|
| whole-file rewrite (2048 tokens, 92% copied) | 0.98x | 1.21x (n 6-8, k 16) | 1.27x |
| search/replace edit blocks (1024) | 0.90x | 0.97x (n 6, k 5) | 1.13x |
| code explanation, think (1536) | 0.82x | 1.00x (n 6-8, k 5) | 1.05x |
| prose summary (1024) | 0.80x | 0.98x (n 8, k 5) | 1.04x |
| reasoning, think (1536) | 0.78x | 0.98x (n 8, k 5) | 1.02x |

Even a perfectly copied answer is held near 1/c, about 1.3x. Edit blocks copy 45% of their tokens, but in short runs that waste rows. Longer matches only remove the loss on prose and reasoning. One prompt per kind, tokens rebuilt from the answer text, and c held at its k = 5 value above k = 5. Stopped with `310`.

## Approximate decoder prefill ceiling (2026-10-28, `530-v41-compact-decoder-optin` task 1.1)

`main` at `a09efbb`, 1017 checkpoint, `sf-ds4-1flash-bench` with the harness flags (`82GB`, ctx 32768, 16 generated tokens), one run per shape under `DS4_METAL_V41_STAGE_PROFILE=1 DS4_METAL_GRAPH_PREFILL_PROFILE=1`. Per batched layer step: `map` is the wait for the layer's experts, `encode` the GPU work. K = 128, layers 21-39.

| Shape | ttft (profiled run) | Batched sweeps measured | Batched wall (map / encode) | Decoder steps, read wait above 1 ms | Ceiling ignoring reads | Ceiling with reads |
|---|---|---|---|---|---|---|
| cold-2500 | 29.7 s | one 2048-row sweep (40 layers), then 452 tokens at decode rate | 13.8 s (0.3 / 13.2) | 1 of 19 | 5.7 s (19%) | 0 |
| cold-5000 | 44.7 s | 2048-row tiles at 0 (23 layer steps) and 2048 (40), then 904 tokens | 14.2 s (1.2 / 12.6) | 16 of 21 | 3.9 s (9%) | 0 |
| cold-10000 | 27.2 s | 8192-row wide sweep in 4096-row chunks with the decoder suffix tiles (2048 down to 1 row), then a 1808-row sweep | 25.2 s (1.1 / 23.0) | 28 of 40 | 6.2 s (23%) | 0.7 s (3%) |

- **"Ceiling with reads"** keeps every layer's expert read (whole-layer delivery; the `840` count later found 64 rows select 21-27% of a layer's experts and 512 rows about half) and takes one layer's read as the median wall of the read-bound steps (364, 280 and 180 ms per shape). A step saves `encode - max(read, encode * K / rows)` only when it was compute-bound. The stage profile ends the command buffer at each stage, so its compute runs high and this ceiling is itself optimistic.
- **Against the earlier decomposition.** The decoder suffix of the 10000 run sums to about 4.6 s, against "about 4 s"; the 2048-row sweep's stages sum to 13.2 s, above the 9.1-10.2 s recorded, under the same profile.
- **Why the read wins.** As in "Prefill routed experts after 80": reading a layer's experts costs about 250-330 ms against about 100 ms of unprofiled GPU work on 2048-row sweeps, so a shorter decoder only lengthens the read wait. cold-2500 also spends 16 of its 30 s in the token-by-token tail, which the change does not touch.
- **Verdict for task 1.2.** cold-2500 and cold-5000: no ceiling. cold-10000: at most about 3% of time to first token, above the harness's resolution on ttft, so by D1 the change does not stop by itself: the ceiling goes to the owner before any code. The typical mix's end-to-end ceiling is well under 1% (answers of 200-2000 tokens dominate).
- **Decision (2026-10-29): no-go, change archived.** About 3% on one shape does not pay for the exception to identical output. Re-evaluate without SSD streaming (main weights resident, or two boxes with TP/RDMA): the prefill is then compute-bound and the "ceiling ignoring reads" column is the relevant one.

## Expert pass ahead of the ids after 675 (2026-11-05, `680-expert-pass-ahead` S0)

`main` at `a8fb0f8`, 1017 checkpoint, `sf-ds4-1flash-bench` with the harness flags (`82GB`, ctx 32768). A temporary probe (not landed) stamped every command buffer's commit on the host clock next to its `GPUStartTime`/`GPUEndTime`, and at each mailbox readback the layer, the CPU's missing mask and whether the layer's address table agreed with it. Runs: decode 2048 and 8192 with 256 tokens (29.7 and 30.4 t/s steady), then frontier 2048 with 128 tokens for the command-buffer trace (29.2 t/s; the trace keeps the last 60% of the buffers, decode only).

A decode layer is three command buffers: the router batch (attention, router, mailbox publish, about 390 us), the shared-expert batch (about 50 us, committed with the router batch) and the batch the CPU fills after the readback (the routed pass and the rest of the layer, about 199 us). Gaps between consecutive buffers on the GPU:

| Transition | Count | Gap p50 | Commit before the previous ends, p50 |
|---|---|---|---|
| router batch -> shared batch | 3097 | -0.2 us | 595 us |
| shared batch -> routed batch | 2958 | 2.3 us (p90 123) | 24.9 us |
| routed batch -> next router batch | 3208 | 0.5 us | 208 us |
| token boundary (owned command buffers) | 247 | 149-201 us | after the end |

| Gap size | Transitions | Share of the decode span |
|---|---|---|
| under 10 us | 8627 | 0.3% |
| 10-150 us | 278 | 0.5% |
| 150-400 us | 376 | 3.8% |
| over 400 us | 369 | 9.4% |

- **No restart left on all-hit layers.** The mailbox shows the ids about 13 us after the router batch ends (`210`); the CPU commits the routed batch about 25 us before the shared batch drains, and the GPU starts it 2.3 us after. The 121.6 us of `132`'s probe is gone. The GPU is busy for 86% of the decode span. Its idle sits in miss loads (gaps over 400 us, 9.4%) and in gaps of 150-400 us (3.8%), mostly the token boundary (owned command buffers, about 2%) and short misses.
- **The first reading was wrong.** The probe's first pass took the next router batch as the routed pass and read its constant 199 us start delay after the shared batch as idle. That delay is the routed batch running in between. Padding the shared batch with an ALU kernel (+53, +157 and +312 us) moved the commit lead to 50-350 us and left the 199 us unchanged. Dropping the slab `useResource` calls (all 19 slabs are in the queue's residency set) did not change it either.
- **Address table.** 0 disagreements between "address non-zero" and the CPU's hit decision over 20472 readbacks, the first tokens after a 2048 and an 8192 sweep included. The masked kernels with `active_mask = 0x3f` are what all-hit layers run once the split is ready (4 decode tokens, 1024 entries).
- **Readback split off** (`DS4_METAL_DISABLE_V41_READBACK_SPLIT=1`, one run): the routed batch starts 148 us (p50) after the router batch, and decode is 27.3 t/s against 29.2. That is what `132` and `210` hold today.
- **Verdict: closed at gate 1.** The change could remove at most the all-hit gaps, 0.3-0.5% of decode, under the 2% gate. Rejected-ideas row added.

## Sync b3f5018 (2026-11-05)

1017 checkpoint, harness flags (`82GB`, ctx 32768), `main` at `fc51998`.

**This child against upstream.** `ds4-bench` and `sf-ds4-1flash-bench`, same
flags, sweep 2048 -> 8192 with 256 tokens, A B B A twice (4 runs each):

| Build | decode 2048 | decode 8192 | first token after the sweep | prefill to 2048 / to 8192 |
|---|---|---|---|---|
| upstream `ee7e840` (old base, 1 run) | 17.4 | 16.7 | 2.5 / 2.1 s | 123 / 266 t/s |
| upstream `b3f5018` | 22.1 | 23.8 | 2.3-3.6 s | 125-130 / 298-312 t/s |
| this child `main` | 29.6 | 30.3 | 0.15-0.22 s | 158-168 / 451-473 t/s |

**Narrow copies, rows4 scorer, Engram input buffers** (upstream `7d9903b` +
`55b1e75` + `95606b5`, `345d7f4`, `1be7b4d`, with `a4c922c`), all against
`main`, bitwise (`--bitwise`), without `97e3276` (it moves the greedy tokens,
so the expert reads and the cache state differ and no pair is comparable):

| Run | decode 2048 | decode 8192 | ttft 3500 | prefill 5000 | append +300 | append +1500 | first token 2048 / 3500 / 8192 | pairs |
|---|---|---|---|---|---|---|---|---|
| copies unreserved, unlocked | +8.6% (+8.0..+9.2) | +5.3% (+5.0..+5.7) | -13.5% (-17.5..-9.5) | -3.9% | +3.8% | -0.2% | 134 -> 244 / 158 -> 227 / 130 -> 185 ms | 34 |
| B's cache flag 81GB, copies unlocked | +9.2% (+7.4..+10.3) | +5.7% (+5.2..+5.9) | +4.8% (+0.4..+10.1) | +2.1% | +3.3% | -1.8% (-2.5..-0.1) | 142 -> 187 / 133 -> 181 / 134 -> 197 ms | 32 |
| copies reserved (74.40 GiB cache) and wired | +7.8% (-0.0..+9.2) | +6.0% (+2.5..+7.4) | -5.4% (-17.8..+0.3) | -0.4% | +3.2% | -0.7% (-1.4..-0.2) | 123 -> 183 / 143 -> 203 / 129 -> 216 ms | 28 |
| the same after a 900 s preheat (GPU median 1274 MHz, chip 82 C at the end) | +3.8% (+3.2..+4.1) | +5.5% (+4.8..+6.3) | | | | | 118 -> 179 / - / 105 -> 191 ms; guard decode 2500 +2.3% (1 pair) | 20 |

| reserved, wired, layer-13 drain restored (`1be7b4d` off) | +5.6% (+2.7..+9.4) | +5.5% (+4.6..+6.7) | | -1.4% | +2.3% | -1.2% (-1.7..-0.8) | 114 -> 162 / - / 100 -> 200 ms | 16 |
| reserved, wired, in a queue residency set | +4.4% (+3.5..+5.8) | +6.6% (+6.3..+9.3) | -0.4% (-0.7..-0.2) | | | | 114 -> 172 / 110 -> 164 / 97 -> 180 ms | 29 |

The first rows are with the copies unreserved: they cost TTFT, and the
process's resident memory fell by 6 GiB (82.4 -> 76.6 GiB at frontier 3500),
while the footprint stayed equal (81.5 GiB). The later rows take the copies out
of the cache target (0.48 GiB, `82GB` -> 74.40 GiB dynamic). The first decode
token after a sweep stayed 60-90 ms slower in every variant. Neither the drain,
the cache size, `mlock` nor a residency set explains it. Single-run probes of
each switch were too noisy (±70 ms) to point at one part.

**Verdict: landed by an owner exception to the intake rule.** The decode gain
is real and bitwise; the rule would reject it for the other intervals wholly
below zero (first token, TTFT 3500 -0.4%, append +1500). The owner took the
whole bundle as measured (copies, reserve, `mlock`, residency set, rows4
scorer, Engram input buffers, with the 1M-row scorer test and a
`--decoder-suffix-medium` test): 60-90 ms on the first token (about 0.17 ->
0.25 s) is small next to the 2-3 s this child's first token already saves
against upstream. Finding that cost is an open task, dropped if no cause turns
up.

**First token after the b3f5018 sync** (investigated, closed without a
cause). Bench probe: frontiers 2048 to 16384 in 2048 steps (eight first
tokens after a sweep per run), 4 tokens each, `82GB`, `--cache-stats`, runs
A B B A. Medians per run:

| Comparison | Medians (ms) | Finding |
|---|---|---|
| narrow copies on vs off, equal cache (8026 slots, reserve forced for off) | 206 / 194 vs 217 / 203; 210 / 207 vs 204 / 200 | equal; hits and misses identical per frontier |
| copies on (8026 slots) vs off (8078 slots), two rounds | 195 / 199 vs 213 / 217; 223 / 197 vs 203 / 185 | no sign; misses within 10 of about 1500 |
| sync tree vs rows4 off vs every bundle switch off vs `main` | 199 / 200, 196 / 187, 166 / 202, 164 / 151 | rows4 not it; bundle-off spans both; `main` lower, but its tokens differ (no `97e3276`) |
| encoder timeline, first token after a sweep, copies on vs off | GPU busy 64.7 / 51.4 / 58.0 vs 93.8 / 60.5 / 54.6 ms | the extra time is waiting, not kernels |

The same configuration repeats within ±20-40 ms, so the 60-90 ms of the A/B
against `main` stays unattributed. The copies themselves, rows4, the 0.48 GiB
smaller cache, expert misses and GPU kernel time are excluded. A single run
without `--cache-stats` gave copies on 140 / 137 against off (8078 slots)
116 / 92 ms, lower than every run with it, but that is one run, and the
memory report it adds (`ds4_engine_memory_report`: counters and one
`task_info`) runs before the next frontier's prefill, not between the prefill
and its first token, so no cost of `--cache-stats` is established (it is
child-only, like `ab_bench.py`, and equal on both sides). Not pursued further: a
firm attribution of 40 ms needs a long ABBA series per candidate.

On the final sync tree: the decode-switch tests of `ENGRAM_E4M3`,
`ROUTER_BF16` and `ROPE_QUANTIZE` pass, `make test-v41-indexer-score` is
identical, and the parity oracle against `b3f5018` is token-identical on
10/10 prompts with the child at +0.0..+30.8% speed. `97e3276` is taken as
upstream wrote it (see `docs/upstream-prs.md`), so the fused kernel
can miss the tie to even on an exact FP4 midpoint; `check_rope_quantize`
allows exactly those elements (upstream's own check fails on them when run
alone with `--rope-quantize`).

After `5382eac` the parity set gained a 5025-token file prompt
(`tests/parity_prompt_5k.txt`, the medium-sweep case): token-identical on
11/11, the 5K prompt at +42.8%. The haiku prompt tripped the speed gate
(re-sample median up 13.4, child 9.3 t/s, spread 27%): its answer is about
20 tokens from a cold cache, and the script always runs upstream first. An
ABBA rerun, four runs each, gave up 8.65 / 13.46 / 13.38 / 13.37 and child
9.34 / 17.91 / 16.49 / 22.55 t/s (medians 13.4 and 17.2, child +29%); the
first run of each binary after the other is the slow one.

**Medium sweep** (upstream `5382eac`), against the same build with
`DS4_METAL_DISABLE_V41_MEDIUM_SWEEP=1` (the old schedule) as B, kinds
`append-medium` (5000, then +2500 and +3000: final tiles of 452 and 952 rows),
`cold-2500` and `cold-5000`, `--output-change`, ABBA, 2400 s budget. The
harness dropped every pair on its cache-state guard: B's token-major tail makes
about 217K decode cache lookups at frontier 5000 where A's sweep makes 3.7K,
which is the change itself. The figures below are recomputed per quad from its
`samples.csv` without that guard; one quad dropped for a GPU frequency fall
(1383 against 1586 MHz):

| Metric | A (one sweep) | B (sweep + token-major tail) | A against B | quads |
|---|---|---|---|---|
| ttft 2500 | 15.5 s | 29.7 s | +91.4% (+78.5..+98.1) | 4 |
| ttft 5000 | 18.5 s | 45.8 s | +147.7% (+146.2..+148.1) | 3 |
| append +2500 (from 5000) | 7.1 s | 22.6 s | +219.8% (+191.5..+221.3) | 3 |
| append +3000 (from 7500) | 7.7 s | 37.9 s | +389.8% (+374.0..+392.5) | 3 |
| first token after 2500 / 5000 / +2500 / +3000 | 214 / 242 / 197 / 203 ms | 58 / 37 / 34 / 32 ms | | |
| decode 2500 / 5000 / 10500 | 25.2 / 29.3 / 32.4 t/s | 23.6 / 29.0 / 31.7 t/s | +6.8% / +1.0% / +0.6% | |

The token-major tail warmed the decode cache, so the first token after a sweep
pays 160-190 ms; the sweep saves 14-30 s before it. Single bench runs at
frontiers 5000/7500/10000 gave bench logits bitwise equal to upstream
`b3f5018` with the sweep, and different without it. Taken.

**The whole sync against `main`** (`fc51998`), the final tree as B, kinds
`all` plus `append-medium`, guards once, `--output-change
--cache-policy-change --b-reserve 0.48` (the tokens differ from `97e3276`, and
`5382eac` changes what the cache holds), ABBA, 3600 s budget, 30 pairs
valid, GPU median 1578 MHz, thermal Moderate/Nominal:

| Metric | `main` | sync | gain | 95% CI |
|---|---|---|---|---|
| decode 2048 / 8192 | 29.8 / 30.7 t/s | 30.4 / 31.0 t/s | +2.0% / +0.9% | +0.8..+3.7 / +0.2..+1.5 |
| ttft 2500 | 27.6 s | 15.9 s | +73.3% | +72.4..+74.2 |
| ttft 3500 | 13.4 s | 14.3 s | -7.8% | -23.4..-1.9 |
| ttft 5000 | 42.7 s | 18.4 s | +134.5% | +126.4..+140.7 |
| ttft 7500 | 18.4 s | 20.1 s | -8.5% | -29.4..+19.4 |
| ttft 10000 | 23.5 s | 22.0 s | +7.0% | +3.4..+11.0 |
| append +300 / +1500 (from 5000) | 9.92 / 7.19 s | 9.73 / 7.77 s | +2.4% / -7.4% | -0.2..+3.8 / -9.5..-6.6 |
| append +2500 / +3000 (`append-medium`) | 22.9 / 39.0 s | 6.93 / 7.77 s | +230.6% / +402.3% | |
| guard ttft 16896 / decode 2500 (1 pair) | 46.1 s / 31.6 t/s | 44.3 s / 33.2 t/s | +4.0% / +5.0% | |
| e2e (mix estimate) | 60.5 | 52.9 | +14.2% | |

The first decode token after a sweep is 15-80 ms slower where the schedule is
unchanged (2048, 3500, 7500, 8192, 10000) and 130-150 ms slower after the new
medium sweeps (2500, 5000, the appends), which no longer warm the decode cache
with a token-major tail. That also explains append +1500: after the 5000-token
prefill, now one sweep, `main` had read 36.8 GiB through the expert cache (hit
rate 0.95) and the sync 1.1 GiB (0.32), so the next append starts colder. For
3500 and 7500 the schedule, the hits and the misses are the same on both trees;
their per-run times (3500: `main` 13.66 / 13.20 / 13.51 / 12.66 s, sync 14.11 /
13.46 / 17.63 / 14.45 s) carry one outlier and were rerun: `cold-3500,cold-7500`
alone, same flags, 2100 s, 26 pairs per kind (GPU median 1420 MHz, thermal
Heavy to Nominal): ttft 3500 -0.4% (-1.0..-0.2), ttft 7500 -0.8% (-2.3..-0.2),
first token 3500 140 -> 189 ms, 7500 173 -> 185 ms. The bundle's own -0.4% at
3500 (above), not a new loss; the -7.8% / -8.5% of the full run were noise.

## 690 long-context index (2026-11-06)

Upstream's long-context decode indexer as `b3f5018` has it: radix top-k
(`af7c02b`, `ff95f53`), decode top-512 (`4ff3af6`), candidate-block scoring
(`2d5ef0d`) and the wide FP4 scorer (`4b1b151`, `4f80638`). Kernel checks pass
(radix against the merge ladder at 16K-256K keys, decode top-512 fused ==
staged == ladder, candidate rows == full rows with ties, wide scorer == rows4
with gap 0 at 8192 and 131072 keys); the decode-switch test passes for
`DS4_METAL_DISABLE_V41_DECODE_TOPK`.

Long context, bench with `--ctx-alloc 81920`, `60GB` cache (82GB does not fit
next to 81920 of context), frontiers 40000 then 72000, 16 tokens, one run each:

| Build | prefill to 40000 / +32000 | decode after 40000 / 72000 | frontier logits vs upstream |
|---|---|---|---|
| upstream `b3f5018` | 622.6 / 473.3 t/s | 21.75 / 21.70 t/s | - |
| sync tree | 720.2 / 674.8 t/s | 30.19 / 28.63 t/s | identical |
| `690` | 721.5 / 680.3 t/s | 27.21 / 29.98 t/s | identical |

The decode logits after both frontiers are byte-identical between `690` and
the sync tree, and the first line of the 32-token decoded text equals
upstream's at both frontiers (upstream's bench dumps no decode logits). On this
prompt the port changes no output: the radix select and the candidate path
reorder only exactly tied scores, and none decided a token here. At typical
sizes, against the sync tree, `--bitwise`, 26 pairs: decode 2048 / 8192
+0.0% / +0.0%, ttft 5000 +0.8% (-4.3..+3.1), guard 16896 -2.6% (1 pair).
At long context, the same bench (40000 then 72000, 16 tokens, `60GB`,
`--ctx-alloc 81920`) as A B B A twice, sync tree A and `690` B, cooled to
55 C before each run: steady decode after 40000 A 26.76 / 30.42 / 30.96 /
30.86, B 31.51 / 31.39 / 31.30 / 31.54 t/s (medians 30.64 -> 31.45, +2.6%);
after 72000 A 26.47 / 29.86 / 30.04 / 30.09, B 31.22 / 31.04 / 31.16 / 31.31
(29.95 -> 31.19, +4.1%); every B run above every A run. Prefill equal (774 and
730 t/s on both). The single first runs above (-10% / +5%) were noise.

`740` (upstream `64ceeea`, long index rows scored from a bf16 copy of the
keys) was ported on top: kernel check bitwise (split-4, split-2 and full bf16
scorers == the wide scorer, 8200 to 131077 keys), bench logits at 40000 and
72000 byte-identical to `690`'s with and without
`DS4_METAL_DISABLE_V41_INDEX_BF16`. Long-context A B B A against `690`: steady
decode after 40000 A 31.47 / 26.50 / 31.14 / 31.20, B 31.52 / 26.39 / 31.27 /
30.91; after 72000 A 31.19 / 26.47 / 31.11 / 31.08, B 31.18 / 25.38 / 31.15 /
31.14 t/s (runs 3-4 disturbed on both). Neutral, so not kept (rejected ideas).

Parity against `b3f5018`: prompts 1-10 token-identical; the 5025-token prompt
differed, but `690`'s output equals the sync tree's of the previous night, and
upstream's own output had changed: in that run upstream reported 8073.52 MiB of
static context buffers and prefilled 4096 + 928 tokens, where every other
upstream run (the previous night, and two reruns right after) reported 8094.45
MiB, prefilled the 5024 tokens in one sweep and gave the child's output. Same
binary, flags and prompt; the cause of that one run's other plan is not found.

## 730 cost of the cache report (2026-11-06)

Does `--cache-stats` (the per-frontier `ds4_engine_memory_report` the harness
reads its cache counters from) slow the next first token? A temporary
`--b-no-cache-stats` option ran B without it on the same tree: A/A,
`cold-2500,append,decode`, ABBA, 2100 s, 25 pairs, GPU median 1515 MHz,
Nominal. B against A: first token 2500 +6.2% (-14.2..+24.8), 2048 -7.8%
(-19.4..+21.6), 8192 +15.6% (-16.2..+33.6); ttft 2500 -2.7% (-7.5..+0.8),
append prefill 5000 -6.3% (-10.4..+5.0); decode and appends within 0.5%.
No cost is established: every first-token interval crosses zero. The option
was removed again. The same run measures what two identical builds give: the
first token after a sweep moves by 10-30% and a 5000-token sweep by up to 10%
between pairs, so single-change differences of that size there are noise.

## 700 literal decode shapes and the Engram gate (2026-11-06)

Upstream `b66c926`'s q_a/kv pair and output-B expand kernels with V4.1's shapes
compiled in, and `e99dc21`'s Engram gate over 256 threads. Kernel checks:
both literal kernels and the 256-thread gate give the generic kernels' bits on
M5; `make test-deepseek41-decode-switch` passes for
`DS4_METAL_DISABLE_V41_LITERAL_SHAPES` and `_SPLIT_REDUCE` (prefix 511 and
2047, 65 exact tokens). An encoder timeline of a 51-token run shows the
literal pair and expand on every layer (2040 each) and the 256-thread gate on
both Engram layers (102).

| Run | decode 2048 | decode 8192 | ttft 2500 | append prefill 5000 (detail) | append +300 / +1500 | pairs |
|---|---|---|---|---|---|---|
| `700` against the sync tree, `--bitwise` | +2.4% (+1.9..+3.2) | +1.3% (+1.2..+1.6) | -4.6% (-7.5..+3.1) | -8.8% (-15.0..-1.4) | +0.1% / -0.1% | 30 |
| `LITERAL_SHAPES` off against on (B off) | -0.3% (-1.8..+0.2) | -0.4% (-0.8..-0.3) | | ttft 5000 -2.3% (-7.6..+1.8) | | 18 |
| `SPLIT_REDUCE` off against on (B off) | -1.2% (-1.7..+0.6) | -0.7% (-2.6..-0.4) | | ttft 5000 -2.3% (-5.0..+2.2) | | 18 |

The decode gain is real and splits about one third literal shapes, two thirds
Engram gate. The 5000-token sweep moved by neither switch, and an A/A of two
identical builds (`730`) moved it by -6.3% (-10.4..+5.0): the -8.8% detail is
read as noise, not as a cost of this change. The intake rule ("no metric below
zero") is met only with that reading.

Noise check (task 5, 2026-11-06, against `main` at `75a206b`, `710` switched
off in B with `DS4_METAL_MODEL_TRACKED=1`):
- An encoder timeline of the 5000-token prompt counts no literal kernel and no
  256-thread gate in the prefill sweep: 40 / 40 / 2 dispatches per decoded
  token, nothing else. The prefill runs the same code with and without `700`.
- The summed command-buffer GPU time of that prefill varies by 12% on one
  tree (13.07-14.70 s on `main`), so it cannot resolve a few percent.
- `--kinds append --bitwise`, A/B (`main` against `700`) and A/A' (`main`
  against itself) alternated in four 1800 s blocks, 36 valid pairs per side:
  prefill 5000 A/B -2.8%, A/A' +1.1%, permutation test on the medians
  p = 0.25 (blocks: A/B -4.2% and +1.3%, A/A' +2.3% and -1.0%). The -8.8% of
  the first run was noise. The same data give append +300 +1.4% over the A/A'
  (p = 0.003), the token-by-token append that runs the decode kernels.

On `main` at `75a206b` (2026-11-06 evening), same bench shape as the harness
`decode` kind (2048 then 8192, 256 tokens), `710` off, 3 rounds: steady decode
2048 31.32 -> 32.01 t/s (+2.2%; rounds +3.0 / +2.2 / +0.5), 8192 31.30 ->
31.79 (+1.6%; +1.6 / +1.8 / +0.7). With a fixed start state (`purge`, then
every static tensor read; each change switched on one binary, 3 rounds): prefill
to 2048 12.60 s with and without `700`, the +2952 medium-sweep append 7.62 ->
7.55 s, the +300 token-by-token append 9.49 -> 9.38 s (-1.2%, every pair). The
switch tests (`LITERAL_SHAPES`, `SPLIT_REDUCE`, prefixes 511 and 2047, 65 exact
tokens) pass on main + `700`.

## 750 static weights and the start state (2026-11-06)

Under streaming at `82GB` the 9.37 GiB of static weights stay pageable. The
first prefill of a fresh process depends on what earlier processes left in
the file cache:
- Fixed start state (`purge`, then every static tensor read): 2048-token prefill
  161.7-161.9 t/s over three runs, with only about 60 page-ins. `main` 161.8 and
  narrow copies off 161.0 t/s.
- Cold (`purge` alone): 117.2 and 116.5 t/s.
- Back to back: `main` 135-145 against copies off 165-172 t/s. `main` paged in
  up to 1.4 GiB, with 13 s of fault waits (`fs_usage -w -f diskio`), and its
  router F32 had fallen from 300 to 125 MiB resident before the prefill.
- Evicting the router F32 alone from a copies-off run did not slow it (168 and
  174 t/s).

The slow state is whatever set of pages the previous process left cold. The
decode with the copies never touches the wide router, Engram projection and
indexer q_b (0.96 GiB), so they are the first pages to go when the next
engine's lock-ahead wires 74.46 GiB. The tools are in `speed-bench/residency/`.

Server regime (task 2):
- Setup: one `sf-ds4-1flash-server` (`--ssd-streaming`, `82GB`, ctx 32768),
  started from the fixed start state.
- Request A: 2229 prompt tokens, 2000 generated.
- Request B: an unrelated 2277-token prompt, no shared prefix (`cached_tokens`
  0).
- Measured around B: `mincore` snapshots of every static tensor, and
  `fs_usage` on the server.
- The `io` runs read 20 GiB of Engram rows through the page cache between A
  and B, as other file I/O.
- Sweep is the 2048-row sweep, as the server log prints it. Two runs each.

| Run | A sweep | B sweep | B prompt | statics before B -> after | page-ins during B |
|---|---|---|---|---|---|
| copies on | 12.55 / 12.56 s | 8.58 / 7.88 s | 16.07 / 15.35 s | 9600 -> 9600 MiB (both) | 1389 / 247 MiB |
| copies off | 12.59 / 12.55 s | 8.09 / 8.07 s | 15.75 / 15.64 s | 9600 -> 9600 MiB (both) | 358 / 494 MiB |
| copies on, 20 GiB other reads | 12.57 / 12.56 s | 8.39 / 8.26 s | 15.84 / 15.76 s | 8386 / 8724 -> 9600 MiB | 1940 / 1425 MiB |

A long-lived server keeps its static weights:
- Without other I/O, no static page was evicted during A's 2000 tokens, with
  the copies on or off. B's page-ins are expert and Engram rows (+87 to +193
  MiB of routed experts in the snapshots), not static weights.
- B's sweep is a third faster than A's: A left the expert cache warm.
- Other file I/O between the requests evicted 0.9-1.2 GiB of statics. B
  paged them back in, and its sweep stayed inside the copies-on spread
  (7.88-8.58 s).

The wide-weight lock (task 4) is therefore not built. The fresh-process gap is
a start-state effect, and the prefault addresses it.

Prefault at engine open (task 3):
- When the static weights stay pageable, the engine first checks which static
  pages are missing (`mincore`). It asks for them (`POSIX_MADV_WILLNEED`) and
  reads the ones that have not arrived.
- Bench logits at 2048 and 8192 are byte-identical with and without
  `DS4_METAL_DISABLE_STREAMING_STATIC_PREFAULT`.
- Each run is one fresh bench process: frontier 2048, 16 tokens, `82GB`.
- The start state is set without root: `touch.py evict .` drops every page of
  the GGUF, then `touch.py warm` reads the statics back. Two runs with
  `sudo purge` in place of the evict gave the same prefill: 12.60 / 12.58 s
  against 12.58-12.66 s.
- First-prefill end is engine start to the end of the 2048 prefill; statics is
  the static weights resident when the prefill starts.

| Start state | prefault | open | prefill 2048 | first-prefill end | statics |
|---|---|---|---|---|---|
| statics warm | off | 2.33-2.34 s | 12.58-12.66 s | 14.91-15.00 s | 9601 MiB |
| statics warm | on | 2.43 s | 12.58 s | 15.01 s | 9601 MiB |
| cold (`purge`) | off | 2.77-2.86 s | 17.41-18.03 s | 20.20-20.89 s | |
| cold (`purge`) | on | 4.32-4.38 s | 12.66-12.76 s | 17.02-17.08 s (-15.7%) | |
| full file cache (statics, then 60 GiB of other reads) | off | 3.32-3.42 s | 17.98-19.07 s | 21.38-22.49 s | 984 MiB |
| full file cache | on | 4.34-4.76 s | 13.34-15.66 s | 17.68-20.42 s (-6.7%, medians) | 9601 MiB |

Notes on these runs:
- **Warm.** The check costs 135 ms. A first version touched every page
  whatever its state and cost 270-690 ms. The first run after each rebuild
  opened about 2 s slower, in both variants; those runs are left out.
- **Cold.** The prefault reads 9.37 GiB in 1.8 s, and the prefill then runs as
  in the warm state.
- **Full file cache.** The lock-ahead evicts almost every static page, since
  they are older than the other reads, and the prefault brings them all back.
  The prefill still ran 6-24% slower than warm (13.34-15.66 s).
- **Why the full file cache stays slow.** Free memory stays at its floor
  (1.2-1.6 GiB) through the prefill. Command buffers then wait about 290 ms
  each between commit and completion beyond their GPU time: 7-8 s per 2048
  prefill, against under 0.2 s warm. The GPU time is the same, 4.6 s
  (`DS4_METAL_CB_TIMES`).
  - The GPU has to wire the pageable static weights before using them. With
    no free memory the kernel first evicts file pages.
  - Allocating and locking the explicit expert buffers took 205-238 ms in
    both states, so it is not the cause.
  - A probe build that locked the statics at `82GB` ran the full-cache
    prefill in 12.67-12.69 s, with no long waits.
  - In the README sweep shape run back to back, the same probe read 179.8-181.7
    t/s on the first 2048 tokens against 169.5-175.6 without the lock. The
    other frontiers and steady decode stayed within 1%.
  - Peak wired with the lock was 103.6 GiB at 32K and 105.66 GiB at 256K
    with the copy and `--boost`, under the 108.8 GiB user wire limit.
  - This is change `760` (next section).
- **Wide weights.** Evicting only the wide weights before a start does not
  slow the next one: the open reads them again to build the narrow copies.
  The pages are lost only when the lock-ahead evicts them after that read.
- **Back to back.** Runs that followed another run kept every static page in
  six of seven runs, and went 11.5-12.8 s whatever the switch. Back-to-back
  order is too noisy for this effect: use a fixed start state.

## 760 static weights locked at 80-82GB (2026-11-07)

At engine open, a second admission path locks the static weights when the
planned wired total plus 6 GiB stays under `vm.global_user_wire_limit`
(108.8 GiB). The planned total counts the context buffers, statics, expert
cache and prefill reserve. The 6 GiB margin covers the GPU's measured wiring
above the plan, 4.4-4.9 GiB at 32K-256K. At `82GB` the plan is 98.77 GiB at
32K and 101.26 GiB at 256K, so both lock; at `80GB` 96.77 and 99.26 GiB.

The measurements below up to the README preview ran on a scratch copy of the
`750` tree with the same patch. On the landing tree, bench logits at 2048 and
8192 (and after 16 decode tokens) are byte-identical with and without
`DS4_METAL_DISABLE_STREAMING_STATIC_LOCK`, at `80GB`.

Harness A/B: A is `main` + `750`, B adds `760`. Kinds `decode,append,cold-2500,cold-7500`, `--bitwise`, 3550 s, 52 valid pairs (none dropped), GPU at a median 1508 MHz, Nominal:

| metric | A | B | gain | 95% CI |
|---|---|---|---|---|
| decode 2048 | 31.1 | 32.0 | +1.2% | -0.2% .. +4.8% |
| decode 8192 | 31.8 | 32.1 | +0.5% | -0.4% .. +1.4% |
| append, prefill 5000 (detail) | 15.4 s | 12.3 s | +22.4% | +16.0% .. +29.6% |
| append +300 | 9.23 s | 8.82 s | +3.6% | +0.1% .. +8.8% |
| append +1500 | 7.70 s | 7.69 s | +0.2% | -0.1% .. +0.9% |
| ttft 2500 | 12.1 s | 11.6 s | +4.0% | -0.1% .. +9.1% |
| ttft 7500 | 15.2 s | 15.1 s | +1.0% | +0.7% .. +1.5% |
| typical mix (estimate) | 71.2 s | 70.4 s | +1.1% | |

Expert-cache hit rates are identical in A and B. No metric loses. The +300
append is the token-by-token case that upstream's 7/8 margin was written for,
and it gains 3.6%.

Start states of `750` (root-free), fresh bench processes at frontier 2048 with 16
tokens, alternating the lock with `DS4_METAL_DISABLE_STREAMING_STATIC_LOCK=1`
(`750`'s prefault):

| Start state | lock | open | prefill 2048 | first-prefill end |
|---|---|---|---|---|
| full file cache (4 each) | on | 2.64-2.76 s | 12.67-12.68 s | 15.31-15.44 s (-23%) |
| full file cache | off | 4.34-4.40 s | 14.93-15.82 s | 19.27-20.22 s |
| statics warm (3 each) | on | 2.46-2.47 s | 12.57-12.72 s | 15.04-15.18 s |
| statics warm | off | 2.44-2.46 s | 12.57-12.62 s | 15.01-15.08 s |

With the lock, the statics are locked before the lock-ahead. The lock-ahead
then evicts other file pages, so in the full state the open also skips
`750`'s 1.8 s re-read.

Server regime (`750`'s test, root-free start, statics snapshots around B):

| Run | B sweep with `760` | B sweep with `750` | statics around B, `760` |
|---|---|---|---|
| no other reads | 7.88 / 7.68 s | 8.58 / 7.88 s | 9601 -> 9601 MiB |
| 20 GiB of other reads between A and B | 8.01 / 8.10 s | 8.39 / 8.26 s | 9601 -> 9601 MiB (`750`: 8386-8724 before B) |

README sweep preview: `readme_bench.py sweep`, same protocol and columns,
05:20-06:15. Every sf run decided "lock". The first 2048 tokens, in t/s:

| Column | `750` (README table) | `750` + `760` |
|---|---|---|
| sf | 144.4 | 179.7 |
| sf + copy | 188.8 | 241.8 |
| sf `80GB` | 153.5 | 183.3 |
| `max_performance_82` | 188.9 | 242.1 |

Every later frontier, generation and steady decode stayed within 1-2% of the
`750` table. With the lock, `80GB` no longer gains on the first frontier. The
summary is in the session scratchpad (`night/readme-sweep-760`). When `760`
lands, the README tables are re-measured.

256K sessions on the landing tree: bench, the copy, `--boost`,
`--ctx-alloc 262144`, one frontier of 245760 tokens and 256 decoded, peak by
`speed-bench/residency/memsample.py` (0.25 s samples):

| Cache | planned | peak wired | under the limit | min free | prefill | steady decode |
|---|---|---|---|---|---|---|
| `82GB` | 101.26 GiB | 102.42 GiB | 6.4 GiB | 0.11 GiB | 801.6 t/s | 29.8 t/s |
| `80GB` | 99.26 GiB | 99.55 GiB | 9.3 GiB | 0.12 GiB | 810.4 t/s | 29.7 t/s |

Both locked the statics and every cache slot; pressure stayed at level 1
(normal). The probe's 105.66 GiB at 256K was the README sweep shape
(frontiers up to 32K in a 256K allocation): the GPU's transient wiring above
the plan was larger there than in one long session.

## 770 short appends as one sweep (2026-11-07)

Upstream's `ds41_prefill_count` runs any append under 1024 rows token by
token once the session holds context and the expert cache has at least half
of all routed experts (7680 slots). `80GB` (7810) and `82GB` (8026) are both
above that, so every chat turn under 1024 tokens prefilled at the decode rate:
an 891-token CLI turn at 27.4 tokens/s.

Probe, one bench session per run at `80GB` and 32K allocated: a 2048- or
8192-token context, then appends of 64-1000 tokens with 16 decoded tokens
after each. Token-major is the old warm minimum (1024); sweep is
`DS4_METAL_V41_WARM_APPEND_MIN=32`. ABBA, two runs per mode, each from 47 °C.
Time to first token is prefill plus the first decoded token, median:

| append | 2K token-major | 2K sweep | 8K token-major | 8K sweep |
|---|---|---|---|---|
| 64 | 2.0 s | 6.2 s | 2.0 s | 6.3 s |
| 128 | 4.2 s | 6.3 s | 4.2 s | 6.2 s |
| 256 | 8.1 s | 6.5 s | 7.9 s | 6.5 s |
| 384 | 12.7 s | 6.9 s | 12.6 s | 6.8 s |
| 512 | 15.9 s | 6.6 s | 16.2 s | 6.8 s |
| 768 | 24.4 s | 6.8 s | 24.5 s | 6.8 s |
| 1000 | 32.6 s | 7.0 s | 32.6 s | 6.9 s |

A sweep costs 6.0-6.7 s of prefill whatever its length, plus a first token of
0.19-0.24 s (0.03 s after token-major rows). Token-major costs 31-32 ms per
row at both contexts. The break-even is about 200 rows. The two runs of each
cell differ by at most 0.5 s. Under single-box streaming the warm minimum is
now 256, the cold minimum; `DS4_METAL_V41_WARM_APPEND_MIN=1024` restores
upstream's schedule, and its bench logits at 2048, +448 and +896 (and after
16 decoded tokens) are bitwise `main`'s. With the default the argmax after
both appends is unchanged, the logits differ by up to 1.37, and the 16 greedy
tokens diverge.

Harness A/B, A `main` (`b148f20`), B `770`, `82GB`, kinds
`append,decode,cold-5000,cold-10000`, `--output-change --cache-policy-change`
(the +300 append now sweeps, so the cache state at frontier 5300 differs by
design: 8682 against 74028 hits), 2700 s, 34 valid pairs, none dropped, GPU at
a median 1442 MHz, Nominal:

| metric | A | B | gain | 95% CI |
|---|---|---|---|---|
| append +300 | 9.62 s | 6.24 s | +52.3% | +38.5% .. +56.0% |
| append +1500 | 7.83 s | 6.68 s | +17.4% | +16.9% .. +18.5% |
| append, prefill 5000 (detail) | 13.0 s | 12.8 s | -0.1% | -0.7% .. +6.3% |
| decode 2048 | 30.4 | 30.4 | +0.9% | -0.9% .. +2.0% |
| decode 8192 | 31.3 | 31.1 | -0.4% | -0.6% .. +0.1% |
| ttft 5000 | 12.6 s | 12.7 s | -0.2% | -3.0% .. -0.0% |
| ttft 10000 | 22.6 s | 22.7 s | +0.0% | -0.3% .. +0.8% |

`cold-5000` and `cold-10000` take the same schedule in both builds (a first
call of 5000 rows, and 8192 rows plus a 1808-row tail, both above either
minimum), so their rows measure noise. The +1500 append follows the +300 one,
and runs faster after a sweep than after token-major rows.

Record row: `| sf/770-v41-short-append-sweep | 2026-11-07 | b148f20 | DeepSeek-V4.1-Flash-1017-IQ2_XXS-Q2_K-imatrix.gguf | 34 | CHANGED | 30.4 (+0.9%) | 31.1 (-0.4%) |  |  | 12.7 (-0.2%) |  | 22.7 (+0.0%) | 6.24 (+52.3%) | 6.68 (+17.4%) |  |  | 67.7 (-0.2%) |`

## 800 upstream 2c2efba against this child on 1214 (2026-12-15)

Three builds on the 1214 Q2 GGUF:
- U0, upstream `9954874` (this child's merge-base);
- U1, upstream `2c2efba` (16 commits later);
- C, this child's `main` at `14d60a1e`.

They ran through `speed-bench/readme_bench.py`, whose protocol replaces the
scratch script of the change's design D2. Its `ds4` column runs upstream's
`ds4-bench` with the same flags. The README protocol applies: 80GB cache,
`fanboost` cool-down to a measured target, one block per build from an
emptied file cache with two discarded warm-ups, three measured runs,
medians. Commands:

```sh
python3 speed-bench/readme_bench.py sweep --ds4 <up-2c2efba> --columns ds4,sf --runs 3
python3 speed-bench/readme_bench.py sweep --ds4 <up-9954874> --columns ds4 --runs 3
python3 speed-bench/readme_bench.py short --ds4 <up-2c2efba> --columns ds4,sf --runs 3
python3 speed-bench/readme_bench.py short --ds4 <up-9954874> --columns ds4 --runs 3
```

The two U0 runs follow the U1/C runs, separated by their own cool-downs.
`fanboost` re-enabled its thermal protection once between invocations, and
those runs were repeated after `fanboost pause`.

| Metric | U0 `9954874` | U1 `2c2efba` | C `main` | U1/U0 | C vs U1 |
|---|---:|---:|---:|---:|---:|
| prefill 2048 t/s | 123.8 | 191.2 | 180.8 | +54% | -5.4% |
| prefill 4096 t/s | 114.9 | 245.5 | 236.3 | +114% | -3.7% |
| prefill 8192 t/s | 215.7 | 321.6 | 424.8 | +49% | +32.1% |
| prefill 16384 t/s | 355.7 | 457.9 | 613.7 | +29% | +34.0% |
| prefill 32768 t/s | 504.4 | 599.1 | 738.8 | +19% | +23.3% |
| steady decode 2048 t/s | 16.4 | 24.3 | 31.9 | +48% | +31.4% |
| steady decode 8192 t/s | 21.6 | 26.5 | 32.5 | +23% | +22.8% |
| steady decode 32768 t/s | 21.2 | 23.0 | 31.0 | +8% | +34.6% |
| first token 2048 ms | 3400 | 665 | 151 | 5.1x | 4.4x |
| first token 8192 ms | 2349 | 385 | 139 | 6.1x | 2.8x |
| short: ttft 512 s | 14.8 | 7.3 | 12.0 | 2.0x | -39% |
| short: append +512 at 512 s | 20.0 | 19.8 | 6.9 | 1.0x | 2.9x |
| short: append +512 at 1024 s | 19.5 | 19.2 | 6.8 | 1.0x | 2.8x |

The 16 commits make upstream much faster, but this child stays ahead in
decode, in the first token, in prefill from 8192 and in chat-sized appends.
That is `770`'s 256-row warm minimum, while upstream runs appends under
1024 rows token by token. U1 wins in two places:
- a cold 512-token prompt, 7.3 s against 12.0, which is `977ed6d` and
  `2c2efba`'s selective one-tile reads;
- one- and two-tile prefill (2048, 4096), by 4-5%.

The sf first-token column is noisy (spread up to 155% at 16384); its order
of magnitude is not in doubt.

No output check was run (design D5). The sync's parity oracle compared C
with U0, and the U0/U1 question stays with each group's own bitwise test.

Verdicts (design D4):

| Group | Scenario | U1/U0 | C vs U1 | Verdict |
|---|---|---:|---:|---|
| `850` last tile | prefill above 8192 with a partial tile | +19..49% | C ahead 23-34% | keep place: the sweep's 16384/32768 have no partial tile; `850`'s own A/B decides |
| `840` short prompts | ttft 512; prefill 2048/4096 | 2.0x; +54/+114% | C behind 39%; 4-5% | **up**: the only scenario where U1 beats C clearly |
| `810` decay 96 | decode | +8..48% | C ahead 22-35% | keep: the gain is spread over many decode commits |
| `830` readahead | decode, first token | as above | C ahead | keep, low expectation |
| `820` attention submit | decode | as above | C ahead | keep |
| `860` reserve lend | decode cache | as above | C ahead | keep last |

The segment start row (A/A on `main`) is not part of this record. Every
change of the series measures against its own `main` worktree.

## 850 last tile in the same pass (2026-12-16)

Port of upstream `4dd489e`: from 8192 rows, a partial last tile at or above
the warm minimum rides the same SSD pass instead of a second one. The tile
keeps the matrix partitions (`ds41_encoder_chunk_cap` on the whole-tile
prefix) and the decoder-suffix bounds of the two-pass schedule, so the
output is bitwise identical: `make test-deepseek41-last-tile-pass` compares
state and logits at 10000 and after a +2500 append, then 16 decode steps
(10000: 22.5 -> 16.1 s in the test's own cold session).

Harness, A = `main` + docs (`800` tree), B = `850`, `--kinds cold-10000
--guards guard-16896 --bitwise`, 1800 s budget. Tokens and logits were
identical in every run. The run omitted `--cache-policy-change`, which this
change needs: one pass instead of two changes the expert-cache lookups (hit
rate A 0.515, B 0.321 at 10000), so the harness dropped every pair. The raw
timed runs, 29 A and 30 B in A B B A quads:

| metric | A median (range) | B median (range) | gain |
|---|---:|---:|---:|
| ttft 10000 (s) | 27.2 (26.7-27.8) | 22.8 (22.3-23.4) | +19.3% |
| guard ttft 16896 (s, one pair) | 35.7 | 29.4 | +21% |

The ranges do not overlap. A rerun with `--cache-policy-change` (900 s,
12 pairs, no pair dropped, bitwise) gives the interval:

| metric | A | B | gain | 95% CI |
|---|---:|---:|---:|---|
| ttft 10000 (s) | 21.6 | 17.8 | +21.2% | +20.7 .. +23.5 |
| first token 10000 (ms) | 182.8 | 173.1 | +7.8% | -2.8 .. +12.8 |
| guard ttft 16896 (s, one pair) | 30.0 | 24.7 | +21.6% | |

The absolute times are lower than in the first run (a cooler machine at
02:00, thermal Nominal more often); the ratio holds.

## 840 tails in the same pass (2026-12-16, S1)

Port of upstream `5cbfdf9` on top of `850`. A 32-255-row tail after whole
tiles (2048 < n <= `carry_cap`) runs inside the SSD pass with the
single-token kernels: per tile, `scalar = off >= prefix && count < 256`
turns the batch flags off. The decode cache is seeded from the last whole
tile as well as from the tail. `make test-deepseek41-row-tail` compares
state and logits at 2300 (2048 + 252) and after a +4224 append (4096 + 128),
then 16 decode steps: bitwise (2300: 22.2 -> 12.2 s in the test session).

Harness, A = `850`, B = `840`, `--kinds tail,append-small,short --bitwise
--cache-policy-change`, 2700 s, 51 valid pairs, tokens and logits identical.
`tail` and `append-small` are kinds added by this change.

| metric | A | B | gain | 95% CI |
|---|---:|---:|---:|---|
| ttft 2300 (s) | 19.1 | 12.6 | +52.0% | +47.1 .. +54.4 |
| first token 2300 (ms) | 28.9 | 184.4 | -84.3% | -85.6 .. -81.4 |
| append +150 (s) | 4.50 | 4.37 | +1.0% | -0.7 .. +6.5 |
| ttft 512 (s) | 11.1 | 11.0 | +0.3% | +0.0 .. +0.6 |
| append +512 at 512 (s) | 6.33 | 6.29 | +0.4% | +0.0 .. +1.1 |
| append +512 at 1024 (s) | 6.13 | 6.11 | +0.3% | +0.0 .. +0.5 |

The first token after the prompt pays 155 ms. A tail that used to run
token by token after the sweep warmed the decode cache (hit rate 0.873); in
the pass it does not (0.501). On a 2300-token prompt that is 6.5 s saved
against 0.16 s lost. A 150-token append stays under the 256-row minimum
and is unchanged, as are the `short` shapes (whole sweeps already).
S2 (grouped short prompts) and S3 (selective delivery) are in the next
section.

## 840 short prompts and selective delivery (2026-12-16, S2 and S3)

Before this change every sweep read all 384 experts of each layer, minus
those the decode cache held. S3 routes a one-tile sweep's layer first and
delivers only the experts its rows selected; S2 runs a 64-255-row first
prompt as one such pass with the single-token kernels. Upstream `977ed6d`,
`95dcfa3`, `8844e24` and the Q2 half of `2c2efba`, rewritten on this child's
explicit two-slot buffers (`ds41_selective_deliver`): upstream's code sits on
its `ds4_gpu_stream_layers`, which is not here.

**Count** (task 1.4, no timing: the prefill profile, 82GB cache, appends
after 5000 tokens of context). Per layer, the distinct experts a sweep
selects that the decode cache does not hold, over the experts a whole-layer
delivery reads from disk:

| Append | novel | `ds4_server.c` | mixed |
|---|---:|---:|---:|
| +64 | 7.2 of 186 (0.04) | 0.04 | 0.12 |
| +150 | 0.08 | 0.05 | 0.08 |
| +300 | 24.9 of 195 (0.13) | 0.14 | 0.20 |
| +512 | 55.8 of 207 (0.27) | 0.22 | 0.25 |
| +1000 | 77.3 of 212 (0.37) | 0.49 | 0.51 |

Of a whole layer, 64 rows select 21-27% of the experts and 512 rows about
half (a cold 512-token prompt: 186 of 384). So a sweep's read is not a fixed
cost: on a warm cache a chat-sized append needs 4-25% of the bytes it read.

**S3 harness.** A = `main` (`9a3bc422`), B = S3 alone, `--kinds
append,short,decode --guards guard-decode --bitwise --cache-policy-change`,
2700 s, 29 pairs, tokens and logits identical, cache hit rates equal.

| metric | A | B | gain | 95% CI |
|---|---:|---:|---:|---|
| append +300 (s) | 6.21 | 2.64 | +134.7% | +134.4 .. +139.9 |
| ttft 512 (s) | 11.6 | 8.01 | +44.8% | +42.8 .. +46.4 |
| append +512 at 512 (s) | 6.46 | 3.31 | +95.3% | |
| append +512 at 1024 (s) | 6.11 | 3.24 | +92.2% | |
| append +1500 (s) | | | +0.6% | over the limit: whole layers |
| decode 2048 / 8192 | | | +0.5% / +0.0% | |
| first token 2048 (ms) | | | -9.6% | -22.5 .. +0.7 |
| guard decode | | | +0.3% | |

**Limit.** The same build with `DS4_METAL_V41_SELECTIVE_SWEEP_MAX=2048`
against the default 1024, `--kinds append`, 24 pairs, bitwise: append +1500
6.41 -> 6.65 s, -3.5% (-3.8 .. -3.3); append +300 unchanged. At 1500 rows a
layer selects enough experts that reading them after the router costs more
than reading the whole layer while the previous one computes. The limit
stays 1024.

**S2 harness, first prompts.** A = `main`, B = S2 and S3, kinds `short-96`,
`short-128`, `short-150` (one cold prompt each, added by this change),
`--bitwise --cache-policy-change`, 1800 s, 19 pairs, bitwise:

| metric | A | B | gain | 95% CI |
|---|---:|---:|---:|---|
| ttft 96 (s) | 7.44 | 6.19 | +20.3% | +17.8 .. +20.9 |
| ttft 128 (s) | 8.77 | 7.43 | +17.6% | +15.9 .. +19.4 |
| ttft 150 (s) | 9.62 | 8.19 | +17.5% | +16.9 .. +18.2 |
| first token 96 / 128 / 150 (ms) | 55 / 37 / 31 | 151 / 143 / 137 | | |

The first generated token pays about 100 ms, as after S1's tail: the pass
seeds the decode cache instead of warming it token by token. 64-95 rows
were not measured; the threshold is upstream's 64.

**S2 on appends: not kept.** With S2 also scheduling 64-255-row appends
(upstream does), kinds `append-small` and `append-tiny` (5000 tokens, then
+64, +128, +192), 29 pairs, bitwise: append +64 -27%, +128 -15.8%, +150
-7.5%, +192 -5.9%, each with a first token about 100 ms later and a lower
decode hit rate (0.870 -> 0.413). With the cache warm a token costs about
28 ms here, so 150 tokens cost less than one pass. S2 is limited to a
session's first prompt (`!g->pos`), and `770`'s 256-row warm minimum stays.

**Tests.** `make test-deepseek41-selective-sweep` runs 150 cold, then appends
of 300, 512, 1000, 150 and 64 with every undelivered expert overwritten
with 0xFF, against a session limited to whole layers and token-by-token
short prompts: states and logits bitwise at each frontier, then 16 decode
steps. Removing one expert from the delivery turns it red ("frontier 300:
state span 9 differs"). In the 32 GiB test session: 150 cold 6.6 -> 5.7 s,
+300 8.0 -> 3.9, +512 7.9 -> 4.9, +1000 8.2 -> 7.1. The poison caught one
real error: a short sweep ran the batched kernels until it was marked as
single-token rows, since `prefix` equals the row count below 8192. With
the explicit buffers forced off (a test-only hack), a grouped first prompt
falls back to whole layers through mmap: still bitwise, but 150 rows took
16.5 s against 8.6 token by token. The reserve is sized for two layers, so
this needs a cache setting that shrinks it.

**Not done.** S3b, upstream `f45833a`'s guessed reads of the next layer,
needs the forecast router of `a646358`, which `830` did not port. Its
ceiling is the distance to upstream on a cold 512-token prompt (8.0 s here,
7.3 s in `800`'s table); `870` measures that distance again.

## 830 decode read-ahead (2026-12-16, S0)

Gate measurement only, on upstream `2c2efba` (`ds4-bench`, 1214, `82GB`,
`--ctx-start 2048 --ctx-max 8192 --step-incr 6144 --gen-tokens 256`), read-
ahead forced on (`DS4_METAL_V41_SSD_LOOKAHEAD=1`) and off (`=0`), order
1 0 0 1 1 0 0 1, 45 s between runs. Steady decode, t/s:

| ctx | on | off | median on/off |
|---|---|---|---:|
| 2048 | 24.64 24.96 24.67 24.95 | 25.40 25.68 25.01 25.23 | 0.980 |
| 8192 | 25.34 25.81 25.71 25.42 | 25.01 26.21 26.22 26.18 | 0.976 |

The first token after the prompt was unchanged (700 against 722 ms at 2048,
351 against 338 at 8192). Below the 1.02 gate: the change closes without a
port (tasks 1.3 and group 2 not run).

## 820 attention submitted before the router (2026-12-16)

Port of upstream `7ee4189`: in streamed single-box Q2 decode,
`ds4_gpu_flush_commands()` after attention and before the HC mix, so the
GPU runs attention while the CPU encodes the router batch; the end-of-layer
flush stays. The S0 timeline probe of the design was skipped: the port is
19 lines, and the harness decides directly. Switch test
(`DS4_METAL_DISABLE_V41_ATTENTION_SUBMIT`) bitwise at prefix 511 and 2047.

Harness, A = `main` (`800` tree), B = `820`, `--kinds decode --guards
guard-decode --bitwise`, 1800 s, 14 pairs:

| metric | A | B | gain | 95% CI |
|---|---:|---:|---:|---|
| decode 2048 (t/s) | 33.9 | 33.9 | -0.1% | -0.2 .. +0.0 |
| first token 2048 (ms) | 173.6 | 180.8 | -3.3% | -5.8 .. -1.6 |
| decode 8192 (t/s) | 33.7 | 33.7 | +0.1% | -0.2 .. +0.2 |
| first token 8192 (ms) | 172.2 | 170.1 | -2.2% | -13.7 .. +2.0 |
| guard decode 2500 (one pair) | 34.6 | 34.8 | +0.4% | |

Not kept.

## 860 prefill reserve lent to decode (2026-12-16)

Port of upstream `bc6d1c6`: a decode token lends the idle prefill reserve
(7.12 GiB) to the expert cache as extra slots, allocated lazily and locked
as claimed, in slabs never shared with permanent slots; the next sweep
synchronizes, clears the borrowed entries, unlocks their pages and frees
their slabs before it allocates its explicit buffers. S0: those buffers
are allocated per sweep and freed at its end (`ds41_prefill_expert_buffers_free`),
so the reserve is idle between sweeps. The child keeps every owned slab in
the residency set of `40`, which upstream does not have: the first port left
the returned slabs in it, and upstream's model-less test caught them as
retained buffers; removing them from the set fixed it. Switch test
(`DS4_METAL_DISABLE_V41_DECODE_RESERVE_LEND`) bitwise at 511 and 2047.

Harness, A = `main` (`800` tree), B = `860`, `--kinds decode,append,
append-medium,cold-5000 --guards guard-decode --bitwise --cache-policy-change`,
1800 s, 4 pairs per kind, thermal Nominal:

| metric | A | B | gain | 95% CI |
|---|---:|---:|---:|---|
| decode 2048 (t/s) | 31.4 | 32.2 | +4.4% | -1.1 .. +6.4 |
| decode 8192 (t/s) | 31.7 | 32.5 | +2.5% | -1.0 .. +4.5 |
| first token 8192 (ms) | 188.0 | 214.9 | -12.4% | -25.8 .. -9.3 |
| first token 7500, after +2500 (ms) | 160.5 | 245.4 | -33.9% | -44.1 .. -23.8 |
| first token 10500, after +3000 (ms) | 166.3 | 235.2 | -32.6% | -43.9 .. -21.7 |
| append +300 / +1500 / +2500 / +3000 | | | -0.8 / -0.5 / -0.2 / +0.2% | all crossing zero |
| ttft 5000 | 12.7 | 12.7 | +0.1% | -0.3 .. +0.5 |

The decode hit rate barely moves (0.903 -> 0.905 over 256 tokens), so the
decode gain is not established, while the first token after every sweep
pays the lazy allocation (the design's gate: no first-token interval wholly
below zero). Not kept; the branch `860-v41-reserve-lend` holds the port.

## 810 expert cache decay and seed weight (2026-12-16)

Upstream `23d2654` sets the V4.1 hotness decay to 96 tokens and the
prefill seed priority to `1 + 7 * (target - n) / target`. Switch test of
the decay variable bitwise at prefix 511 and 2047.

S1, the interval alone, no code: A and B the same `main` tree, B with
`DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS=96`, `--kinds
decode,append,short --guards guard-decode --bitwise --cache-policy-change`,
2400 s, 23 pairs:

| metric | 16 | 96 | gain | 95% CI |
|---|---:|---:|---:|---|
| decode 2048 (t/s) | 33.2 | 33.9 | +1.8% | +1.0 .. +2.9 |
| decode 8192 (t/s) | 32.9 | 33.6 | +1.6% | -0.0 .. +3.1 |
| first token 8192 (ms) | 181.3 | 168.1 | +10.4% | +1.7 .. +12.7 |
| append +300 (s) | 6.02 | 6.02 | -0.3% | -1.1 .. +0.9 |
| append +1500 (s) | 6.17 | 6.01 | +3.0% | +1.4 .. +3.9 |
| append +512 at 1024 (s) | 6.00 | 5.85 | +2.5% | +1.4 .. +3.0 |
| ttft 512, append +512 at 512 | | | +0.2 / +0.4% | crossing zero |
| guard decode 2500 (one pair) | 33.6 | 33.2 | -1.1% | |

Decode hit rate 0.903 -> 0.913. Kept: the constant is 96.

S2, the seed weight, on top of 96 (A `main`, B with the 1..8 line, both
env 96), 24 pairs: decode 2048 +0.8% (-0.7 .. +2.2), decode 8192 +0.5%
(-0.5 .. +3.4), append +300 -1.4% (-1.9 .. -1.1), append +1500 -0.6%
(-1.0 .. -0.2), append +512 at 1024 -1.0% (-1.2 .. -0.4). Not kept
(Rejected ideas). The first S1 attempt was refused by the harness's GPU
temperature preflight after the switch test, the second by a missing model
link in the A tree; the run above is the third.

## Night stack against main (2026-12-16)

The kept changes of the night together (`f0284cb3` wired-lag fix, `850`,
`840` S1, `810`), tip `b30a128d`, against `main` + docs (`800` tree):
`--kinds decode,cold-2500,cold-5000,cold-10000,append,tail --guards
guard-16896,guard-decode --bitwise --cache-policy-change`, 3300 s, 48 pairs,
thermal Nominal, tokens and logits identical.

| metric | main | stack | gain | 95% CI |
|---|---:|---:|---:|---|
| decode 2048 (t/s) | 33.1 | 34.1 | +2.9% | +1.6 .. +5.0 |
| decode 8192 (t/s) | 33.4 | 34.1 | +1.8% | +1.0 .. +3.2 |
| ttft 2300 (s) | 19.1 | 12.3 | +55.2% | +53.1 .. +57.4 |
| first token 2300 (ms) | 29.5 | 168.1 | -82.2% | -83.9 .. -82.1 |
| ttft 2500 (s) | 11.7 | 11.6 | +0.1% | -0.2 .. +0.3 |
| ttft 5000 (s) | 12.3 | 12.3 | +0.1% | -0.1 .. +0.2 |
| ttft 10000 (s) | 21.2 | 17.1 | +24.0% | +23.8 .. +24.4 |
| append +300 (s) | 6.02 | 6.03 | +0.1% | -0.9 .. +0.5 |
| append +1500 (s) | 6.15 | 6.03 | +2.0% | +1.7 .. +3.0 |
| guard ttft 16896 (one pair) | 29.4 | 23.8 | +23.6% | |
| guard decode 2500 (one pair) | 34.5 | 34.9 | +1.2% | |
| e2e (estimate) | 57.9 | 56.3 | +2.9% | |

The other first-token columns cross zero.

## 870 upstream f9d70f7 against this child on 1214 (2026-12-16)

U2 is upstream `f9d70f7`, 40 commits after `800`'s U1 `2c2efba`; C is
`main` at `9a3bc422` (before `840`), with an `840` column on the short
table. Same machine, 1214 GGUF, README protocol (`readme_bench.py`, three
runs after the cool-down, 80GB cache):

```sh
python3 speed-bench/readme_bench.py sweep --ds4 <up-f9d70f7> --columns ds4,sf --runs 3
python3 speed-bench/readme_bench.py short --ds4 <up-f9d70f7> --columns ds4,sf --runs 3
python3 speed-bench/readme_bench.py short --columns sf --runs 3        # from the 840 tree
python3 speed-bench/readme_bench.py sweep --ds4 <up-2c2efba> --columns ds4 --runs 3
```

U2 differed from `800`'s recorded U1 by more than 3% on prefill 4096
(+7.4%) and steady decode 32768 (-4.8%), so U1 was rerun the same evening
(fourth command) and the table uses that pair. The rerun U1 is 1.2% above
`800`'s on prefill 4096 and 3.0% below on decode 32768.

| Metric | U1 `2c2efba` | U2 `f9d70f7` | C `main` | U2 vs U1 | C vs U2 |
|---|---:|---:|---:|---:|---:|
| prefill 2048 t/s | 190.6 | 192.6 | 181.4 | +1.0% | -5.8% |
| prefill 4096 t/s | 248.4 | 263.7 | 319.7 | +6.2% | +21.2% |
| prefill 8192 t/s | 330.0 | 327.5 | 480.7 | -0.8% | +46.8% |
| prefill 16384 t/s | 477.4 | 458.9 | 620.5 | -3.9% | +35.2% |
| prefill 32768 t/s | 606.2 | 602.4 | 736.6 | -0.6% | +22.3% |
| steady decode 2048 t/s | 24.3 | 24.6 | 33.9 | +1.2% | +37.8% |
| steady decode 8192 t/s | 26.6 | 26.4 | 32.6 | -0.8% | +23.5% |
| steady decode 32768 t/s | 22.3 | 21.9 | 32.0 | -1.8% | +46.1% |
| first token 2048 ms | 715 | 703 | 135 | noise | 5.2x |
| first token 8192 ms | 296 | 321 | 128 | noise | 2.5x |

| Short (seconds, ms) | U2 `f9d70f7` | C `main` | `840` | C vs U2 | `840` vs U2 |
|---|---:|---:|---:|---:|---:|
| ttft 512 s | 7.4 | 12.0 | 8.1 | -38% | -9% |
| first token 512 ms | 547 | 144 | 140 | 3.8x | 3.9x |
| append +512 at 512 s | 19.4 | 6.9 | 3.4 | 2.8x | 5.7x |
| append +512 at 1024 s | 18.7 | 6.6 | 3.3 | 2.8x | 5.7x |
| first token after the 1024 append ms | 38 | 135 | 131 | 3.5x slower | 3.4x slower |

First-token columns spread 35-44% between runs (worst metric of both
columns): read them as orders of magnitude. The sweep's 2300 and 10000-token
scenarios are not in either table: C's figures there are the harness
medians of `840` (ttft 2300 12.6 s) and `850` (ttft 10000 22.8 s), not this
protocol, and upstream has none.

Upstream did not move on one box: by reading, every Metal-side commit in
the range is gated by `tp_world == 2` or `!g->streaming` (`1c3a838`,
`788cb74`, `7126512`, `e8a00e4`, `add43a8`, `8a70d84`), and the table
agrees within 4% except prefill 4096. That one is +6.2% in all three runs
(258-279 against 248-250) and no commit in the range reaches the path; it
is recorded, not explained. C leads from 4096 tokens up and in decode
(+23-46%), as at `800`. U2 leads at one 2048 tile (-5.8%, as U1 by -5.4%)
and on the 512-token prompt, where `840` closes most of the gap (12.0 ->
8.1 s against 7.4). Upstream's appends run token by token: 19 s for +512,
with a 38 ms first token afterwards; here a sweep, 3.4 s with `840`, and a
first token of about 130 ms on a cache the sweep did not warm.

## 920 progressive expert dispatch (2026-12-19, S0)

Gate measurement only, on `main` at `05e28b3f` (sync `3ac9b79`), 1214,
`82GB`, `--ctx-alloc 32768`, no `--boost`, one run each:

```sh
DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY=1 DS4_METAL_STREAMING_EXPERT_SPLIT_PROFILE=1 \
  ./sf-ds4-1flash-bench --ssd-streaming --ssd-streaming-cache-experts 82GB --ctx-alloc 32768 \
  --prompt-file speed-bench/promessi_sposi.txt --frontiers 2048,8192 -n 256 --cache-stats
DS4_METAL_ENCODER_TIMELINE=<file> ./sf-ds4-1flash-bench ... --frontiers 2048 -n 16
```

| | decode 2048 | decode 8192 |
|---|---:|---:|
| steady t/s (profilers on) | 31.72 | 32.51 |
| miss layers per token | 3.44 | 2.96 |
| missing experts per miss layer | 1.06 | 1.06 |
| read wait per miss layer (`missing_load_avg`) | 0.757 ms | 0.651 ms |
| resident wait per miss layer (`missing_wait_avg`) | 0.003 ms | 0.006 ms |

Over the 1639 split layers, 1545 missed one expert, 85 two, 9 more. The
first missing slot in router order is slot 5 in 797 of them, and slots
0-4 are resident before it on average 4.11 of 6. GPU time per dispatch on
the encoder timeline (an upper bound: the timeline serialises passes),
median: masked pair over six slots 107 us, over the missing slot alone
29-46 us; masked down over six slots 65 us.

Ceiling per miss layer: the missing pair under the down read (about 35 us)
plus the resident-prefix share of down (4.11/6 of 65 us, about 44 us), and a
resident wait of about zero: about 80 us. Per token that is 3.44 x 80 = 275
us of 31.5 ms (0.87%) at 2048 and 2.96 x 80 = 237 us of 30.8 ms (0.77%) at
8192, above the 0.5% gate. Both parts are upper bounds: the missing pair
moves only by the time the down read outlasts gate and up, and the split down
adds a pass and the lane-sum traffic. The port goes ahead; the A/B decides.

## 920 progressive expert dispatch (2026-12-19, A/B)

`a804790`, `a6de644` and `f231d4e` cherry-picked onto `05e28b3f` (B) against
`05e28b3f` (A), harness defaults (`82GB`, 74.4 GiB, 8026 slots, ctx 32768):

```sh
python3 speed-bench/ab_bench.py --a <main> --b . --kinds decode,cold-2500 --bitwise --budget 3600
```

3563 s, 112 runs, 54 valid pairs, none dropped; GPU 1225-1619 MHz (median
1469), thermal Heavy to Nominal; tokens and logits bitwise identical.

| metric | A | B | gain | 95% CI | n |
|---|---:|---:|---:|---|---:|
| decode 2048 | 30.5 | 31.0 | +2.5% | +1.5 .. +3.2% | 28 |
| decode 8192 | 30.4 | 30.7 | +1.2% | +1.0 .. +1.7% | 28 |
| ttft 2500 | 11.9 s | 11.9 s | -0.0% | -0.1 .. +0.1% | 26 |
| first token 2500 | 190.1 ms | 148.8 ms | +20.6% | -1.5 .. +28.6% | 26 |

The first tokens after 2048 and 8192 moved within noise (+1.8%, -0.5%). The
e2e estimate is +0.6% (unmeasured prompt lengths held at reference). The
gain is above S0's ceiling of 0.8-0.9%: the timeline's per-dispatch times
did not count the wait between the end of a read and the next submission,
which the progressive path also removes. Decode gains with every CI above
zero and no metric below: kept under the intake rule (about 250 runtime
lines). D3 alone was not measured, since D3 and D4 together are well
outside resolution and share one switch, as upstream.

## 930-980 upstream review (2026-12-25)

Model 1214, SSD streaming. Each branch against `main` at `41f61adc`.

**970 S4, fp16 compressed KV rows (#1279).** `ab_bench.py --bitwise`, `82GB`,
26 valid pairs, 4 dropped for GPU frequency; tokens and logits identical.

| Metric | main | fp16 | Gain | 95% interval | Pairs |
|---|---|---|---|---|---|
| decode 2048 | 30.7 t/s | 30.6 | +0.4% | -1.1 .. +2.7 | 8 |
| decode 8192 | 31.1 t/s | 31.0 | +0.8% | -2.3 .. +3.0 | 8 |
| append +300 | 2.77 s | 2.71 | +1.0% | -0.0 .. +2.0 | 8 |
| append +1500 | 6.30 s | 6.30 | +0.2% | -1.4 .. +1.1 | 8 |
| ttft 5000 | 13.1 s | 13.1 | +0.5% | -0.8 .. +1.1 | 10 |

No speed change; it is kept for space. An 80K checkpoint goes from 525 to
320 MB (-39%), context buffers at 100000 tokens from 8822 to 8578 MiB. A file
written by `main` loads and gives the same answer.

**980, sampler without sorting (#1469).** 256 score rows of a decode after 2048
tokens, min-p 0.05, top-k and top-p off, CPU time per token: 487 to 53 us at
temperature 1, the same at 0.6 and 2; tokens and random state identical.
512 tokens at a fixed seed give the same text. Greedy decode is untouched, so
the harness does not see it.

**950 S5, vision attention (#1274).** Encoder time, median of 7:

| Image rows out | main | new |
|---|---|---|
| 169 (earth) | 304 ms | 153 |
| 480 (text) | 2190 ms | 603 |
| 748 (screenshot) | 5579 ms | 1153 |
| 943 (3840x2160) | 10182 ms | 1900 |

The kernel is within 1e-6 relative RMS of a double-precision reference, but
the final embeddings move by 1.2-3.1%. That is the encoder's own sensitivity:
the old kernel with its output changed by 5e-7 moves them by 1.2-2.6%, since
each layer rounds to BF16. Four of five fixture answers are identical, one is
worded differently; the perturbed old kernel also rewords one. The largest
query, key or value over six images is 13.75, against fp16's 65504, so
#1440's F32 tiles are not needed.

**Parity against upstream `dd23541`.** Ten of eleven prompts token-identical;
the eleventh differs only through `940`'s tokenizer (docs/upstream-prs.md,
Child divergences). The speed gate tripped on the short-answer prompts 3, 4
and 5, as at the `3ac9b79` sync; five alternating runs of `main` before and
after these changes give 18.5/18.4, 25.9/25.9 and 12.9/12.6 t/s.

## 900 one-tile prefill against upstream (2026-12-26)

Upstream `dd23541` and this child at `efc64178`, 1214, `80GB`, bench sweep
2048 and 4096 with 128 tokens, the prompt text of the README tables. Blocks
ds4, sf, sf, ds4; each block starts from an emptied file cache, then two
warm-ups, two timed runs and one probed run; every run starts at 52 C or
less, except two at 56 and 70.

| Prefill t/s (medians of 4) | ds4 | sf | |
|---|---:|---:|---:|
| 2048 tokens | 197.2 | 172.3 | -12.6% |
| +2048 at 2048 | 277.7 | 301.8 | +8.7% |
| 2048 tokens, first run on an emptied file cache (2 runs) | 170.1 | 163.3 | -4.0% |

Where the first 2048 rows go (probed runs, s over 40 layers; both probed runs
of a build agree within 0.1 s, and the probes do not change the speed):

| | wait for the experts | Engram | GPU | cache seed | total |
|---|---:|---:|---:|---:|---:|
| ds4 | 2.8 | 0.3 | 4.3 | 2.9 | 10.3 |
| sf | 6.0 | 0.8 | 4.3 | 0.3 | 11.4 |

**The gap is the drive, not the compute.** Both builds read 3.56 GiB per
layer, 142 GiB in all, while the GPU works 100 ms on the layer before. ds4
gets a layer in 248 ms, this child in 270; ds4 seeds its decode cache more
slowly, but behind the same read, so it costs it nothing.

**ds4's layer is shorter because part of it is in the file cache.** Before a
run, 31.4 GiB of the GGUF are resident after a ds4 run and 17.6 after one of
this child. ds4 also reads through `F_NOCACHE`, from addresses that are not
page-aligned, and such a read leaves about a quarter of its range behind
(`268`). `268` ended that here because the pages it left pushed the static
weights out. Since `760` the statics are locked, so the reason is gone.

**Verdict.** `86800a7` (two layer buffers) and `008c516` (cached experts not
read again) are not the cause: no expert is cached in a process's first
prompt, and the buffers do the same work. The gap is a fresh process's: see `990`.

## 910 next-layer forecast in selective sweeps (2026-12-26)

Upstream `f45833a`, on this child's explicit buffers: in a sweep of up to
1024 rows, layer `il`'s FFN input also goes through layer `il+1`'s router,
and the experts it picks (at most `64 + rows/8`, ranked over the rows) are
read while layer `il` computes. The next layer's own router decides what is
used; what was not guessed is read before its experts run. One difference
from upstream: the forecast runs on the GPU while the drive already reads
the experts that are certain, so it delays no read.

A/B against `main` `efc64178`, `82GB`, 1214, 53 valid pairs, bitwise:

| Metric | A | B | Gain | 95% CI | n |
|---|---:|---:|---:|---|---:|
| ttft 96 | 6.66 s | 4.63 s | +42.8% | +38.8 .. +46.0 | 10 |
| ttft 128 | 7.71 s | 5.55 s | +39.1% | +37.2 .. +40.1 | 8 |
| ttft 150 | 8.52 s | 6.21 s | +36.4% | +35.2 .. +37.5 | 8 |
| ttft 512 | 7.56 s | 6.06 s | +24.7% | +24.3 .. +25.2 | 10 |
| append +300 | 2.61 s | 2.47 s | +5.6% | +4.4 .. +6.8 | 8 |
| append +1500 | 6.20 s | 6.19 s | +0.7% | -0.1 .. +2.5 | 8 |
| append +64, +128, +192 | | | +0.3, +1.3, +1.6% | token by token, not touched | 9 |

Decode hit rates are equal in every kind. The gain falls as the cache warms:
an append finds most of its experts in RAM.

Against ds4 `dd23541`, bench 512 to 1536 in steps of 512, `80GB`, this change
together with `720`, medians of 3 after two warm-ups per build, `fanboost`'s
thermal protection on (so not the README protocol):

| Prefill | ds4 | sf |
|---|---:|---:|
| 512-token prompt, fresh process | 6.8 s | 5.7 s |
| +512 at 512 | 19.2 s | 3.2 s |
| +512 at 1024 | 18.5 s | 2.7 s |

`make test-deepseek41-selective-sweep` now runs twice, the second time with
`DS4_METAL_TEST_V41_WRONG_FORECAST=1`, which reads only experts the forecast
did not pick: states and logits stay bitwise at every frontier in both, with
every unselected expert overwritten.

## 990 a share of the experts kept in the file cache (2026-12-26, not kept)

The prefill reader took the experts below a fixed id, the same in every
layer, through the file cache instead of `F_NOCACHE`
(`DS4_METAL_V41_PREFILL_CACHED_GIB`, scratch switch).

One process per run (`80GB`, bench 2048 and 4096, medians of 4, the file cache
emptied before each block):

| Share | prefill 2048 | +2048 at 2048 | steady decode |
|---|---:|---:|---:|
| 0 | 172.0 | 302.5 | 34.8 / 34.5 |
| 8 GiB | 183.5 | 317.3 | 34.8 / 34.5 |
| 14 GiB | 186.0 | 323.2 | 34.8 / 34.3 |
| 20 GiB | 177.4 | 314.3 | 32.5 / 32.1 |

One server that stays up (`82GB`, 32K), eight different prompts of 2059-2286
tokens with 150-token answers, medians of requests 4-8:

| Share | prompt tokens / time to first token | decode |
|---|---:|---:|
| 0 (2 servers) | 260.6, 258.6 | 31.7, 31.4 |
| 8 GiB (2 servers) | 258.6, 257.4 | 31.0, 31.0 |
| 14 GiB (1 server) | 256.7 | 30.7 |

In a server the decode cache holds about half of every layer and the sweep
copies those experts from it, so the drive no longer sets the pace; the
share only takes file cache from the decode misses. The gain belongs to the
first prompt of a process, which is not the state that counts
(`AGENTS.md`). The same holds for the 2048 row of the table against ds4.

## 720 deferred HC weights and one RoPE table per token (2026-12-26)

Upstream `26335c7` (attention half) and `f0b4f55`, which upstream runs only
with the model resident (`!streaming`). Neither spans an expert read, so both
run here under streaming:
- the block input's collapse and norm go first, and the block's
  hyper-connection weights run inside the query projection's dispatch, with
  the KV row's rope and store;
- one cos/sin table per token; the attention reduce writes its heads already
  rotated back, and the index query is rotated and quantized in one dispatch.

Fixed start temperature, one bench process per run, prompt 2048, 400 tokens,
`80GB`, steady decode; each run set is the median of 4 to 6:

| Build | tokens/s | |
|---|---:|---:|
| `main` `efc64178` | 34.70 | |
| this change, both switches set | 34.67 | -0.1% |
| this change | 35.73 | +3.0% |

The six runs of the change lie within 35.71-35.78; the first round after the
warm-up (29.75, 30.45) was still slow for `main` and for the switches-set run.
Before the port, upstream's own tree with the guards lifted gave +1.1% for the
table, +1.3% for the weights and +2.6% for both.

Harness A/B against `main`, `82GB`, two sessions of 4 and 6 pairs (the second
with `910` in B, which does not touch decode), bitwise PASS:

| Metric | Session 1 | Session 2 | Pooled, 95% CI | n |
|---|---:|---:|---|---:|
| decode 2048 | +6.0% | +1.6% | +3.1%, +1.3 .. +6.0 | 10 |
| decode 8192 | +5.2% | +2.5% | +3.6%, +2.2 .. +5.2 | 10 |
| ttft 2500 | -0.0% | | | 4 |

Appends of 64-192 tokens run token by token and gain too (+3.0, +4.2, +6.5%,
2 pairs). `make test-deepseek41-decode-switch` passes for each switch at 64
GiB of cache, and with the cache cut to 43 experts, where nearly every expert
misses. A steered layer keeps the separate path; steered text matches `main`.

## Adding a row

1. `SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh sf-ds4-1flash` from
   the StarForge checkout passes (quality against upstream at the merge-base).
2. `git worktree add ../sf-ds4-1flash-start <start commit of the current segment>`.
3. `python3 speed-bench/ab_bench.py --a ../sf-ds4-1flash-start --b . --kinds
   <the kinds of the change's phase> --guards <the guards>` exits 0 (tokens
   identical to the start, every headline metric of the selected kinds with
   two pairs or more). Use `--bitwise` when the change claims bit-identical
   output. Pool several invocations with `ab_pool.py` when one budget gives
   too few pairs for the claim.
4. Paste the printed row at the end of the current segment. The `step` cell is
   B's branch; the last row of a segment is where the work has got to. Cells
   of kinds not run stay empty.

## Segments

A segment starts with an A/A run on its start commit. A sync that changes
greedy output makes the token gate against the old start commit fail by
design; it then opens a new segment with a new start row, and the previous
segment's rows stay as they are.

### Segment 1

Start commit: the `main` commit on which `20-perf-bench-harness` lands (the
first whose bench has `--frontiers` and `--cache-stats`). Its row is an A/A
run on a worktree of that commit (`--a` and `--b` both the worktree), written
by `30-decode-layer-queue`.

| step | date | B commit | model | valid pairs | correctness | decode 2048 | decode 8192 | ttft 2500 | ttft 3500 | ttft 5000 | ttft 7500 | ttft 10000 | append +300 | append +1500 | guard ttft 16896 | guard decode 2500 | e2e |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| start (A/A) | 2026-09-28 | 7dea5e3 | DeepSeek-V4.1-Flash-Q2.gguf | 6 | PASS | 17.5 (+1.0%) | 18.1 (-1.1%) | 42.5 (+0.9%) |  | 68.7 (-0.5%) |  |  |  |  |  | 18.6 (-1.6%) | 107.9 (+0.1%) |
| 30 decode layer queue | 2026-09-28 | 7dea5e3 + S1 | DeepSeek-V4.1-Flash-Q2.gguf | 6 | PASS (bitwise) | 20.1 (+13.1%) | 20.0 (+13.3%) | 39.7 (+8.4%) |  | 65.8 (+8.7%) |  |  |  |  |  | 21.1 (+15.1%) | 99.9 (+8.8%) |
| 40 SSD expert reads | 2026-09-29 | 5410123 + 40 | DeepSeek-V4.1-Flash-Q2.gguf | 6 | PASS (bitwise) | 21.6 (+30.5%) | 20.2 (+13.4%) | 38.6 (+12.5%) |  | 64.5 (+12.2%) |  |  |  |  |  | 20.6 (+15.9%) | 97.0 (+14.8%) |
| 60 prefill sweeps | 2026-09-30 | 2c733ca + 60 | DeepSeek-V4.1-Flash-Q2.gguf | 19 | PASS (bitwise) |  |  | 33.7 (+26.1%) | 17.2 (+91.0%) | 63.1 (+13.4%) | 23.2 (+85.2%) | 38.3 (+3.2%) | 14.9 (+10.9%) | 11.8 (+44.2%) | 59.1 (+8.6%) | 21.2 (+14.7%) | 99.1 (+10.8%) |
| 70 decode glue fusions | 2026-10-03 | 0d88af9 + 70 | DeepSeek-V4.1-Flash-Q2.gguf | 12 + 33 | PASS (bitwise) | 20.5 (+23.6%) | 20.3 (+19.4%) | 32.4 (+37.5%) | 17.5 (+92.9%) | 62.3 (+21.4%) | 23.7 (+84.9%) | 39.9 (+2.2%) | 14.4 (+21.9%) | 11.9 (+43.7%) | 59.7 (+13.5%) | 21.0 (+22.1%) | 87.4 (+27.4%) |
| 100 prefill weight delivery | 2026-10-04 | 86bac78 + 100 | DeepSeek-V4.1-Flash-Q2.gguf | 13 + 41 | PASS (bitwise) |  |  | 32.0 (+34.4%) | 13.1 (+155.7%) | 55.4 (+32.2%) | 18.6 (+126.4%) | 27.8 (+46.7%) | 14.0 (+24.1%) | 8.14 (+106.7%) | 54.5 (+21.3%) | 22.3 (+27.6%) | 103.9 (+8.0%) |
| 130 decode submission | 2026-10-04 | bfa0ef2 + 130 | DeepSeek-V4.1-Flash-Q2.gguf | 12 + 33 | PASS (bitwise) | 20.4 (+19.5%) | 21.0 (+21.3%) | 29.8 (+42.9%) | 13.7 (+152.9%) | 48.5 (+40.4%) | 21.4 (+120.7%) | 26.2 (+49.0%) | 13.2 (+24.7%) | 8.33 (+110.9%) |  | 21.6 (+23.3%) | 89.4 (+21.3%) |
| 131 readback poll | 2026-10-04 | b59c5dd + 131 | DeepSeek-V4.1-Flash-Q2.gguf | 4 + 3 + 44 | PASS (bitwise) | 22.3 (+29.8%) | 22.5 (+28.1%) |  | 13.3 (+156.7%) |  | 18.9 (+125.8%) | 27.4 (+48.0%) |  |  |  |  | 94.3 (+18.3%) |
| 132 readback split | 2026-10-05 | f8dd83e + 132 | DeepSeek-V4.1-Flash-Q2.gguf | 5 + 51 | PASS (bitwise) | 22.6 (+35.2%) | 22.7 (+34.5%) |  | 13.9 (+146.6%) |  | 19.8 (+122.8%) | 29.3 (+41.9%) |  |  |  |  | 104.3 (+8.5%) |
| 140 dual-drive prefill | 2026-10-05 | 67b75b8 + 140 | DeepSeek-V4.1-Flash-Q2.gguf | 2 + 41 + 1 | PASS (bitwise) |  |  |  | 12.6 (+177.5%) |  | 18.0 (+131.1%) | 25.7 (+54.8%) |  |  |  |  | 103.7 (+8.7%) |
| 145 decode misses | 2026-10-06 | 50ff39c + 145 | DeepSeek-V4.1-Flash-Q2.gguf | 2 + 11 | PASS (bitwise) | 22.3 (+31.4%) | 21.9 (+27.2%) |  |  |  |  | 27.1 (+48.9%) |  |  |  |  | 98.6 (+14.5%) |
| steering series 400-419, gate 420 (steering off) | 2026-10-28 | a4c61a4 | DeepSeek-V4.1-Flash-1017-IQ2_XXS-Q2_K-imatrix.gguf | 11 + 17 + 2 | PASS (bitwise) | 28.7 (+66.3%) | 26.8 (+43.8%) | 27.9 (+50.7%) | 13.4 (+160.5%) | 51.4 (+41.2%) | 17.2 (+134.4%) | 27.2 (+57.7%) | 11.0 (+45.5%) | 7.30 (+137.2%) |  |  |  |

`420-steering-quality-gate` (row above, steering off, against the segment start
`7dea5e3`, `--bitwise`) is three invocations on the 1017 checkpoint, all with
logits bitwise identical and no metric below zero:
- all kinds (11 pairs, tree `d7f9c95`): decode 2048 and 8192, ttft 5000 and
  10000 kept; the other kinds lost their pairs to the clock check (GPU 1006-1240
  MHz against the kind's median) or to `60`'s cache seeding;
- `cold-2500,cold-3500,cold-7500,append` with `--cache-policy-change` (17 pairs,
  tree `a4c61a4`): ttft 2500, 3500 and 7500 kept, append lost every pair to the
  clock check;
- `append` (2 pairs, tree `a4c61a4`): append +300 and +1500, prefill 5000.

Between the first and the second tree only the Makefile's eval targets and
documents changed; no engine file did. The guards and the e2e cell are not
filled: no invocation measured the guard kinds, and each invocation's e2e
held the unmeasured kinds at the reference. The row is a gate, not a speed
claim: the figures are dominated by the performance work since the start.
The `1017` checkpoint replaces the `Q2` file named in earlier rows (the `Q2`
symlink in `gguf/` points at an empty snapshot).

`100-prefill-weight-delivery` (row above, `80` and `90` landed no runtime
code) is two invocations against the start: `cold,append` with the guards
(13 pairs; 3500 and 7500 dropped every pair because `60`'s single sweep seeds
the cache differently, hit rate 0.51 -> 0.32), then `cold-3500,cold-7500`
with `--cache-policy-change` (41 pairs). Its e2e holds decode at the
reference, which `100` does not touch. Parity passed on the candidate tree
(10 prompts, token-identical). The steps are in the "Prefill weight delivery
after 90" section.

`145-dual-ssd-decode-misses` (row above) is two invocations against the
start, with the shared replica environment, at night with the GPU still
throttling (thermal Heavy, 952-1494 MHz). The first, `decode,cold,append`
with the guards, kept 2 of 20 pairs (10000). The repeat on decode, the only
phase `145` changes, kept 11 of 24. The e2e cell is the repeat's, holding
prefill at the reference. Parity passed on the candidate with and without
the replica (10 prompts each). The steps are in "Decode misses after 140".

`140-dual-ssd-prefill` (row above) is three invocations against the start,
all with the shared `--env DS4_METAL_PREFILL_REPLICA=<copy on the TB5 drive>`
(the start tree has no reference to it), on an afternoon with the GPU
throttling (thermal Heavy/Moderate, 947-1518 MHz). The first,
`decode,cold,append` with the guards, kept 2 of 20 pairs (10000); the second,
`cold-3500,cold-7500` with `--cache-policy-change`, kept 41; the repeat of the
empty kinds (`decode,cold-2500,cold-5000,append` with the guards) kept 1, so
its decode (2048 +45.8%, 8192 +26.4%) is a single pair and stays out of the
row. The e2e cell is the second invocation's. Parity passed on the candidate
with and without the replica (10 prompts each; the replica was admitted in
every child run, never in upstream's, but these short prompts run no explicit
sweep). The step's own figures are in "Dual-drive prefill after 132".

`132-gpu-all-hit-continuation` (row above) is two invocations against the
start, again with the GPU throttling (thermal Heavy/Moderate, 905-1513 MHz):
`decode,cold,append` with the guards kept 5 of 20 pairs (decode 3 and
10000 2; the other cold kinds, append and the guards lost every pair to the
clock check), then `cold-3500,cold-7500` with `--cache-policy-change` 51.
The e2e cell is the second invocation's, holding decode and the other
prompts at the reference. Parity passed on the candidate (10 prompts).

`131-decode-readback-spin-wait` (row above) is three invocations against the
start on an evening with the GPU throttling (thermal Heavy, runs down to
575 MHz): `decode,cold,append` with the guards kept 4 of 20 pairs, its
repeat on the kinds left empty 3 of 18, and `cold-3500,cold-7500` with
`--cache-policy-change` 44. Decode is pooled over the first two (5 pairs:
2048 +29.8%, +29.0..+37.2; 8192 +28.1%, +27.7..+28.8). The empty cells lost
every pair to the clock check; `131` does not touch prefill, whose figures
are `130`'s row. The e2e cell holds the unmeasured kinds at the reference.
Parity passed on the candidate (10 prompts).

`130-m5-decode-submission` (row above; `110` and `120` landed no runtime
code) is two invocations against the start: `decode,cold,append` with the
guards (12 pairs; 3500 and 7500 dropped for `60`'s cache seeding, the 16896
guard for the GPU clock), then `cold-3500,cold-7500` with
`--cache-policy-change` (33 pairs). Parity passed on the candidate tree
(10 prompts). Its decode figures are the first since `70` and carry `130`'s
+0.2-0.4%; the steps are in the "Decode submission after 120" section.

`30-decode-layer-queue` keeps one step, #1041's `bd6f912` (queue the decode
layers on one box, commit each without waiting). Its 95% intervals: decode
2048 +12.0..+14.2%, decode 8192 +11.9..+14.7%, ttft 2500 +7.7..+9.2%, ttft
5000 +8.0..+9.4%, all clear of the A/A row. The same-engine schedule bench
agrees: 19.90 -> 23.06 t/s (+15.9%), 273 logit rows bit-identical. The
variant from #1073 (`2a281b0` + `29ce271`: flush every second layer, second
Engram table, no layer-13 drain) measured against it at decode 2048 -3.5%,
decode 8192 -2.0% (one valid pair), ttft 2500 -0.9%, ttft 5000 -0.6%, guard
-0.8%, and was reverted.

The first run after a `--quality --ssd-streaming` CLI run took 780-810 s
instead of about 75 s, twice out of two: that run maps whole layers and
leaves the page cache full. The warm-up absorbs it, but it spends the budget
and the invocation ends inconclusive. Keep `--quality` runs out of the chain
before a harness invocation.

`40-ssd-expert-reads` (row above, against the same start, so it carries `30`
too) measured every step and setting with `ab_bench.py`, D3 shape (`decode`,
`append`, `cold-5000`, guard `guard-decode`, `--bitwise`, 2700 s), sweeps on one
tree with `--b-env`. Correctness steps: #570's pool counters against `main`,
and #1125 against them, both bitwise with no headline interval below zero;
#1125 costs the first token after a sweep about 110 ms (first token 2048
-5.8%). Settings, pooled over the invocations named:

| Setting (B) against A | Invocations | decode 8192 | append +300 | ttft 5000 | Verdict |
|---|---|---|---|---|---|
| read-ahead off | 1 | -0.1% | +0.0% | -0.2% | dropped (all three at or below zero) |
| pread split 4 against 1 | 2 | -0.5% (-0.80..+1.10) | +0.90% (+0.20..+2.42) | +0.76% (+0.42..+2.24) | kept, default 4 |
| pread split 8 against 4 | 1 | -1.0% (-1.4..-0.5) | +0.3% | +0.6% | dropped (decode wholly below) |
| pread threads 18 against 9, at split 4 | 2 | -0.60% (-2.33..+1.02) | +0.35% | +0.66% (+0.44..+1.37) | kept, default 18 (append +1500 +1.27%) |
| split 4 + threads 18 against the S2 tree | 3 pooled with split 4 | +0.30% | +0.85% (+0.25..+2.42) | +0.54% | the step kept |
| slab residency set on | 2 | -0.37% (-0.84..-0.10) | -0.12% | +1.87% (+1.21..+4.84) | kept by the owner as an exception: first token 2048 +82.6%, 8192 +34.8%, e2e +0.9% |

Not measured, by design D7 after the Read path: slabs off and slab size (no
read-time term), `F_NOCACHE` (gives up the page cache the reads use).

`50-ssd-miss-overlap` adds no row: its one code step, #952 `a3043bb`'s early
load (the selected ids read before the shared expert, so a layer's preads run
while the GPU computes it), was bitwise and neutral against `main`, two
invocations pooled: decode 8192 -0.46% (-1.16..+0.25), decode 2048 -1.24%,
append +300 -0.10% (-0.25..+0.45), ttft 5000 +0.02% (-2.49..+0.70). It was
reverted, and the dead `prefetched` consumer it would have fed was deleted.
#849 stayed closed by its gate (Read path, after `40`). The tree that lands
differs from `40`'s only by that unreachable code, so its row is `40`'s.

`60-prefill-sweeps` measured each step against the previous one with
`ab_bench.py`, `--bitwise`, 3600 s; every step was bit-identical. S1a and S1b
change which sweep seeds the decode cache (hit rate 0.51 -> 0.32 after a
3.5K or 7.5K prompt), so they run with `--cache-policy-change`: without it the
first S1a invocation dropped every 3500 and 7500 pair. The S4 kernel steps are
decided on GPU section time (`--sections`, added as the change's tool step;
its A/A at 2048 rows read -0.4%, -1.8..+2.1). Pooled 95% intervals:

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1a one sweep for a batched tail (`798c64f` net, pos > 0 minimum) | 2 | ttft 3500 +79.3% (+70.8..+81.7), ttft 7500 +39.4% (+38.1..+40.2) | ttft 5000 +0.1%, append +0.5% / +0.5%; first token 3500 -1.5%, 7500 -3.9% (colder cache, inside ttft) | kept |
| S1b decoder suffix from 2541 rows | 1 | ttft 3500 +2.6% (+1.7..+4.1), ttft 5000 +2.2% (+1.6..+3.0), ttft 7500 +30.2% (+29.7..+30.3) | guard 16896 +0.6%, guard decode -0.4% | kept |
| S2a `1011874` ratio-1 batch publish | 1 | ttft 2500 +0.6% (+0.3..+1.1), 5000 +0.4% (+0.2..+1.0), 7500 +2.3% (+0.1..+5.4) | 3500 +1.0%, 10000 +1.2% | kept (deletes a line) |
| S2b `ce5a812` batched candidate blocks | 2 | ttft 7500 +1.69% (+0.77..+3.26) | 2500 +0.62%, 3500 +0.09%, 5000 +0.13%, 10000 +0.43%, all across zero | kept |
| S2c `3b7f8f2` select-all short index rows | 1 | ttft 7500 +4.3% (+3.3..+9.7) | 2500 +1.3%, 3500 +0.9%, 5000 -0.2%, 10000 -0.6%, all across zero | kept |
| S3 `bac91c2` + `c12d639` explicit expert buffers | 1 | ttft 2500 +14.2% (+13.7..+15.1), append +1500 +42.6% (+36.0..+43.5) | append +300 -0.17% (-0.30..+0.03), guard decode +1.1%, cache counters equal | kept |
| S4a #758 `heads16_dual_rb16` | 1, sections | `attention core/index` share: 2048 rows (`cold-2500`) -2.0% (-3.6..-0.7), 1452 rows +3.0% (+0.8..+4.5), 2048 rows (`cold-3500`) +1.4% (-5.9..+4.1) | ttft 2500 +1.9% (+0.1..+2.6), ttft 3500 -0.0% | dropped (slower at one shape) |
| S4b #864 IQ2_XXS half LUT | 1, sections | `shared/routed ffn` share: 2048 rows (`cold-2500`) -3.8% (-4.1..-2.9), 1452 rows -2.4% (-3.1..-1.0), 2048 rows (`cold-3500`) +8.5% (+2.6..+11.6) | ttft 2500 +0.1%, ttft 3500 -1.1% | dropped (slower at two shapes) |

The `60` row is against the segment start, so it carries `30` and `40`; kinds
`cold` and `append`, guards `guard-decode` and `guard-16896`,
`--cache-policy-change`, 19 valid pairs. Its 95% intervals: ttft 2500
+25.0..+27.6%, ttft 3500 +89.8..+92.1%, ttft 5000 +12.5..+14.2%, ttft 7500
+79.9..+96.2%, ttft 10000 +1.5..+5.4%, append +300 +10.4..+11.5%, append +1500
+42.6..+45.9%. The decode kinds were not run: no step of `60` touches decode,
and the guard reads 21.2 t/s (+14.7%), `40`'s +15.9% within the A/A band.

`70-decode-glue-fusions` measures each step against the previous kept one with
`ab_bench.py`, using `--bitwise`, 3600 s, kinds `decode,append,cold-2500` and
guard `guard-decode`. A second invocation runs only on `decode` when the
first is inconclusive. Pooled 95% intervals:

| Step (B) against the previous | Invocations | Target metrics | Other | Verdict |
|---|---|---|---|---|
| S1 `e768396` no candidate selection up to 2048 blocks | 2 | decode 2048 +0.00% (-0.64..+0.57), decode 8192 +0.21% (-0.21..+0.79) | append +300 +0.6%, ttft 2500 +0.2%, guard decode +3.2% | dropped (neutral, adds a line) |
| S2 `edceb7a` experts selected in one dispatch | 2 | decode 2048 +1.15% (+0.63..+1.50), decode 8192 +1.28% (+0.67..+1.73) | append +300 +2.4% (+1.6..+3.4), ttft 2500 +2.4% (+1.7..+3.0), guard decode +1.8%; `--decode-switch` exact | kept |
| S3 `d95f8b6` BF16 rounding inside the producing kernels | 2 | decode 2048 +1.14% (+0.79..+1.38), decode 8192 +1.14% (+1.02..+1.42) | append +300 +1.1% (+0.8..+1.5), append +1500 +1.6%, ttft 2500 +2.2% (+2.2..+2.4), guard decode +2.2% | kept |
| S4a `d8d1523` HC block input in one dispatch | 1 | decode 2048 +1.3% (+0.8..+1.4), decode 8192 +0.9% (+0.3..+1.6) | append +300 +1.4% (+1.4..+1.9), ttft 2500 +1.3% (+0.7..+1.4), guard decode +3.0%; `--decode-switch` exact for both switches | kept (479 lines) |
| S4b `d8d1523` paired q_a/kv projections, pair norm, q_b with RoPE | 2 | decode 2048 +0.36% (+0.14..+0.63), decode 8192 +0.47% (+0.38..+0.66) | append +300 +0.8% (+0.4..+1.3), ttft 2500 +1.2% (+0.4..+1.6), guard decode +1.3% | kept (447 lines) |
| S4c `d8d1523` + `1923131` RoPE, quantize and store in one dispatch | 2 | decode 8192 +0.80% (+0.52..+0.94), decode 2048 +0.43% (+0.00..+0.67) | append +300 +0.6% (+0.5..+1.2), ttft 2500 +0.8% (+0.0..+1.4), guard decode +0.0%; rope-quantize test and `--decode-switch` exact | kept (131 lines with the test) |
| S4d `d8d1523` attention with the selected rows gathered in its staging kernel | 2 | decode 2048 +0.71% (+0.48..+0.85), decode 8192 +0.72% (+0.43..+0.94) | append +300 +0.7%, ttft 2500 +1.2% (+0.2..+2.4), guard decode +2.5%; `--decode-switch` exact | kept (about 110 lines) |
| S4e `d8d1523` attention output and shared down fused into the HC expand, low projection with the inverse rope folded in | 1 | decode 2048 -1.4% (-1.9..-0.5), decode 8192 -0.9% (-1.1..-0.7) | append +300 -0.6%; with `DS4_METAL_DISABLE_V41_EXPAND_FUSION` on B, decode 2048 -2.1% (-2.6..-1.1), decode 8192 -1.6%: the rope-folded low projection is the slow part | dropped as a whole |
| S4e' the same without the rope-folded low projection | 2 | decode 2048 +0.66% (+0.49..+1.02), decode 8192 +0.69% (+0.57..+0.91) | append +300 +0.8% (+0.2..+1.2), ttft 2500 +1.1% (+0.5..+2.0), guard decode +1.9%; `--decode-switch` exact | kept (158 lines) |
| S4f `d8d1523` shared gate/up SwiGLU in one dispatch | 2 | decode 2048 +0.53% (+0.26..+0.68), decode 8192 +0.47% (+0.33..+0.71) | append +300 +1.4% (+0.8..+1.9), append +1500 +0.8%, ttft 2500 +1.6% (+0.4..+2.4), guard decode +1.5% | kept (70 lines) |
| S4g `d8d1523` Engram rows read on workers while the first layers encode | 2 | decode 8192 +1.20% (+0.82..+1.41), decode 2048 +0.59% (+0.05..+1.24), append +300 +1.30% (+1.14..+1.78) | append +1500 +1.5% (+0.4..+2.3), ttft 2500 +1.6% (+0.6..+2.7), guard decode +2.4%, guard ttft 5000 +0.1% | kept (53 lines) |
| S4 cumulative: the kept sites S4a-g together against the S3 tree (over 800 lines, needs +1.5%) | 1 | decode 2048 +5.7% (+4.3..+6.8), decode 8192 +6.2% (+5.4..+6.4) | append +300 +6.3% (+5.8..+6.7), append +1500 -0.4% (-0.9..+0.3), ttft 2500 +5.2% (+3.7..+6.0), guard decode +7.8% | passes; no site removed |
| S5 `4fbbc4a` head half: the vocabulary head encoded before the last drain | 2 | decode 2048 +0.19% (-1.09..+0.43), decode 8192 +0.16% (-0.07..+0.30), append +300 +0.07% (-0.09..+0.18) | ttft 2500 +0.7%, guard decode +2.0%, guard ttft 5000 -0.4%; `--decode-switch` exact | dropped (neutral, adds 11 lines) |

The `70` row is against the segment start (`7dea5e3`), so it carries `30`,
`40` and `60`. It comes from two invocations, both bitwise:
- kinds `decode,cold,append` with guard `guard-decode`, 12 valid pairs;
- `cold-3500,cold-7500` with guard `guard-16896` and `--cache-policy-change`,
  33 valid pairs.

The first invocation dropped every 3500 and 7500 pair on cache drift. That is
`60`'s schedule, whose single sweep seeds a colder cache, and it is why `60`
ran with the flag. The e2e is recomputed with every phase measured.

Its 95% intervals: decode 2048 +18.4..+29.1%, decode 8192 +18.3..+24.2%,
ttft 2500 +34.0..+41.1%, ttft 3500 +91.6..+95.8%, ttft 5000 +20.1..+22.6%,
ttft 7500 +82.5..+89.0%, ttft 10000 +1.3..+3.0%, append +300 +21.1..+22.6%,
append +1500 +42.6..+44.8%. Against the `60` row the decode kinds add about
20% here. Of that, `70`'s steps measured about 6% from S4 plus 1.15% (S2)
and 1.14% (S3) step by step; the rest is `30` and `40`, which the `60` row
did not run.
