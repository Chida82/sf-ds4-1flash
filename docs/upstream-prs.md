# Upstream PR registry

This file records which unmerged [antirez/ds4](https://github.com/antirez/ds4)
pull requests were reviewed for this child, up to which head commit, and the
verdict on their commits. A later review reads it to pick out only new PRs and
new commits on PRs already judged. The head SHAs record what was reviewed; they
are not a sync base. The base stays in git: the `sync-*` tags and
`git merge-base HEAD upstream/main`.

Last review: 2026-09-26 (full); 2026-10-11 (six PRs, `300`); 2026-10-29
(pre-sync fixes, branch `sf/upstream-fixes`, named `upstream-fixes` below);
2026-11-05 (sync to `b3f5018`, every commit in the range: see below; 2026-12-15 (sync to `9954874`, see below); 2026-12-19 (sync to `3ac9b79`, see below);
2026-12-24 (full, and sync to `dd23541`, see below)

## Outgoing ports

Work from this child ported to the owner's ds4 fork for a possible upstream
PR. Nothing here has been pushed or proposed upstream.

| Change | Fork branch (local commit, base) | Status |
|---|---|---|
| `190` dual-drive prefill, approach A | `dual-ssd-prefill-v41` (`683e062`, `0aaea5a`) | not offered: bitwise identical, but prefill loses 13-38% against original ds4 (`speed-bench/perf-record.md`, Dual-drive port to upstream ds4) |

## Ideas from other forks

Forks of ds4 that are not upstream PRs. Their code is not ported; a change
that takes an idea writes its own code and records the source here.

| Fork | Commit | Subject | Verdict | Reason |
|---|---|---|---|---|
| `argonautlabsai/ds4-argodrive` | `9ad4a61` | `DS4_ARGODRIVE_FLAG_READBACK`: selected ids published to a polled shared box | idea -> `210-decode-router-mailbox` | the box is seen about 20 us after the router batch's GPU end, against 45-48 us for its status; kept with `132`'s split, since the store is published by the command buffer's end |
| `argonautlabsai/ds4-argodrive` | `8d992cd` | `DS4_ARGODRIVE_GAP_KEEPALIVE`: GPU keep-alive kernel while the pread pool is waited on (mode 1) | idea -> `220-decode-keepalive`, behind `--boost` | +0.5% decode at Nominal, 0 at Heavy; the whole-token variant lost 1.6-2.0% |
| `argonautlabsai/ds4-argodrive` | `8d992cd` | `DS4_ARGODRIVE_CPU_KEEPALIVE`: user-interactive busy CPU thread | rejected (`220` S2) | the decode thread already spins on the Super cluster at its top clock; the spinner took GPU power: -0.4% Nominal, -1.7%/-2.6% Heavy |

## Child divergences

Behavior this child has and upstream does not, written for this child and not
taken from a PR. Nothing here has been offered upstream.

| Change | Upstream | This child | Scope |
|---|---|---|---|
| `400` steering admission | V4.1 refuses `--dir-steering-file` at engine open | a loaded steering profile is the only admission: it is ORed into the steering-file term of the support check, and a raw file still meets upstream's refusal, word for word (`620`); the opt-in flag and environment variable are gone | admission only: the V4.1 site is `401`'s |
| `401` V4.1 steering site | no steering on the V4.1 graph; the FFN/attention hooks are V4 graph code | a profile slot's scale projects each layer's weighted HC attention-input fold, after Engram and before the attention norm (`v41_attn_input_weighted_fold_post_engram`, revision 2), on decode, batch prefill and the decoder suffix's reconstructed rows; the file is validated at engine open; nonzero FFN/attention scales and live `/steer` are refused on V4.1; a steered session refuses payloads and snapshots, and the server keeps steered disk entries in `<kv-disk-dir>/steering`, bound to the profile's bytes (`650`) | a baseline experiment with a direct layer index, not a replication of the published post-layer-residual result; `402` measures behaviour, `405` compares sites |
| rank-2, gates, profiles | one direction | a second direction at the same site, a think/answer gate per slot, both reached only through `--steering-profile`, which loads vectors, scales and gates from one `.sfsteer` file (`com-steering/`); the raw options were removed by `620` | runtime only; the measurements are in `com-steering/kpi.md` |
| `940` pre-tokenizer | every non-ASCII character is cut as a letter | the official splits, with Unicode classes (upstream PR #1346, open): drop this row when it merges | prompts with non-ASCII punctuation, symbols or numbers; the parity oracle reports DIFF on `tests/parity_prompt_5k.txt` (one `»`), and the tree without `940` matches upstream there (2026-12-25, upstream `dd23541`) |

## External steering sources (401, 404)

V4.1 refusal/steering directions taken from external Hugging Face artifacts for
the directional-steering work. Provenance is recorded here, not in source
comments. Both target the same base (`deepseek-ai/DeepSeek-V4.1-Flash`, rev
`fb2764a5`, 40L x 5120), both are single-stream HC-collapsed residual directions.

| Source | Artifact | Site / method | Use |
|---|---|---|---|
| `msuiche/DeepSeek-V4.1-Flash-abliterated-cyber-GLP-39-L1-39-a0.5` | `glp.*.gguf` controlvector, 39 `direction.N`, fp32, 5120, unit norm, alpha knee 0.5 | `residual_stream_post_layer` (post-layer HC fold, mean over 4 hc copies, pre-engram); projective `h -= alpha*(h.d)d`; captain-vector 0.1.2, `dom_per_layer` | converted by `401` (`controlvector_to_f32.py`, sidecar records source hook and alpha apart from the application site), applied at `401`'s attention-input fold site, which is not the source hook: a baseline, not a replication |
| `distributedcognition/DeepSeek-V4.1-Flash-abliterated` | `refusal_directions.pt`, per-layer 5120, layers 1-39 unit norm | `attn_norm` input (layer input); grimjim norm-preserving biprojected abliteration, 128 harmful vs 128 harmless, orthogonalized against the harmless mean | directions fused with msuiche by `404` (`fuse_directions.py`); the `.pt`'s weight edits (`wo_b`, `shared_experts.w2`) are NOT used |

Empirical alignment (`404`, 2026-10-13): the two directions align best at a
layer offset of **+1** (median per-layer cosine -1 -> 0.579, 0 -> 0.688,
**+1 -> 0.779**), consistent with one being the layer-input and the other the
layer-output of the same residual stream. Cosine is low in layers 1-7 (~0.2-0.47,
the "L1-6 below the null gate" region) and ~0.8 in the deep layers. Candidates are
judged by `402`, never trusted unmeasured.

## Finding what changed

```sh
# new commits on a PR already analyzed (recorded head .. current head)
gh api repos/antirez/ds4/compare/<recorded-sha>...$(gh pr view <N> -R antirez/ds4 --json headRefOid -q .headRefOid) -q '.commits[] | .sha[0:7] + " " + (.commit.message | split("\n")[0])'
# PRs created or updated on or after the last review date
gh pr list -R antirez/ds4 --state all --limit 200 --search "updated:>=<YYYY-MM-DD>" --json number,title,state,headRefOid,updatedAt
```

If `compare` fails because the recorded head is gone (force push), list the
current commits and diff them by subject against the lines below:

```sh
gh pr view <N> -R antirez/ds4 --json commits -q '.commits[] | .oid[0:7] + " " + .messageHeadline'
```

Whether a commit already reached upstream is decided by patch, then by subject:

```sh
git fetch upstream && git fetch upstream pull/<N>/head
git cherry -v upstream/main FETCH_HEAD   # "-" = same patch in upstream/main
git log upstream/main --format=%s | grep -F "<subject>"   # "+" with a match = in main, modified
```

## Verdicts

| Verdict | Meaning |
|---|---|
| `adopt -> <change>` | the commit is ported in that change |
| `idea -> <change>` | the idea is used in that change, not the code |
| `drop` | not taken; the reason is recorded |
| `drop: output` | not taken because it changes output; the benefit given up is recorded |
| `history: <tag>` | no measurable effect on this machine today; the tag names the condition that would make it relevant |
| `next sync` | a correctness fix, taken at the next upstream sync, not in a perf branch |
| `superseded by <sha>` | another commit does the same thing |
| `already in main` | the same patch is already in main |
| `in main, modified` | the same work is in main as a different patch |
| `not reachable from V4.1` | the code is not reached by V4.1 on Metal |
| `docs` | documentation only |
| `merge` | a merge commit |
| `open` | useful, not yet assigned to a change |

`history` tags, combined with `+` when more than one applies:

| Tag | Condition that makes the work relevant |
|---|---|
| `disks` | more disks, or much faster I/O |
| `resident` | enough RAM to keep the main weights resident |
| `two-macs` | a second Mac (a TP pair or a pipeline split) |
| `chip` | a chip other than the M5 Max |
| `quant` | a Q4_K or MXFP4 GGUF |
| `long` | contexts of 128K tokens and above |
| `zone` | the code zone belongs to another PR; relevant if that PR is dropped |
| `verify` | a speculative verify row that costs at most 0.3 of a decode token (`310` measured about 0.6 under streaming, one session) |

A change that adopts or rejects a commit updates that commit's line in the same
branch. Effects written as "estimated" come from reading the code, not from a
measurement; the measuring change replaces them with its numbers.

Rejection rule: a commit that changes greedy output, or quantizes the KV cache
or activations, is `drop: output`, and its line records the benefit given up.

A PR gets a commit line for every commit that a later change, sync or review
acts on: `adopt`, `idea`, `drop: output`, `history`, `next sync` and `open`.
A PR whose single verdict covers every commit carries it in its row. All other
commits are summarized in their PR's row.

## Method

The 2026-09-25 review started from every PR ref of the repository:

| Stage | PRs | How |
|---|---|---|
| PR refs | 708 | `refs/pull/*/head` fetched into a scratch clone |
| unmerged | 669 | 440 open, 229 closed without merge (`merged_at == null`) |
| patches not in main (`0aaea5a`) | 664 | `git cherry main <head>` prints at least one `+` |
| touch engine files | 307 | the diff touches `ds4.c`, `ds4_metal.m`, `metal/*`, `ds4_engram.[ch]`, `ds4_deepseek41_gpu.h` or `ds4_gpu.h` |
| not dominated by other models or CUDA | 211 | `GLM + Qwen + CUDA <= 4 x (V4.1 + Engram + SSD + 2)`, hits as below |
| read commit by commit | 69 | chosen by hand from the 211, plus #1083 (CUDA-dominated, read as the successor of #1082) |

Hits count the changed lines of `git diff -U0 <merge-base> <head>` that match
`^[+-][^+-]`, with `*.csv *.json *.md *.txt *.svg *.png` left out, against each
pattern, ignoring case:

| Hit | Pattern |
|---|---|
| V4.1 | `ds41\|deepseek41\|dsv41\|flash41\|v4\.1\|v41` |
| Engram | `engram` |
| SSD | `stream\|ssd` |
| GLM | `glm` |
| Qwen | `qwen` |
| CUDA | `cuda\|\.cu\b\|hip\|rocm` |

Reachability was decided by two oracles: the pruned child itself (the function
named in each hunk header is looked up among the identifiers of the child's
`ds4*` and `metal/*` sources; a hunk in a function the child no longer has is
unreachable for V4.1) and call-site reading.

Sources of the columns below: the head analyzed is the one the review read;
title and state are from `gh pr view`; the commit count is
`gh api repos/antirez/ds4/compare/0aaea5a...<head> -q .ahead_by`, the commits
not in `0aaea5a`, merges included.

The re-triage of 2026-09-26 saw `upstream/main` still at `0aaea5a`. No head of
a read PR had moved. Of the eleven PRs updated since the review that were not
among the 211, four touch engine files and were read (#1125, #1126, #1127,
#1128); the other seven are classed under Excluded.

The intake of 2026-10-11 (`300`) read six PRs by name, not a full review:
#1073 at its new head and #1135, #1167, #1168, #1192 and #1204, all updated
after 2026-09-26. That makes 78 PRs read commit by commit: the 69, the four
of the re-triage and these five. `upstream/main` was then at `fc80bd6`, nine
commits past `0aaea5a`. The next full review starts from 2026-09-26.

The working notes behind these verdicts, with the per-commit analyses, the
funnel's counts per candidate and the runtime size of each candidate commit,
are in the archived change `10-upstream-pr-intake`
(`openspec/changes/archive/*-10-upstream-pr-intake/`,
`review-notes-2026-09-25.md` and `triage-candidates-2026-09-25.md`). A
summary's `§n` names the section of those notes.

## Sync `b3f5018` (2026-11-05)

244 upstream commits (`ee7e840..b3f5018`, 30 merges: #1073, #1034, #1261,
#1262, #1056, #1127, #1147, #1238, #1213, #1270, #1165, #1245). A plain
merge conflicted in 42 files (82 hunks in `ds4.c`, 33 in `ds4_metal.m`) and
cleanly re-added thousands of lines of Qwen/GLM/CUDA code next to the regions
this child deleted. Measured first (ds4-bench sweep 2048 -> 8192, 256 tokens,
`82GB`, ABBA x4): this child's `main` decoded at 29.6/30.3 t/s against
upstream `b3f5018`'s 22.1/23.8 (first token after the sweep 0.17 s against
2.3-3.6 s, prefill +27%/+52%); upstream at the old base `ee7e840` ran 17.4/16.7.

So the sync keeps `main`'s `ds4.c`, `ds4_metal.m`, `metal/`, `ds4_gpu.h` and
`ds4_deepseek41_gpu.h` and ports upstream commits one by one; everything else
is the normal merge. All 180 non-merge commits touching the engine files got a
verdict (reading, not measuring, except where a figure is given):

| Verdict | Count |
|---|---|
| not reachable (Qwen, GLM, CUDA/ROCm, Spark, DSpark, MTP, deleted code) | 103 |
| already in this child (ports of #1073, #1034, #1192, #952 ...) | 22 |
| TP only (`two-macs`) | 15 |
| streaming candidates | 14 |
| resident only (`resident`) | 11 |
| output change | 7 |
| reverted inside the range | 3 |
| fixes ported | 2 |
| docs, tests, bench | 2 |
| unsure | 1 |

Output: `main` and upstream `ee7e840` give the same tokens on the bench
prompt; upstream `b3f5018` does not. A bisect over the range found one
commit, `97e3276`, and `main` plus `97e3276` gives upstream `b3f5018`'s tokens
exactly.

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `97e3276` | metal: use exact divisions in the V4.1 FP4 activation quantizer | adopt (sync), as upstream | a correctness fix: the fast-math division landed one ulp past an E2M1 midpoint on an M5 Max. Taken as upstream wrote it: exact divisions in `kernel_dsv41_quantize` only. Upstream left the fused RoPE-quantize kernel with `/`, and so does this child, so the parity oracle against `b3f5018` stays token-identical (10/10). Applied to both kernels it differed on 5 of 10 prompts. The cost is that the fused kernel and the separate steps can round an exact FP4 midpoint differently. Upstream's `check_rope_quantize` fails on that when run on its own (`tests/test_deepseek41_metal --rope-quantize` at `b3f5018`): its full suite passes only because earlier tests move the random seed. Each of the three differences found has a BF16 input exactly halfway between two E2M1 values (1.171875/0.46875 = 2.5, 18.75/7.5 = 2.5, 4.6875/0.9375 = 5), where the separate kernel ties to even and the fused one does not. Here the test allows exactly those elements and nothing else; a wrong block scale still fails it. The model-backed `DS4_METAL_DISABLE_V41_ROPE_QUANTIZE` switch test passes (65 tokens, prefix 511 and 2047). Open: fix both kernels here and upstream together |
| `a4c922c` | Fix a Metal session memory leak on /ctx | adopt (sync) | `[buffer contents]` autoreleased into no pool on C threads: about 1 GiB kept per freed session. Output unchanged |
| `7da9535` | Sync idle server slots in the engine's prefill chunk | adopt (merge) | the idle server prefilled in 2048-token chunks, one SSD layer sweep each; it now feeds the engine's prefill cap |
| `a8ce74a` | server: render blank reasoning as absent | adopt (merge) | a whitespace-only replayed reasoning broke the prompt-cache prefix |
| `7d9903b`, `55b1e75`, `95606b5` | Narrow decode copies of the router, Engram projection and indexer q_b | adopt (sync), adapted | exact BF16/E4M3 copies read in decode, built at graph allocation under streaming too, wired with `mlock`, held in their own queue residency set, and reserved out of the streaming cache target (0.48 GiB, `82GB` -> 74.40 GiB dynamic). Bitwise (`make test-deepseek41-decode-switch` with each new switch). Decode +4.4..+9.2% (+3.8/+5.5% after a 900 s preheat). Taken although the A/B against `main` measured the first decode token after a prefill sweep 60-90 ms slower (about 0.17 -> 0.25 s), against about 3 s of TTFT gained over upstream. Isolated probes found no cause in the copies, the rows4 scorer, the cache size, the misses or the GPU time (perf-record, First token after the b3f5018 sync). perf-record, Sync b3f5018 |
| `345d7f4` | Score four indexer rows per SIMD group | adopt (sync) | bitwise (`make test-v41-indexer-score`, 1M rows); 2.61x on the score pass on M5. Measured inside the copies' bundle |
| `1be7b4d` | Decode: give each Engram table its own input buffer | adopt (sync) | removes the single-host layer-13 drain of the decode queue; bitwise, measured inside the copies' bundle |
| `ae40c5c` | Carry the complete V4.1 raw window through medium prefill pruning | no port: already exact here | this child's short-sweep decoder suffix has the shape the commit fixed (seen only on CUDA upstream). `--decoder-suffix-medium` (4096 tokens, then appends of 6144, 2560 and 5000) is bitwise against the full decoder on the `b3f5018` sync tree |
| `b66c926`, `4ff3af6`, `e99dc21` (Engram gate), `a50fecc`+`04c0867`, `0f9b03c` | decode fixed shapes, top-512, Engram gate, Q8 matvec, MMA prefill scores | `b66c926` (q_a/kv, output-B) and `e99dc21` (Engram gate) adopt (`700`); `4ff3af6` -> `690`; the rest dropped | bitwise; decode +2.4% / +1.3% at 2048 / 8192 (perf-record, 700). Not reached: the MXFP4 and FFN-join literals, `e99dc21`'s collapse (`!g->streaming`), `0f9b03c` (M3 Ultra, or shadowed by the packed scorer on M5). `a50fecc`+`04c0867`: plain Q8 matvec only, bitwise on M1 Max only, no speed claim |
| `23c333b`, `01772c0` | long-context prefill index work | `history: long` | only beyond ~32-64K tokens |
| `64ceeea` | long decode index rows scored from bf16 keys | `history: long` | decode-side, bitwise; ported and measured as `740` on top of `690`: neutral at 40K / 72K, so dropped for its 256 bytes per key (perf-record, rejected ideas) |
| `f0b4f55`, `26335c7`, `be2773b`, `57df7a5`, `565db43` | RoPE table, deferred HC, pipelined decode queue, suffix pruning | `f0b4f55` and the attention half of `26335c7` taken by `720`; the rest dropped | `f0b4f55`, `26335c7`: upstream guards them with `!streaming` without a reason; bitwise here, decode +3.0%. `26335c7`'s FFN half needs the router and the shared expert in one concurrent level, which streaming's split router does not have. `be2773b`: covered by `30` (upstream lifted its own guard in `4c29e82`/`8c54d7f`). `57df7a5`: unreachable, multi-session batches are refused under streaming (`ds41_sessions_batch_supported`). `565db43`: saves rows, not expert reads (`80`, `530`), and its exactness under the streaming kernels is unproven |
| `5382eac` | V4.1: process medium SSD appends in one layer sweep | adopt (sync) | merged upstream: a 2049-8191-token remainder with a final tile of 256-2047 rows runs as one sweep instead of a sweep and a token-major tail. It changes this child's output for those prompts and appends (cold 2500 and 5000 too) and makes it upstream's: bench logits at frontiers 5000, 7500 and 10000 are bitwise `b3f5018`'s, and differ with `DS4_METAL_DISABLE_V41_MEDIUM_SWEEP=1`. Exact against the full decoder (`--decoder-suffix-medium`, 2560 and 5000-token appends). TTFT 2500 +91%, 5000 +148%, append +2500 +220%, +3000 +390%; the first token after it 160-190 ms slower (perf-record, Sync b3f5018) |
| `2d5ef0d`, `af7c02b`, `ff95f53` | long-context reductions (via #1073) | adopt (`690`) | merged upstream; change the output only beyond about 64K tokens. Taken for alignment; the oracle is bench logits at 40K and 72K, which the parity CLI cannot reach |
| `4b1b151`, `4f80638` | long-context index (via #1073) | adopt (`690`) | beyond about 32K tokens; exact by construction (`fp contract(off)`), checked there |
| `a6b50ff`, `262b4a6` | | not reachable | upstream reaches them only through DSpark, which this child does not have |
| `890898c`, `9fe88cd` | untracked model views by default | measured, not adopted (`710`) | the default of `55b1e75` (model views and narrow copies untracked). Bitwise (two processes), decode neutral, but the +2952-token medium-sweep append took 1% longer with a fixed start state (6 runs each, perf-record, rejected ideas); patch kept in `.claude/worktrees/710-untracked-model-views.patch` |

## Sync `9954874` (2026-12-15)

49 upstream commits (`b3f5018..9954874`). 42 are Qwen4-35B, CUDA, ROCm, Spark or
agent work and are not reachable here. As in `b3f5018`, the sync keeps
`main`'s engine files: `279e37a` also changed shared interfaces for Qwen4-35B,
such as the sampling options struct, and a plain merge would have carried them
into `ds4.h`, `ds4_eval.c`, `ds4_bench.c` and the tests. The rest:

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `9954874` | Download DeepSeek V4.1 Flash 1214 for Q2 and MXFP4 | adopt, adapted | `download.sh main` fetches `DeepSeek-V4.1-Flash-1214-IQ2_XXS-Q2_K-imatrix.gguf`; same size and tensor layout as `1017`, new weights. The vision encoder was left at the first release's here, which did not match 1214: upstream published `DeepSeek-V4.1-Flash-1214-Vision.gguf` and pairs encoder and model by source revision (`f966b23`), taken in `880` |
| `a1b6169` | Find Metal shaders beside the executable | adopt | binaries run from any directory (sfctl, a copied kit); the comment drops the `ds4-agent` reason |
| `7210626`, `973255f` | perplexity scorer help and partial-input warning | adopt | CLI text and one warning; the README example runs this child's binary |
| `a49e644` | Encode low V4.1 reasoning effort as level 50 | not reachable | `610` maps `low` to level 25 and no frontend produces `DS4_THINK_LOW` |
| `3df94e1` | overlap V4.1 Q2 demand reads with the shared expert | already here | `132`/`210`: the router batch is committed alone and the shared expert runs on the GPU while the CPU reads the ids and starts the misses. The commit also depends on `a646358`'s `forecast_enabled` |
| `a646358` | read ahead for V4.1 experts during disk-bound decode | history (830) | the next layer's router on the GPU, then `F_RDADVISE` for up to four cold guesses, gated by recent physical reads. The CPU and int8 guesses of `145`/`170` lost 2.1% and 0.7% (rejected ideas), but a GPU guess costs less. Not ported: `830` measured upstream's own build at 0.98x decode with it on (perf-record, 830) |

Upstream commits after the sync (`9954874..2c2efba`, plus `a646358` above),
grouped into the changes that evaluate them against this child (`800`):

| Commit | Subject | Verdict |
|---|---|---|
| `4dd489e` | carry the last partial tile in the same SSD pass | adopt -> 850: bitwise, ttft 10000 +21.2% (perf-record, 850) |
| `86800a7` | two reusable Metal layers (`ds4_gpu_stream_layers`) | not taken: this child's `100`/`268` explicit buffers do the same; `900` measured no compute or scheduling gap |
| `008c516` | reuse cached experts during prefill | not taken: this child's cache blit of `100` does the same (`900`) |
| `2c2efba` | MXFP4 limit 2048, lookahead cap 256 | adopt, adapted -> 840 for the Q2 limit: selective delivery up to 1024 rows (2048 measured -3.5% on append +1500). The MXFP4 half and the lookahead cap are not reachable (Q2 only, no forecast) |
| `da02932` | lookahead over the full MoE duration | history: 830 measured upstream's read-ahead at 0.98x decode on 1214 |
| `cabeccf` | forecast for token-major prompt steps | history: 830 measured upstream's read-ahead at 0.98x decode on 1214 |
| `bc6d1c6` | lend the prefill reserve to the decode cache | history: 860 measured the first token after a sweep 12-34% slower, decode gain not established |
| `f45833a` | predict the next layer for short prompts | adopt, adapted -> 910: on this child's explicit buffers, the forecast concurrent with the certain reads; `a646358`'s decode forecast is not needed |
| `5cbfdf9` | 32-255-row tails with single-token kernels while the layer is present | adopt -> 840: bitwise, ttft 2300 +52%, first token +155 ms (perf-record, 840) |
| `977ed6d` | group single-row routes for 96-255 rows | adopt, adapted -> 840: rewritten on this child's two explicit buffers. Selective delivery: append +300 +135%, ttft 512 +45%; grouped first prompts +17-20%, bitwise. Appends are not grouped (-6 to -27% here) (perf-record, 840) |
| `95dcfa3` | grouped routes from 64 rows | adopt -> 840: the 64-row threshold, first prompts only (96, 128 and 150 measured) |
| `8844e24` | `ds41_stream_layers_fit` at session creation | already here in another form (840): the grouped pass needs the prefill reserve (`streaming_prefill_bytes`), and without the explicit buffers it keeps the single-token kernels on whole layers |
| `23d2654` | decay 96 tokens, seed priority | adopt, adapted -> 810: the 96-token decay as the constant (decode +1.6-1.8%); the seed weight measured and not taken |
| `7ee4189` | flush after attention before the router in streamed Q2 decode | history: 820 measured decode neutral, first token 2048 -3.3% |
| `151057e` | tests | with its groups (840, 850) |
| `5c7abc1` | docs | docs only |

`800` (perf-record, "800 upstream 2c2efba against this child on 1214")
measured the range: this child stays ahead except on a cold 512-token prompt
(upstream 7.3 s, here 12.0; 8.0 since `840`'s selective delivery) and one- and two-tile prefill (4-5%).

The next 40 commits (`2c2efba..f9d70f7`), evaluated by `870`:

| Commits | Subject | Verdict |
|---|---|---|
| `f966b23` (`c7a1aa4`), `66a8d7b`, `812770d` | pair the vision encoder with the language GGUF by source revision; the 1214 encoder | adopt -> 880 |
| `9280e4e`, `ff83efc` | V4.1 GGUF converters | not reachable: `gguf-tools/deepseek41_*.py` are not here |
| `dd8d342`, `b9ff4b1`, `861af30`, `17fe560`, `f9d70f7` | FFN steering, its fade and the 1214 vector; CLI | candidate -> 890, parked: 885 measured the upstream FFN vector on 1214 at 8.3 / 2.0 on S44 against candor's 41.3 / 44.0 |
| `a92f2e6`, `e7e0648`, `893c405`, `722e2d1`, `94b8881`, `bf94887`, `aac999e`, `60e00f2`, `e742273`, `e39c961`, `f85cdaa`, `696ca1f`, `ee76e16`, `cf99766`, `66ab038`, `81386b9` | ROCm | not reachable: shared-file hunks under `DS4_ROCM_BUILD`; the mechanisms are this child's `100` and `268` |
| `d4bde5c`, `ebd9227`, `2c6a966` | CUDA and Spark | not reachable |
| `a65bcd9`, `e8f808e` | agent | not reachable: no agent binary |
| `7126512`, `1c3a838`, `e8a00e4`, `12dc2fe`, `add43a8`, `8a70d84`, `788cb74`, `8285ac4` | two-Mac Metal: TP head queue, wider TP encoder tiles, shared RoPE table, shared expert next to resident routes, half-logit RDMA frames, TP decoder suffix, docs | excluded by the owner: one Mac, untestable here; each is gated by `tp_world == 2` or `!streaming`, so none changes a single-box run (`870` design lists what each needs) |

`870` (perf-record, "870 upstream f9d70f7 against this child on 1214")
measured upstream unchanged on one box (within 4% of `2c2efba` except
prefill 4096, +6.2% and unexplained); this child leads from 4096 tokens and
in decode by 21-47%, and trails at one 2048 tile (-5.8%) and on the cold
512-token prompt (8.1 s with `840`, upstream 7.4).


The sync to `3ac9b79` (2026-12-19) merges the 66 commits after `9954874`:
the 55 above keep their verdicts, and the merge keeps this child's tree for
them (adopted ones are already ported, the rest stay out). The 11 new ones:

| Commits | Subject | Verdict |
|---|---|---|
| `0e90d0e`, `e87db23`, `753ed11` | Mistral 5 Nano and Flash: model, Metal/CUDA/ROCm kernels, downloads | not managed: model files removed at the sync; `ds4.c`, `ds4_metal.m` and `metal/` kept from `main` |
| `3ac9b79`, `cf2206f`, `1eed6e5` | agent: Mistral tool calls, thinking headings and boundary | not reachable: no agent binary |
| `9f703fc` | thinking text in italics with the terminal's own colours | adopt (sync): `ds4_cli.c`, `ds4_eval.c` and the CLI test; agent part not reachable |
| `a804790`, `a6de644`, `f231d4e` | V4.1 Metal SSD: run experts as soon as gate and up are ready, start down projections on the resident router prefix, regression test | ported by `920` (cherry-picked onto the `slots6` kernels the child already dispatches; the `"prefetched"` flush tweak has no site here): decode 2048 +2.5%, 8192 +1.2%, bitwise |
## Sync `dd23541` and PR review (2026-12-24)

`930`. The merge keeps this child's tree for the four commits; only the
`finish_reason` check of `tests/test_server_vision_live_state.py` is taken.
The next review starts from PRs updated after 2026-12-24.

### Method

Read on 2026-12-24, without a GPU: the four commits in full; the list of PRs
updated since 2026-09-26, other models and backends removed by title; the
diffs or descriptions of 85 of them. A defect counts as present here only
when its site was found in this tree. Measurements quoted from a PR are the
author's, not this machine's, unless stated.

Service figures come from the log and from the 48-byte headers of the 680
checkpoints of the sfctl service (2026-12-15..24); no content was read.

### `3ac9b79..dd23541`

| Commit | Subject | Verdict |
|---|---|---|
| `84641a1` | min-p 0.05 by default for Mistral 5 Nano and Flash | not managed; V4.1 already defaults to 0.05 (`DS4_DEFAULT_MIN_P`) |
| `746d9fc` | invalidate Mistral 5 CUDA decode graphs | not reachable (CUDA) |
| `9d66991` | Mistral image attention in one head per GPU block | not reachable (CUDA, ROCm) |
| `dd23541` | stop on invalid image embeddings or unusable logits | idea -> `950`: reject non-finite image rows. The logits half is not taken: no such failure is known here |

### Taken

| PR | Head | Verdict | Evidence in this tree |
|---|---|---|---|
| #1346 | `8461f5b` | adopt -> `940` | `joyai_letter_like_at` returns true for every non-ASCII character; tokens differ from the official tokenizer, and match it with the fix (measured) |
| #1274 | `dbc251a` | adopt -> `950` S5: encoder 2-5.4x faster (perf-record, 930-980) | `glm53_vision_dispatch_attention` dispatches the scalar kernel |
| #1446 | `f98b224` | adopt -> `950` | `append_rendered_suffix_to_live_session` calls the text-only sync |
| #1322 | `15b7216` | adopt -> `950`: a text chat resumed after an image request evaluates 11 tokens instead of 1800 | the evict store is under `!multimodal` |
| #1442 | `02d51b2` | adopt, adapted -> `950` | the eight markers are missing from `special_token_at`; ids 129271-129278 in the official 1214 tokenizer |
| #1175 | `4e113c7` | adopt, adapted -> `960`: on `main` a compacted tool history was ignored on `/v1/messages` and `/v1/responses`; fixed, evaluated tokens per turn unchanged | the tool-output tiers of `slot_probe_reuse_locked` check only call ids |
| #1417 | `9da7404` | adopt -> `960` | `anthropic_stop_reason("error")` is `end_turn` |
| #1161 | `88c1c83` | adopt -> `960` | `"stop_sequence":null` is a constant |
| #1162 | `15852d8` | adopt -> `960` | `"reason":"max_tokens"` in both Responses paths |
| #1410 | `2aee024` | adopt -> `970`: the same prompt after a cancelled request evaluates 594 tokens instead of 4690 | any nonzero sync, a cancellation included, reaches `kv_cache_discard_failed_disk_entry` |
| #1471 | `2ead801` | adopt -> `970` | the payload is staged in `/tmp` and copied |
| #1358 | `dcf77c4` | adopt -> `970` | no `fsync` before the `rename` |
| #1279 | `7be4ead` | adopt -> `970` S4: bitwise, files 39% smaller (perf-record, 930-980) | compressed rows are saved as f32: 5120 of 6404 bytes per token |
| #1469 | `ec14154` | adopt -> `980`: 487 to 53 us per sampled token (perf-record, 930-980) | the default request (top-k off, top-p 1, min-p 0.05) takes the path it speeds up |

### Not taken: performance

| PR | Reason |
|---|---|
| #1489 (cached experts behind the router, +12-19% on M5 Max) | covered: it removes the readback idle of upstream's path. Here `132`/`210` removed it, `680` measured what is left on all-hit layers (gaps under 10 us are 0.3% of decode), and `920` handles misses; its miss path also gives up `920`'s progressive dispatch |
| #1490 (256-token appends and tails) | already here: `770`, `850` |
| #1321 (cache seeded from a hotlist) | speeds up the first tokens of a cold cache; steady state decides here |
| #1384, #1385, #1387, #1388 | `history: chip` (gated on M3 Ultra), and prefill compute hides behind SSD reads (rejected ideas, `80`) |
| #1383 (packed candidate masks) | `history: long`: about 0.5 GiB at 128K, speed unchanged |
| #1282 (4-bit compressed rows) | after #1279, if that is kept: a second format and new kernels |
| #1286, #1290 | `history: verify`: 2-8 row batches, in practice DSpark |
| #1425, #1378, #1379, #1299 | speculative decoding, not in this child |
| #1272 (exact decoder suffix) | `drop: output`: differs from upstream and prefill 3-9% slower than today's suffix |
| #1241, #1269, #1150, #1331 | not reachable from V4.1 in streaming Q2 |
| #1347 (keep-alive every 250 ms) | `history: resident`: measured with 205 GB of resident views |
| #1422 (NEON top-k) | requests here do not set top-k; reopen with a client that does |
| #1237, #1291, #1293, #1382 | other weights or approximate inference |

### Not taken: server

| PR | Reason |
|---|---|
| #1281 (disk hit hidden by a short live prefix) | `open`: the code has the case, the service log has none in 880 misses |
| #1345 + #1342, #1340, #1280, #903, #1392 (continued checkpoints) | `open`: they are in effect never written here (3 of 680), but what they protect against is a crash inside a long prompt, and each costs up to 1.5 GiB of SSD writes. Reopen after `970` |
| #1449, #1089, #1283 (parent frontier, rewind) | `open` / `drop: output`: #1089 as already recorded; #1449 is 1800 lines and the log shows no miss with 90% of a long live prefix in common |
| #1170 (protect the checkpoint about to load) | `open`: needs a full disk cache; the service holds 18 of 32 GiB |
| #1343, #1344, #1416, #1221 (image conversations on disk) | `open`: after `950`; the visible tiers already compare images |
| #1319 (`--loop-guard`) | `open`, owner's decision: opt-in, masks tokens and injects a closing sentence. The observed loops came from steering and `419`/`420` fixed their cause |
| #1284, #197, #1159 | already here: `510` |
| #1355, #1163 | covered by `520` (markers by token id) and by the tool-call repair; not reproduced |
| #815, #1226 | already here: `501` |
| #1361 | already here in another form: `610` |
| #785 | does not reproduce: on macOS 27.3 `poll` reports `POLLIN` after a clean FIN (tested) |
| #1134 | already here: `render_deepseek41_chat_ordered` keeps system messages in place |
| #1216, #1219 | speed only: 680 checkpoints and prompts of this size cost milliseconds; `142d95b` already removed the quadratic merge |
| #1479, #1483, #1357, #1112, #1139, #1145 | hardening against hostile input; `open`, outside this review's aim (quality, speed) |
| #1458, #1131, #1374, #1408, #1478 | API or eval additions without a quality or speed effect |

Every other PR in the window is another model, CUDA, ROCm, Vulkan, the agent,
or documentation.

## PRs

| PR | Title | State | Head analyzed | Commits | Analyzed | Summary |
|---|---|---|---|---|---|---|
| #1204 | Metal: fuse the V4.1 shared expert's gate, up and SwiGLU | open | `4203d5f` | 10 (1 on `fc80bd6`) | 2026-10-11 | `in main, modified`: `70` S4f (#1073 `d8d1523`) already runs the one-row shared gate, up and SwiGLU in one dispatch with the same BF16 rounding (`ds4_gpu_dsv41_shared_swiglu`), and does not store gate and up, which nothing reads. The PR measured 3.2 -> 2.1 ms per 40 layers on M1 Ultra, and no generation change under SSD streaming |
| #1192 | metal: use shuffle network for non-causal top-k block sort | open | `d851854` | 1 | 2026-10-12 | `adopt -> 300`, an exception to the keep rule: the harness reads neutral, but the step changes one template line to an existing kernel variant, keeps the output bitwise and measurably shortens the kernel. V4.1 reaches the non-causal sort only in decode (`ds41_attention_pick`: one row on the 8 index-source layers, plus layer 20's block top-k). A scratch micro-bench of those 9 calls, one command batch per token, 8 ABBA pairs, saved 59 us/token at ctx 2048 (95% CI 49..66), 67 at 8192 (64..73) and 64 at 32768 (60..70), with identical selected indices: about +0.13% of a 50 ms decode token, below the harness's resolution. The harness against `ddaddf1` (10 pairs, bitwise) read decode 2048 -0.6% (-5.9..+1.4) and decode 8192 -0.2% (-3.9..+1.8); `perf-record.md`, Non-causal top-k sort after the fc80bd6 sync |
| #1168 | Back off speculative drafting on consecutive rejected proposals | open | `8f60f7d` | 3 | 2026-10-11 | `history: verify`: the back-off of `8f60f7d`, built on #1167's two commits; `330` stopped with `310`. Written for V4 Flash; no code taken |
| #1167 | Add n-gram prompt-lookup speculative drafting | open | `7217598` | 2 | 2026-10-11 | `history: verify`: the n-gram prompt-lookup drafter (`9d62160`) and its server flag (`7217598`). `350` replayed it offline: on main 0.78-0.98x as written, 1.21x only on whole-file rewrites (perf-record, Prompt lookup under streaming). Written for V4 Flash; no code taken |
| #1135 | Fix future-token leakage in Metal batched compressed attention | merged | `e5b19e2` | 1 | 2026-10-12 | not reachable from V4.1: the compressed-mask copy it replaces runs only with `use_comp_mask`, which only `metal_graph_encode_layer_attention_batch` sets (the generic graph V4.1 never allocates); `ds41_attention_batch` passes `NULL, 0`. A scratch probe (`300`) saw the encoder on an 821-token text prompt and a 547-token image prompt (493 image tokens), always with `use_comp_mask=0`, and the copy never ran. Merged upstream as `902baeb` (in upstream/main, not yet in this child): it arrives with the next sync. Its hunk is the `use_comp_mask` branch of `ds4_gpu_encode_flash_attention_decode_mixed_batch_heads`, reached only from `metal_graph_encode_layer_attention_batch`: keep it as kept layer-slice code |
| #1128 | Metal: reject unsupported shapes in five kernels (BF16 partial blocks, head groups, visual mask, Qwen4 n_rot, tile maxima) | open | `fa7bc8a` | 5 | 2026-09-26 | `adopt` `d7b0b31` -> `upstream-fixes`: it changes the vision patch-embedding rounding, text output untouched; `82ffb0c` and `3cbbb19` `next sync`, when #1128 reaches upstream/main (see Commits). The two Qwen4 indexer commits are not reachable. No speed effect |
| #1127 | Speed up callback-driven Metal prefill with layer overlap | open | `c71ca56` | 1 | 2026-09-26 | not reachable from V4.1: `metal_graph_prefill_layer_major` is called only from `ds4_session_eval_layer_slice`, and the overlap also requires `!ssd_streaming` |
| #1126 | Metal: resolve keep-alive pipeline before starting keep-alive threads | open | `242da6b` | 1 | 2026-09-26 | `adopt -> upstream-fixes`, plus the child's `--boost` decode keep-alive site: the default queue keep-alive thread, the TP one and `220`'s resolved their pipeline on their own thread against the non-thread-safe pipeline cache while the main thread compiled pipelines |
| #1125 | Metal: fix SSD-streaming expert cache slot leaks, in-flight recycling and prune hang | open | `6c41f9b` | 4 | 2026-09-26 | `adopt` all four -> `40-ssd-expert-reads` S1, bitwise, no metric below zero; taken instead of #952 `a2e2ea5`, whose slot return is the same fix in the same function (see Commits) |
| #1124 | Metal: parallelize fused FP8 KV max reduction | open | `e0b2093` | 2 | 2026-09-25 | not reachable from V4.1: the V4 Flash fused norm/RoPE/FP8 kernel, called only from the removed `metal_graph_encode_decode_layer_phase`; V4.1's `kernel_dsv41_quantize` already uses `simd_max` (§6) |
| #1123 | Metal: fix chunked-prefill SWA ring overflow and four latent kernel bugs | open | `4f9d0e8` | 5 | 2026-09-25 | `adopt` `b354216`'s first hunk -> `upstream-fixes`; the rest `next sync`, keeping our deletions: none of the five fixes changes V4.1 output (§6, see Commits) |
| #1120 | Specialize resident M5 Metal decode shapes | open | `b824ea6` | 5 | 2026-09-25 | `history: resident`: the V4.1 Q2 sum6 shape exists only in the resident kernels; streaming decode dispatches the slots6/addr/masked kernels. Porting the constants into the masked kernel would be exact and worth about 0.05% estimated (§8) |
| #1117 | Linux: read decode Engram rows in parallel, probing the page cache first | open | `144852e` | 1 | 2026-09-25 | not reachable from V4.1: Linux only; the Metal equivalent (16 dispatch readers) is in the child (§7) |
| #1090 | metal: speed up GLM Flash over 28% and DeepSeek V4.1 Flash over 50% on M3 Ultra | open | `849e039` | 6 | 2026-09-25 | `history: resident + chip`: every V4.1 path requires "Apple M3 Ultra", `!g_ssd_streaming_mode`, TP world 1 and mostly Q4_K experts, so it is inert here. Its router is the exact fix a #1042 port would need (`zone`); its server KV tool-map rewrite is `open` (§5) |
| #1089 | v4.1: rewind live sessions instead of rebuilding them | open | `f6639cf` | 1 | 2026-09-25 | `drop: output`: a rewound state equals "prefix then tail", not a fresh sweep (logits differ by 0.57-0.92). Given up: server multi-turn TTFT, a 21K turn measured 54.6 s -> 7.3 s on this machine; +640 MiB per session (§6) |
| #1083 | CUDA SSD streaming: hits-first expert launch, the Metal split's counterpart (+5 to +8 % decode) | open | `4c82792` | 2 | 2026-09-25 | not reachable from V4.1 (CUDA). Metal already has the counterpart: `ds4_gpu_stream_expert_split_worthwhile`, `begin_selected_load`, the masked address-table kernels (§7) |
| #1082 | CUDA SSD streaming: run the cached experts while the miss reads are in flight (+6 to +12 % decode) | closed | `5e46ff5` | 28 | 2026-09-25 | superseded by #1083 (wrong branch) (§7) |
| #1073 | Speed up DeepSeek V4.1 Flash on Metal | open | `cad7933` | 58 | 2026-10-11 | the chosen line for the decode glue zone. `adopt`: 2 -> `30` (measured and reverted, see Commits), 6 in `60` (the short sweep and the three index batches, all kept: see Commits), in `70` (`d95f8b6`, `edceb7a`, `d8d1523` cut by call site, `1923131`, `a3f6f31`, `c6f4086`'s test, plus the head text of `0ac42d6`, `8be1005` and `a15028e` where the port needed it): kept; `5c2dac7` -> `upstream-fixes` (by hand); `e768396` and `4fbbc4a`'s head half measured neutral (history); `drop: output`: 5, and the short sweep over token-major tails; `history`: 6 `two-macs`, 3 `quant`; 9 DSpark commits `history: verify` (`310`); the three commits after `3d3c83b` touch only code the child does not take (see Commits); the rest drop or not reachable (see Commits). Claims are resident M3 Ultra (Q2 decode 19.8 -> 36.2 t/s); on M5, under streaming, the kept `70` steps are bitwise and their S4 sites alone give decode +5.7..+6.2% (see `perf-record.md`) |
| #1067 | Metal V4.1 decode: one command-buffer wait per token, Engram reads on threads | open | `dceba87` | 5 | 2026-09-25 | `history: resident`: the flush (also `chip`: pre-M5 only) and the batched decode require `!streaming` (see Commits); `d1738d2` `adopt` (`130`). Claims 17.9 -> 26.1 t/s resident Q4 (§3) |
| #1061 | metal: decode-shaped V4.1 indexer kernels for long contexts | open | `6856a23` | 1 | 2026-09-25 | `drop: output`: MMA decode scorer with a different f32 summation order. Given up: about 1-3 ms per token at 32K, 5-12 ms at 128K, estimated. A bitwise rewrite is possible: keep `score_one_direct`'s reduction, stream many rows per simdgroup. `80` measured the live scorer at 0.18 ms per token at 2K, 0.45 ms at 8K and 1.37 ms at 32K: the rewrite's gate is closed for the target mix (§6) |
| #1060 | metal: radix-select top-k for the V4.1 indexer | open | `be6a8ce` | 1 | 2026-09-25 | `drop: output`: differs from the bitonic network on tied scores (set and order). Given up: under 1 ms per token at 32K, 2-4 ms at 128K, estimated; measured on this machine at 435K (§6) |
| #1056 | Metal: optimize Qwen3.8 kernels, MTP state and SSD MoE scheduling (Up tp 40%) | open | `b1af94b` | 30 | 2026-09-25 | not reachable from V4.1: its SSD commits are Qwen-gated; the eviction-plan idea would trim only prefill seeding, under 1% (§7) |
| #1049 | perf(v41): reuse gathered KV across scalar reuse layers | closed | `0c5fa64` | 3 | 2026-09-25 | `history: resident`: `0c5fa64` requires `!g->streaming`; closed by its author at +0.79% on top of #1041. The other two commits are #1041's (§3) |
| #1043 | metal: Q4_K group-6 expert table by default for DeepSeek V4.1 Flash (+2.3% decode on M3 Ultra, greedy-identical) | open | `0e48ed8` | 1 | 2026-09-25 | `history: quant`: the group-6 table needs Q4_K gate and down, and `!g_ssd_streaming_mode` (§6) |
| #1042 | v41: fuse the single-box decode glue (HC, MoE, attention): +20% on M3 Ultra on top of #1041, bit-exact | open | `6e92e92` | 7 | 2026-09-25 | `history: zone`: the glue zone goes to #1073's line, one PR per zone. As submitted it is not exact against `0aaea5a` (stale softplus, #832's tie order) and M5 is untested; a port would need #1090's router and hardening (see Commits). About +3-6% decode estimated here (§5) |
| #1041 | v41: queue single-box decode layers and commit each without waiting (+37% decode on M3 Ultra, bit-exact) | open | `fdbf7f2` | 2 | 2026-09-25 | `adopt` `bd6f912` -> `30-decode-layer-queue`, with two scope fixes; `fdbf7f2` is `history: resident`. Measured on M2 Ultra Q2 SSD 10.64 -> 12.08 t/s; here decode +13.3% (8192) and +13.1% (2048), ttft +8.4-8.7%, bitwise (§3) |
| #1035 | engram: parallelize DeepSeek V4.1 Flash decode reads on macOS | open | `ce0c537` | 5 | 2026-09-25 | superseded by `6c00e2d` + `077a257`: main reads with 16 dispatch workers; its hook would only fire in `ds41_graph_step_batch`, which streaming never runs (§7) |
| #1034 | metal: reduce decode synchronization for DeepSeek V4.1 Flash SSD streaming | open | `0a21d1a` | 3 | 2026-09-25 | `adopt` `9b50495` -> `30-decode-layer-queue`, test and bench flag only (landed with `bd6f912`'s queue): its queue is `bd6f912`'s without the flush, opt-in. `7a18d09` not needed, `0a21d1a` docs. Measured M2 Ultra Q2 SSD 10.17 -> 11.32 t/s (§3) |
| #1033 | metal: add opt-in slab residency for DeepSeek V4.1 Flash （M2 192GB 0.25tk/s -> 13tk/s) | open | `36aecab` | 5 | 2026-09-25 | `adopt` `66f757b` -> `40-ssd-expert-reads` S4, default on (`DS4_METAL_DISABLE_STREAMING_SLAB_RESIDENCY`), by the owner's decision against decode 8192 -0.37% (see Commits). Its bench and CSVs are not taken. The other four commits are merges, a bench and docs |
| #1027 | Make BPE merging O(n log n) for large CJK pieces | open | `ee2e3a8` | 1 | 2026-09-25 | superseded by #873 (`142d95b`, adopted in `upstream-fixes`): the same heap BPE, smaller, no env switch; this one calls `getenv` per piece and advertises a `DS4_BPE_VERIFY` that does not exist (§6). If #1027 reaches upstream/main, resolve `bpe_emit_piece` in favour of `142d95b`'s version, with an `sf-ablate` marker at the site |
| #1010 | kv-cache: lazy-grow compressed KV caches instead of full-ctx up front | open | `c39be7b` | 1 | 2026-09-25 | not reachable from V4.1: CPU cache and generic `metal_graph_*` only; `ds41_graph_alloc` is untouched. A lazy-growth port would be an idea for 1M contexts only (§6) |
| #959 | metal: prune top-k argsort merge rounds to top_k | open | `b4605a0` | 3 | 2026-09-25 | `history: long`: `4b9ff60` is exact and covers the non-causal merge V4.1 decode uses; about 0.1 ms per token at 32K, 1 ms at 128K, estimated (see Commits) (§6) |
| #957 | fix(metal): coalesce adjacent --layers model map spans | open | `f22be7b` | 1 | 2026-09-25 | `drop`: rewrites the map function the V4.1 SSD initial map, the streaming prefill map and the TP shard map share, on a base that predates `660e1d4`'s view-lifetime handling (§6) |
| #954 | metal: pre-M5 optimizations — +3.65% MXFP4 prefill on M3 Ultra | open | `1b57506` | 21 | 2026-09-25 | not reachable from V4.1: MXFP4, pre-M5 gates or the old graph; `0c2a0d5` is `history: chip` (see Commits) (§8) |
| #952 | AProjQ4: imatrix-guided Q4_K attention and GPU runtime optimizations | open | `e9cc3d7` | 94 | 2026-09-25 | based on `0aaea5a`, with V4.1-specific SSD commits. `a2e2ea5` `drop` (see Commits); `a3043bb` early load `history` (measured neutral in `50`, see Commits), `bac91c2` + `c12d639` `adopt` (`60`, ttft 2500 +14.2%, append +1500 +42.6%); six small fusions `history: zone`; `2c9d48f` `drop` (see Commits). The Q4_K attention itself is `quant` (§8) |
| #947 | Withhold the automatic Metal 4 tensor enable on M5 until accumulate parity | closed | `a11bf74` | 1 | 2026-09-26 | `drop`: closed upstream. Main keeps the tensor route on M5, V4.1 prefill dispatches the `_mpp_packed` kernels on it (§8), and the parity oracle runs on it; its drift claims were on GLM-5.3-Q2 |
| #902 | M2 Ultra benchmark + whitelist it for two pre-M5 fusion paths | open | `3a84f40` | 3 | 2026-09-25 | `drop`: an M2-only whitelist (§8) |
| #874 | Tune the Metal backend for M3 Ultra | open | `d06eba3` | 11 | 2026-09-25 | `history: resident` for `595e06d`, the only device-agnostic commit (see Commits); the rest is V4 Flash, FP8 KV and M3 Ultra work (§8) |
| #873 | tokenizer: fix bpe_emit_piece's O(n^2) merge loop (#853) | open | `142d95b` | 1 | 2026-09-25 | `adopt -> upstream-fixes`, preferred over #1027: the same heap BPE with ties broken as before, so tokens are identical; `bpe_emit_piece` is on the V4.1 tokenization path, and a long CJK or Thai piece made it quadratic on every server request (§6) |
| #864 | metal: speed up IQ2_XXS MoE prefill with half LUT and split MPP | open | `482e246` | 1 | 2026-09-25 | `history`: the IQ2_XXS half LUT, measured slower at two of three chunk shapes in `60-prefill-sweeps`; the split MPP is `drop: output`. Claim: V4 Flash resident M5 Max +5-8% prefill (see Commits) (§8) |
| #852 | metal: keep TP gate waits out of compute command buffers | open | `e01e215` | 1 | 2026-09-25 | `open`: a TP multi-session watchdog fix that applies under server session batching; the patch is 296 commits behind main and predates the poll gates, so it is not hand-ported. TP on two Macs is deferred (§3) |
| #850 | metal: scale default prefill chunk with prompt length | open | `7e8fd8b` | 1 | 2026-09-25 | not reachable from V4.1: `ds4_effective_prefill_chunk` is gone; V4.1 overrides `prefill_cap` (§7) |
| #849 | ssd streaming: router-lookahead expert prefetch, +5.2% on top of #848 (output byte identical) | open | `9b4bb9e` | 2 | 2026-09-25 | `history` `60051d4`: not ported; its ceiling here is below its threshold (`50-ssd-miss-overlap` S0: 0.46 of 2.2 ms of pread a decode token is 1.0 ms, under twice 1.5% of a 45.6 ms token). As written it is also inert on V4.1 (F16 routers only, relies on hash layers). Measured +5.2% only on top of #848, -5.5% without it (see Commits) (§7) |
| #848 | ssd streaming: packed expert file, +10.7% on DeepSeek V4 Flash (output byte identical) | open | `1bc2fac` | 1 | 2026-09-25 | `drop`: the packer frees the GGUF's expert space that V4.1 prefill still maps through mmap, so it would compute on zeros; its gain came with a higher average read time and likely a fragmented baseline (§7) |
| #846 | metal: M1-class decode tuning, n-gram speculation, and batch-verifier groundwork | open | `8b08c21` | 1 | 2026-09-25 | `drop`: M1-only gates; the n-gram speculation needs a verifier the child does not have (§8) |
| #832 | metal: canonical top-k order + exact streaming top-512 selector | open | `eb2e545` | 9 | 2026-09-25 | `drop`: the canonical comparator reaches V4.1's non-causal sorts and breaks the invariant that decode and batch ids match; stream512 is unreachable; four commits are patch-identical to #830/#831 (§6) |
| #831 | metal: register-blocked, K-register-resident indexer prefill scorer (tiled4+tiled5) | open | `f7ad40c` | 5 | 2026-09-25 | not reachable from V4.1: the V4 Flash pre-M5 tiled scorer (§6) |
| #830 | metal: wide-tile indexer prefill scorer over half-packed Q/K (bit-exact, +4.7% prefill at 64k) | open | `55b7103` | 1 | 2026-09-25 | superseded by #831: its only commit is #831's first (§6) |
| #828 | metal: non-blocking GPU stage timestamps behind DS4_METAL_GPU_STAGE_TIMESTAMPS | open | `3add8f9` | 3 | 2026-09-25 | `open`: a diagnostic, off by default (see Commits). In SSD mode the buffers committed inside the routed MoE are untagged, so every committed buffer must be tagged while the probe is on (§3) |
| #822 | perf: optimize resumed streaming prefill boundaries | open | `b26a33c` | 1 | 2026-09-25 | not reachable from V4.1: its `metal_graph_prefill_*` and `test_engine_mgpu_placement.c` are gone (§7) |
| #798 | fix DeepSeek SSD and DSpark integration | open | `fb285af` | 3 | 2026-09-26 | `drop`: a DSpark change. Its SSD admission ledger (`ds4_ssd.c`) exists to budget the DSpark support GGUF under streaming; the child has no speculative decoding, and the remaining hunks sit on an August base |
| #782 | metal: lightning-indexer-organized DS4 indexer scorer (llt) | open | `d5c8fd0` | 1 | 2026-09-25 | not reachable from V4.1: V4 Flash 64-head scorers, and its prefill was measured not exact. Its decode layout is an idea for a bitwise rewrite of #1061 (§6) |
| #778 | dspark: fold first-token forward into verify + bit-exact M5 Metal decode wins | open | `d81a28f` | 3 | 2026-09-25 | not reachable from V4.1: DSpark, and HC-spread fusions only in the removed `metal_graph_encode_decode_layer_phase`; `c813ff1` is #777 (see Commits) (§8) |
| #777 | metal: fix staged B-tile tensor extents in the mm_id mpp kernel | open | `9cb0271` | 1 | 2026-09-25 | `next sync`, not cherry-picked: bit-identical; the swapped extents compile identically while NR1 = NK = 32, so it is a no-op today; it waits for upstream/main (§6) |
| #770 | metal: gate the M3-class fusion whitelists on the pre-M5 predicate | open | `dfea3a7` | 1 | 2026-09-25 | `drop`: the predicate swap changes nothing on "Apple M5 Max" (§8) |
| #758 | metal: accelerate M5 Max indexed prefill | open | `a3393d7` | 1 | 2026-09-30 | `history`: the rb16 hunk, bitwise, measured slower at 2048 rows in `60-prefill-sweeps`; fused512 is unreachable. Claim: V4 Flash resident, attention stage -11%, prefill +2.9% (see Commits) (§6) |
| #743 | metal: add optional polled release fence for the TP gate (~23% decode gain with `--tensor-parallel`) | closed | `0dcbfbc` | 1 | 2026-09-25 | superseded by `1a976b7`, main's default bounded GPU poll release (§3) |
| #739 | cuda: retain routed experts in bounded cache | open | `05632d2` | 3 | 2026-09-25 | not reachable from V4.1 (CUDA): the Metal cache already has per-(layer, expert) entries with decayed hotness and an LRU tie-break (§7) |
| #738 | cuda: overlap streamed expert uploads with compute | open | `e747490` | 2 | 2026-09-25 | not reachable from V4.1 (CUDA): unified memory has no upload step (§7) |
| #725 | ssd: enforce streaming cache floor at one-prefill minimum | open | `d7716f5` | 1 | 2026-09-25 | `drop`: a 240-slot floor; the cache here holds about 8090 slots (§7) |
| #647 | cuda: implement real per-(layer,expert) LRU for --ssd-streaming-cache-experts | open | `ab98473` | 4 | 2026-09-25 | not reachable from V4.1 (CUDA) (§7) |
| #621 | Support AProjQ4 GGUFs: Q4_K dense attention projections; Metal, ROCm and CUDA performance improvements; SSD streaming support for speed-bench; quality-of-life improvements; bugfixes | closed | `6a20b13` | 189 | 2026-09-25 | superseded by #952, except its SSD-read commits: `adopt` `8f5a745` -> `40-ssd-expert-reads` (split 4 by default), `f7695ea` `history` (see Commits); `61e35e2` `history` (`110`, see Commits) (§8) |
| #570 | metal: pread pool dispatch stats and IO-tier pinning for streaming experts | open | `66ca6ef` | 2 | 2026-09-25 | `adopt` `a1afb82` -> `40-ssd-expert-reads` (pool queue depth and GB/s in the timing summary; its first reading found decode reads at 4% of a token); `66ca6ef` `drop` (see Commits) (§7) |
| #559 | Add opt-in fused Q2 down-sum kernel | closed | `3d185ea` | 1 | 2026-09-25 | `drop`: atomic float adds in a nondeterministic order; the simdgroup path it changes is unused on M5 (§8) |
| #555 | Optimize Metal prefill and decode on all Apple Silicon chips | closed | `97efe60` | 3 | 2026-09-25 | already in main (`427e281`): its M5 part already runs in V4.1 prefill (§8) |
| #533 | metal: stop expert-miss readahead racing the pread pool (+13% GLM streaming decode) | closed | `20df520` | 3 | 2026-09-25 | `drop`: withdrawn; turning off the miss read-ahead by default regressed main's prefill. The question it raises was answered without code by `DS4_METAL_DISABLE_STREAMING_EXPERT_READAHEAD` in `40`'s sweep: read-ahead off is neutral here (decode 8192 -0.1%, append +300 +0.0%, ttft 5000 -0.2%) and the default stays (§7) |
| #514 | Add sidecar for speed up ssd streaming | closed | `40d8de2` | 17 | 2026-09-25 | `drop`: closed by its author as useful only on low-RAM machines; its Q4 knobs drift tokens (§7) |
| #499 | Opt-in mlock of non-routed weights for SSD streaming (DS4_MLOCK_NONROUTED) | open | `d6a800e` | 1 | 2026-09-25 | superseded by `22e4172` where its 7/8 budget admits the statics; at `80GB`/`82GB` it refuses them, and `760` locks them against the user wire limit instead (same idea, automatic, no switch to turn on; 2026-11-07) |
| #464 | Fix slow decodes "poisoning" sleep times when using power throttling | open | `5e86cc4` | 2 | 2026-09-25 | not reachable from V4.1: it refuses `--power` below 100 (§7) |
| #454 | Metal: keep selected-address SSD prefill opt-in by default | closed | `356b450` | 1 | 2026-09-25 | not reachable from V4.1: `ds41_moe_batch` passes `force_resident = true`, so prefill never takes the batch selected-address path (§7) |
| #420 | Metal: protect tensor alloc/free byte counters with a mutex | open | `0bf5938` | 1 | 2026-09-25 | already in main (`d75e23d`): the counters sit under `g_tensor_mu` (§6) |
| #418 | Metal: FP8-packed compressed-KV cache + long-context memory optimizations | open | `2c54713` | 1 | 2026-09-25 | not reachable from V4.1: old-graph KV code, and its FP8 store is lossy; V4.1's compressed KV is already FP4/FP8 (§8) |
| #399 | Add multi-column attn-out low projection kernel for small batches | open | `1327f3a` | 1 | 2026-09-25 | `drop`: only 2-8-token prefill chunks, not bitwise; multi-session batching is refused under streaming (§6) |
| #307 | bench: add routed expert locality profiler | open | `e5455bb` | 1 | 2026-09-25 | not reachable from V4.1: CPU-only hooks; the Metal `DS4_EXPERT_PROFILE` is wired only into the old `metal_graph` path (§7) |
| #306 | metal: simdgroup MMA mini-GEMM for decode MoE [experimental] | closed | `6bfe54f` | 1 | 2026-09-25 | `drop`: measured slower on M5 Max, 30.1 -> 14.6 t/s (§8) |
| #169 | Metal: speed up M5 Max decode indexer | closed | `41cf971` | 6 | 2026-09-25 | `drop` (in main, modified): M5 support landed differently; its decode top-k 512 -> 8 changes output (§6) |
| #149 | Metal: correctness-gate M5 Max 4096 prefill (+5%) | closed | `b111079` | 2 | 2026-09-25 | superseded: the scratch change is in main, chunk sizing is now `ds41_prefill_limit`, and its barrier removal touches legacy kernels only (§8) |
| #73 | fix(ds4): Implement MoE low-memory streaming to work around macOS's kernel bug. | open | `c5d6349` | 1 | 2026-09-25 | `drop`: CPU `--low-mem` on a May base (§7) |
| #24 | Add experimental mlx-flash streaming mode | closed | `c20e478` | 11 | 2026-09-25 | `drop`: predates SSD streaming; rejected upstream (§7) |
| #15 | Add Metal 4 M5 prefill optimizations | closed | `b109d85` | 35 | 2026-09-25 | in main, modified: squashed as `63ceed6`; the routed-MoE TensorOps were removed (`d4fba7b`) and rebuilt as the packed kernels (`2ea3839`, `bd66c40`) (§8) |

## Commits

### #1128 (head `fa7bc8a`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `d7b0b31` | Use the BF16 mat-vec kernel when in_dim is not a multiple of 16 | adopt -> `upstream-fixes` | `ds4_gpu_glm53_matmul_bf16` serves the V4.1 vision encoder. mul_mm loads whole 32-value K tiles of 16-value blocks, so its 588x1024 BF16 patch embedding read 20 weights (40 bytes) past each row: the next row's finite weights times the zeroed activation tail, and for the last row (the last tensor of the vision GGUF, ending at EOF) the zero tail of the final page: latent. The mat-vec bounds the row and keeps float operands, where mul_mm rounded weights and activations to half, so vision output changes at half-rounding level, not bitwise; text output is untouched |
| `82ffb0c` | Reject partial head groups in indexed mixed-batch attention | next sync | a latent guard on `ds4_gpu_attention_indexed_mixed_batch_heads_tensor`; V4.1's head counts are multiples of 8 (64, or 32 per TP rank). Not cherry-picked: waits for #1128 in upstream/main |
| `3cbbb19` | Reject visual masks with more raw keys than positions | next sync | a latent guard on `ds4_gpu_fill_visual_mixed_batch_mask`, which vision prefill reaches. Not cherry-picked: waits for #1128 in upstream/main |

`ad14a5f` and `fa7bc8a` patch the Qwen4 indexer, which the child does not have.

### #1126 (head `242da6b`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `242da6b` | Resolve the keep-alive pipeline before starting keep-alive threads | adopt -> `upstream-fixes` | `ds4_gpu_queue_keepalive_start` runs by default after the model view warm-up; the race is a crash, not a speed change. The child's `--boost` decode keep-alive (`220`, `ds4_gpu_decode_keepalive`) starts the same thread and resolves the pipeline first too; without it, `--boost` with `DS4_METAL_DISABLE_QUEUE_KEEPALIVE=1` started a thread that exited on "pipeline missing" |

### #1125 (head `6c41f9b`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `a0fe413` | Return streamed-expert slab slots on every load error path | adopt -> `40-ssd-expert-reads` | a lost slot shrinks the cache for the rest of the process |
| `2cf7986` | Mark GPU-copy expert entries in flight until their blit runs | adopt -> `40-ssd-expert-reads` | the default path: prefill seeds the cache through `seed_experts_gpu_copy`; an idle-looking entry could be recycled before its blit ran. Costs the first token after a sweep about 110 ms (first token 2048 -5.8%), which waits for the seeded entries |
| `a6fc294` | Keep per-layer expert cache counts in sync with live entries | adopt -> `40-ssd-expert-reads` | `clear_layer` forced the count to 0 with in-flight entries still live, and the victim scans drifted |
| `6c41f9b` | Skip in-flight entries when pruning the global expert cache | adopt -> `40-ssd-expert-reads` | `prune_global` could pick an in-flight entry forever and hang decode. Not reachable from V4.1's main thread (the load path waits for in-flight entries before pruning); taken with the rest, a two-line guard |

### #1123 (head `4f9d0e8`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `a54b5b0` | Keep chunked prefill within the SWA ring capacity | next sync | patches `metal_graph_prefill_chunked_range`, which the child deleted: keep the deletion. V4.1's `raw_prefill` holds `prefill_cap + 128` rows and a chunk never exceeds `prefill_cap` |
| `04b6423` | Derive HC expand barrier target from the arrival index | next sync | kept layer-slice code; merges cleanly |
| `afab7d6` | Skip pair-swiglu MoE matmul for any split TP world | next sync | a no-op: `g_tp_split_world` is only 1 or 2, so the new condition equals the old. Not cherry-picked: waits for upstream/main |
| `b354216` | Fix IQ2_XXS pair-swiglu gate/up row indexing | adopt -> `upstream-fixes` (first hunk) | reachable under streaming too: `ds41_moe_batch` passes `force_resident`, so the decoder suffix's 1-row tile (sweeps of 8192 rows and up) and a resident session batch use `kernel_mul_mv_id_iq2_xxs_pair_swiglu_f32`. Output unchanged: the gate/up rows are not read downstream and `dst_mid` was already right. The second hunk patches the `pack2_overlap` kernel, which the child deleted: dropped |
| `4f9d0e8` | Zero unused scratch lanes in FP8 KV quantize amax reduction | next sync | a real kernel bug, latent twice for V4.1: `n_nope` = 448 = 7 x 64, and V4.1 does not dispatch these kernels (kept layer-slice code). Merges cleanly; not cherry-picked: waits for upstream/main |

### #1090 (head `849e039`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `d975878` | metal: fuse resident DeepSeek V4.1 decode on M3 Ultra | history: zone + resident + chip | its select-only router replicates the bitonic network exactly, ties and padding included, with the current softplus: the fix a #1042 port needs. The HC norm and shared-expert parts are #1042's subset; the histogram top-k needs GLM kernels; the Q4 tail cull and the M3 Ultra queue are inert here |
| `d3d6f6c` | metal: pipeline V4.1 decode and enforce exact fallback behavior | history: resident + chip | the pipeline is M3 Ultra resident only. Its hardening (runtime clamp and width arguments, a zero-safe collapse, fallback instead of failure, edge-value tests) goes with any #1042 port; the Engram overlap is negligible |
| `34794be` | glm: refine exact routing and preserve literal tool checkpoints | open | GLM routing is not reachable; its server KV tool-map rewrite is reviewed separately |

`06ba1c5` and `3cba8f0` are GLM (not reachable); `849e039` is docs. Both #1090
and #1042 define `kernel_dsv41_mul_mv_q8_0_f32_bf16`, in different files.

### #1073 (head `cad7933`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `2a281b0` | Queue DeepSeek V4.1 decode layers on a single node | drop | the variant measured against #1041's `bd6f912`: flushes after layer 0 and every second layer; `engram_rows_b` removes the layer-13 drain on one box. Ported in `30-decode-layer-queue` (bitwise) and reverted: against `bd6f912` decode 8192 -2.0%, decode 2048 -3.5% (one valid pair), ttft 2500 -0.9%, ttft 5000 -0.6%, guard decode -0.8% |
| `29ce271` | Give DeepSeek V4.1 prefill rows their own second Engram table | drop | only needed by `2a281b0`'s `engram_rows_b` (the fallback when `DS4_METAL_DISABLE_V41_BATCH_HC` is set); reverted with it |
| `1011874` | Publish DeepSeek V4.1 ratio-1 keys in batches on Metal | adopt -> `60-prefill-sweeps` | S2a: the Apple-only `ratio == 2` gate removed, so ratio-1 layers publish keys in one batch (the exact-rows projection was already in the child). Bitwise; against S1b ttft 2500 +0.6% (+0.3..+1.1), ttft 5000 +0.4% (+0.2..+1.0), ttft 7500 +2.3% (+0.1..+5.4); one line deleted, none added |
| `3b7f8f2` | Select every key for short DeepSeek V4.1 index rows | adopt -> `60-prefill-sweeps` | S2c, built on `ce5a812`: rows with at most 512 visible keys take them all, and the batched top-k starts at 512 visible keys instead of 1024. Bitwise (the batched indexed attention sorts the ids); against S2b ttft 7500 +4.3% (+3.3..+9.7), the other ttfts across zero |
| `ce5a812` | Select DeepSeek V4.1 candidate blocks in batches | adopt -> `60-prefill-sweeps` | S2b. Not guard-only, as first recorded: in the child the per-row candidate loop ran for every batched top-k row at layers >= 20; the commit batches it and skips rows seeing at most 2048 blocks, whose `block_mask` nothing reads. Bitwise; two invocations pooled against S2a ttft 7500 +1.69% (+0.77..+3.26), the other ttfts across zero |
| `ccbf2c0` | Run the DeepSeek V4.1 decoder suffix from 2541 tokens | adopt -> `60-prefill-sweeps` | with `4fbbc4a`'s sweep half, `64240fb` and `798c64f`, whose net is `798c64f`'s state. S1a, `ds41_prefill_count`: a 3072-8191 remainder runs as one wide sweep only where the tail is 0 or at least the pos > 0 minimum (1024 here), so it merges a tail `main` would batch anyway; `798c64f` tested the pos-0 minimum (256), which batches 5K's 904-token tail, `drop: output`. Against `main` with `--cache-policy-change`: ttft 3500 +79.3% (+70.8..+81.7), ttft 7500 +39.4% (+38.1..+40.2), bitwise. S1b, the decoder suffix from 2541 rows with tile-rounded starts and 128 warm rows: against S1a ttft 3500 +2.6%, ttft 5000 +2.2%, ttft 7500 +30.2% (+29.7..+30.3), bitwise |
| `64240fb` | Prefill DeepSeek V4.1 prompts under 8192 tokens on the plain schedule | adopt -> `60-prefill-sweeps` | see `ccbf2c0` |
| `798c64f` | Round a short DeepSeek V4.1 sweep down only for a token-major tail | adopt -> `60-prefill-sweeps` | see `ccbf2c0`; its `DS4_METAL_DISABLE_V41_SHORT_SWEEP` switch restores the plain schedule |
| `e768396` | Skip DeepSeek V4.1 candidate selection while every block is kept | history: no gain | exact: up to 2048 blocks the filter is the identity, and at ctx 32768 the index never exceeds 2048 blocks, so in decode it removes the candidate kernels outright (3 at layer 20, 1 at each later index layer). Measured in `70` S1, bitwise, two invocations pooled: decode 2048 +0.00% (-0.64..+0.57), decode 8192 +0.21% (-0.21..+0.79). Neutral, and it adds a line |
| `4fbbc4a` | Encode the DeepSeek V4.1 vocabulary head before the last decode drain | history: no gain | the head half, measured in `70` S5 on the child's own queue (`30`): bitwise (`DS4_METAL_DISABLE_V41_QUEUED_HEAD` exact), two invocations pooled, decode 2048 +0.19% (-1.09..+0.43), decode 8192 +0.16% (-0.07..+0.30), append +300 +0.07%. Neutral and it adds lines. Its short-sweep half is in `60-prefill-sweeps` through `798c64f`'s net state (see `ccbf2c0`) |
| `edceb7a` | Select DeepSeek V4.1 experts in one dispatch | adopt -> `70-decode-glue-fusions` | S2, kernel and entry points from the head (`kernel_dsv41_router_one` with main's polynomial softplus, `ds4_gpu_dsv41_router_rows`). It is bitwise against the bitonic chain on 384 experts: 64 random rounds, forced ties, all equal, all logits at -120, signed zeros and denormals. `--decode-switch` with `DS4_METAL_DISABLE_V41_ROUTER_ONE` is exact. 256 experts take V4 Flash's fused fast path, which this child never reaches. Against `main`, two invocations pooled: decode 2048 +1.15% (+0.63..+1.50), decode 8192 +1.28% (+0.67..+1.73); append +300 +2.4%, ttft 2500 +2.4% |
| `d95f8b6` | Round DeepSeek V4.1 activations inside the producing kernels | adopt -> `70-decode-glue-fusions` | S3: BF16 rounding folded into the Q8_0 matvec, RMS norm, HC sum/expand and rope, about 8 dispatches per layer. Only the single-row sites; prefill keeps its own path. Bitwise. Against S2, two invocations pooled: decode 2048 +1.14% (+0.79..+1.38), decode 8192 +1.14% (+1.02..+1.42); append +300 +1.1%, ttft 2500 +2.2% |
| `1923131` | Match the rope contraction of the DeepSeek V4.1 fused rope-quantize store | adopt -> `70-decode-glue-fusions` | taken with `d8d1523`'s rope store (`70` S4c, kept). The explicit `fma` matches what `kernel_dsv41_rope` compiles to; the bitwise unit test passes on M5 |
| `d8d1523` | Speed up DeepSeek V4.1 Metal decode and run DSpark verify rows on its kernels | adopt -> `70-decode-glue-fusions` | the non-DSpark subset, ported by hand and cut by call site (`70` S4a-g). The kernels and entry points come from the head; the `_rows` forms, the MMA rows and the verify paths are not taken. Bitwise against the previous site at every harness frontier. S4a, HC block input (`DS4_METAL_DISABLE_V41_HC_BLOCK_INPUT`): kept, decode 2048 +1.3% (+0.8..+1.4), decode 8192 +0.9% (+0.3..+1.6). S4b, paired projections, pair norm and q_b with RoPE: kept, two invocations pooled, decode 2048 +0.36% (+0.14..+0.63), decode 8192 +0.47% (+0.38..+0.66). S4c, RoPE + quantize + store (`DS4_METAL_DISABLE_V41_ROPE_QUANTIZE`, with `1923131`): kept, two invocations pooled, decode 8192 +0.80% (+0.52..+0.94), decode 2048 +0.43% (+0.00..+0.67). S4d, attention staged with the gather (`DS4_METAL_DISABLE_GATHERED_KV_STAGE`, `kernel_dsv41_flash_kv_stage`): kept, two invocations pooled, decode 2048 +0.71% (+0.48..+0.85), decode 8192 +0.72% (+0.43..+0.94). The flash head share was gone by the head. S4e, attention output and shared down fused into the HC expand (`DS4_METAL_DISABLE_V41_EXPAND_FUSION`): kept without the low projection that folds in the inverse rope (`kernel_dsv4_attn_out_low_q8_0_f32_rope`). With it the site was 1.4% slower, and 2.1% slower with the expand off. Without it, two invocations pooled: decode 2048 +0.66% (+0.49..+1.02), decode 8192 +0.69% (+0.57..+0.91). S4f, shared gate/up SwiGLU in one dispatch (one row; the `_rows` and MMA rows kernels not taken): kept, two invocations pooled, decode 2048 +0.53% (+0.26..+0.68), decode 8192 +0.47% (+0.33..+0.71). S4g, Engram rows read on workers while the first layers encode (`ds4_engram_read_batch_start/_finish`, Apple path only; the reader-count change and the F16 rounded projection not taken): kept, two invocations pooled, decode 8192 +1.20% (+0.82..+1.41), decode 2048 +0.59% (+0.05..+1.24), append +300 +1.30% (+1.14..+1.78) |
| `a3f6f31` | Port the decode-control regression test and fix its router batch call | adopt -> `70-decode-glue-fusions` | S0, tool step: `check_decode_control` opened with `ssd_streaming = true`, as `make test-deepseek41-decode-switch SWITCH=<env>`. It compares logits, Engram history and KV state bitwise over 65 decode steps after 511- and 2047-token prefixes. PASS with `DS4_METAL_DISABLE_V41_DECODE_FLUSH`, and it fails at the first logits when a decode BF16 rounding is skipped only without the switch. The router batch call fix is `d8d1523`'s signature, not taken |
| `c6f4086` | Fold the DeepSeek V4.1 RoPE quantize test into the Metal test | adopt -> `70-decode-glue-fusions` | the test only, as `check_rope_quantize` in `tests/test_deepseek41_metal.c` (S4c) |
| `0ac42d6` | Tidy the DeepSeek V4.1 comments and switches | adopt -> `70-decode-glue-fusions` | the head text of the kernels and entry points `70` ports (its comment style is in them); no hunk taken on its own |
| `8be1005` | Fold the one-row DeepSeek V4.1 entry points into their rows form | adopt -> `70-decode-glue-fusions` | the rows-form entry points are called with one row (`router_rows`, `hc_block_input_rows`, `norm_pair_rows`, `matmul_expand_rows`); their rows > 1 kernels serve DSpark verify and are not taken |
| `a15028e` | Round DeepSeek V4.1 vectors with the shared bf16 helper | adopt -> `70-decode-glue-fusions` | taken with the head text of `metal/dsv41.metal`'s ported kernels |
| `4b1b151` | Score DeepSeek V4.1 index keys with one thread per key on Metal | drop: output | a different reduction; top-2048 can flip at near-ties. Given up: medium at 8K keys and above, estimated |
| `af7c02b` | Select DeepSeek V4.1 index candidates with a radix select on Metal | drop: output | ties by ascending id, and many scores tie at 0 after ReLU. Given up: medium at 16K keys and above, estimated |
| `262b4a6` | Multiply DeepSeek V4.1 verify rows through simdgroup matrices | drop: output | "rounds a few outputs differently"; built for DSpark verify. Nothing given up single-session |
| `a6b50ff` | Multiply the DeepSeek V4.1 shared expert and attention output rows through simdgroup matrices | drop: output | as `262b4a6` |
| `7da9535` | Sync idle server slots in the engine's prefill chunk | drop: output | `--batched-sessions` only: 2048 -> 8192 quanta change the chunking numerics. Given up: 4x fewer sweeps in batched server mode |
| `9f3892d` | Write DeepSeek V4.1 tensor-parallel partials into the slab slot and bind once | history: two-macs | TP pair only |
| `a13b513` | Split the DeepSeek V4.1 shared expert across the tensor-parallel ranks | history: two-macs | TP pair only |
| `867465c` | Fold the DeepSeek V4.1 tensor-parallel gate sums into the hyper-connection expand | history: two-macs | TP pair only |
| `c9bfdcc` | Release DeepSeek V4.1 tensor-parallel decode gates inside the command buffer | history: two-macs | TP pair only |
| `8387625` | Drop the DeepSeek V4.1 tensor-parallel gate trace | history: two-macs | TP pair only |
| `4fe6a78` | Guard the DeepSeek V4.1 tensor-parallel flag folds for non-Apple builds | history: two-macs | TP pair only |
| `d744ebb` | Run Q4_K DeepSeek V4.1 experts on the compact resident tiles | history: quant | Q4_K, pre-M5, resident |
| `5432223` | Keep the resident Q4_K expert tiles to the DeepSeek V4.1 shape | history: quant | Q4_K, pre-M5, resident |
| `e49643f` | Run the DeepSeek V4.1 shared expert beside the routed experts on Metal | history: quant | MXFP4, resident |
| `5c2dac7` | End the tensor parallelism bind line | adopt -> `upstream-fixes` | a log newline, applied by hand: #1073 is not merged, so a sync would not bring it. The same commit also ends the eleven `ds4_tp_worker_run` log lines in `ds4_tp.c`, which `5c2dac7` and upstream/main leave without a newline |
| `4f80638` | Keep the DeepSeek V4.1 wide index scorer exact and off the GLM path | history: long | fixes `4b1b151`'s wide scorer, which the child does not take: `fp contract(off)` in its head sum, and an FP4-only gate. That claims the wide kernel exact for V4.1's FP4 query and keys, which would lift `4b1b151`'s `drop: output` after a bitwise check. The kernel runs from 8192 index rows, so contexts from 32K tokens at ratio 4 |
| `ff95f53` | Reset the radix top-k scratch for new row counts and keep it to DeepSeek V4.1 | drop: output | fixes and scopes `af7c02b`'s radix select, which the child does not take (ties by ascending id) |
| `cad7933` | Keep the DeepSeek V4.1 matrix rows, idle prefill and DSpark checks off other models | drop | scopes code the child does not take: the matrix rows of `262b4a6` and `a6b50ff`, and `7da9535`'s idle prefill quantum (all `drop: output`). Its `--dspark` check goes with the DSpark commits |

The other commits: the nine DSpark commits (`a60edc6`, `c674b19`, `1e3bcf8`,
`bd85ba6`, `b7bcccd`, `1c69206`, `fd70919`, `258ad33`, `66dff86`) are
`history: verify` (`310`, 2026-10-28: one verify row costs about 0.6 of a
decode token under streaming, main projects under 1x on code; see
`perf-record.md`, DSpark verify cost under streaming); `66dff86` also matters for reaching the head state of `d8d1523`;
`8d73a0e` is `drop` (turns off `tp_shard`, breaking the 2 x 128 GB layout);
`dc81436` is not reachable (Q4/MXFP4 fallback); `7d89c59` is `drop` (test
plumbing for `4b1b151`'s scorer); `c4b66b9` is `drop` (the function it
deletes is already gone from the child); the quantizer commits `c016ea7`,
`0b2d6e2`, `b3d4a26` and the docs `aea1a0b` are not applicable; `ed43e1a`,
`2a55193`, `9219757` are CUDA; `3d3c83b` is a merge.

### #1067 (head `dceba87`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `6f7319c` | Metal V4.1 decode: flush command buffers every few layers instead of waiting per layer | history: resident + chip | `ds41_decode_queue_enabled` requires `!streaming` and a pre-M5 chip. Its separate Engram buffer per table removes only the layer-13 drain, one wait in streaming |
| `fd6dca4` | Metal V4.1 decode: read both Engram tables on reader threads while the GPU runs layer 0 | history: resident | the reader concurrency is already in main; what is left, both tables overlapped with the layer-0 encode, is under 0.5 ms per token estimated. Its original join at the first flush was unsafe; `dceba87` fixes that |
| `d1738d2` | Metal V4.1 decode: allocation-free pipeline lookup for the plain getters | adopt -> `130-m5-decode-submission` | the plain getter on the fast cache with a sentinel nsg, armed for every V4.1 decode step (not only pre-M5); its three getenv snapshots name knobs this child does not have. Encode after each selected-id readback is on the critical path here: decode 2048 +0.42% (+0.28..+0.63), 8192 +0.23% (+0.02..+0.67), bitwise |

`2f59c4e` is `drop` (pre-M5 only, measured neutral, and it pushes int and bf16
payloads through the f32 copy kernel); `dceba87` is not reachable (streaming
sessions are never batched).

### #1042 (head `6e92e92`)

Every line is `history: zone`; the per-commit notes say what a port would take
if #1073's line were dropped.

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `b43fcce` | v41: fuse the decode hyper-connection glue (19 -> 6 dispatches per layer) | history: zone | needs an M5 test with zero and -0 residual rows; about 13 dispatches and 1 blit per layer |
| `c1bd531` | v41: fuse the decode MoE glue (router + select, shared expert, FFN tail) | history: zone | the shared-expert part is fine; the router has a stale softplus and #832's tie order; the tail is superseded by `f61a83d` |
| `d6a34d6` | v41: single-dispatch router select on M5 only; matvec + one select group | history: zone | default on this target, never run on M5; last-arriving-threadgroup pattern |
| `5b8b6ac` | v41: separate rollback switches for the router and shared-expert fusions | history: zone | needed for any A/B |
| `bc62855` | v41: expand4 can fold the routed + shared sum; early-down diagnostic | history: zone | superseded by `f61a83d` |
| `f61a83d` | v41: fuse the decode attention glue; shared down before the routed experts | history: zone | BF16 on store for Q8_0/F16; q/kv norm + KV RoPE + FP8 + window store 6 -> 1; logits collapse 4 -> 1 |
| `6e92e92` | v41: MoE fuse test compares ties to the canonical order only | history: zone | would be `drop`: it hides the tie divergence |

### #1041 (head `fdbf7f2`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `bd6f912` | v41: queue single-box decode layers and commit each without waiting | adopt -> `30-decode-layer-queue` | extends main's TP-only `queue_layers` to one box and flushes after every non-drain layer; on by default, with `DS4_METAL_DISABLE_V41_DECODE_QUEUE` and `_FLUSH` rollbacks. Two fixes: the queue is off when `layer_resident` (`--quality --ssd-streaming` otherwise fails at layer 1), and the flush is limited to `tp_world == 1`. About 81 -> 43 waits per token. Measured under streaming: decode 17.6 -> 20.0 t/s at 8K (+13.3%, 95% CI +11.9..+14.7%), ttft 5000 +8.7%, guard decode +15.1%, bitwise; same-engine schedule bench 19.90 -> 23.06 t/s |
| `fdbf7f2` | perf(v41): queue resident decode through the logits tail | history: resident | `whole_token` requires `!g->streaming`; +1.4% resident on M3 Ultra |

### #1034 (head `0a21d1a`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `9b50495` | DeepSeek V4.1 Flash: queue bounded single-host Metal SSD decode | adopt -> `30-decode-layer-queue` | test and bench flag only: `check_stream_decode_queue` (two sessions on a 512-expert cache force eviction; logits, Engram history and state compared bitwise) and the `--ssd-streaming` flag of `metal_decode_schedule_bench`, retargeted to #1041's switch names. The queue code itself is `bd6f912`'s without the flush, opt-in |

`7a18d09` (an `__APPLE__` guard merge) is not needed; `0a21d1a` is docs.

### #1033 (head `36aecab`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `66f757b` | Metal: opt-in owned slab residency for DeepSeek V4.1 Flash | adopt -> `40-ssd-expert-reads` | each slab joins a residency set attached to the queue. Measured with `--b-env` on macOS 27.0, two invocations pooled: first token after a sweep 2.3 -> 1.26 s at 2K (+82.6%) and +34.8% at 8K, ttft 5000 +1.87%, decode 2048 +1.35%, decode 8192 -0.37% (CI -0.84..-0.10, inside the start A/A's band), e2e +0.9%. Default on with the switch inverted (`DS4_METAL_DISABLE_STREAMING_SLAB_RESIDENCY`), kept by the owner as an exception to the keep rule; its test `tests/test_metal_slab_residency.m` runs from `make test` |

### #959 (head `b4605a0`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `4b9ff60` | metal: prune top-k argsort merge rounds to top_k | history: long | exact: the first k outputs of a stable merge depend only on the first k of each run. Non-causal path only; main's causal path already caps reads at 512 |
| `e8c84dd` | tests: Metal top-k argsort correctness test | history: long | its test |
| `b4605a0` | metal: factor merge-round dispatch helper | history: long | an optional refactor |

### #954 (head `1b57506`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `0c2a0d5` | metal: speed up pre-M5 decode and short prefill | history: chip | its `attn_out_low` static trip matches V4.1's shape but is pre-M5 gated |

### #952 (head `e9cc3d7`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `a2e2ea5` | Recover partial Metal SSD cache reservations on worker failure | drop | its slot return in `pending_load_release_buffers` is #1125 `a0fe413`'s fix in the same function, by another route. Both mark a used slot nil, so taking both as written only adds dead code; a slot is returned twice only if a conflict resolution drops those nil lines. If it reaches upstream/main, keep the child's `pending_load_release_buffers` with an `sf-ablate` marker. The rest (the service thread waiting on GPU work, allocation past the budget from the worker, an atomic `done_seq`) serves `metal_graph`'s async load worker, which V4.1 never runs |
| `a3043bb` | Optimize V4.1 Metal attention and overlap SSD expert loading | history | the early-load part: miss reads start right after routing, overlapping the shared expert, through the GLM-named producer `ds4_gpu_glm_stream_expert_cache_begin_selected_load_tensor`. Ported in `50-ssd-miss-overlap` (producer restored from `0aaea5a`, bitwise) and reverted: two invocations pooled, decode 8192 -0.46% (-1.16..+0.25), append +300 -0.10%, ttft 5000 +0.02%; the shared expert is too short to hide a layer's pread. The dead consumer was then deleted. Its BF16-with-RoPE fusion belongs to the `70` zone. Measured M1 Max 2.43 -> 2.44-2.50 t/s |
| `bac91c2` | Accelerate V4.1 Metal SSD prefill with explicit expert buffers | adopt -> `60-prefill-sweeps` | S3, with `c12d639`: single-chunk sweeps of 32-2048 rows read each layer's experts into two locked Metal buffers inside the 7.12 GiB prefill reserve, the next layer's read overlapping compute. Taken without `imatrix` and the pre-M5 gate; its tail-cull MoE kernels are gated to pre-M5 and not taken. Against S2c: ttft 2500 +14.2% (+13.7..+15.1), append +1500 +42.6% (+36.0..+43.5), append +300 -0.17% (-0.30..+0.03), guard decode +1.1%, bitwise, cache counters equal. Extended by `100-prefill-weight-delivery` (own code, not from #952): wide sweeps too (ttft 3500 +23.3%, 7500 +19.0%, 10000 +23.9%), and the decode cache's ready experts copied before the disk reads (append +1500 +34.8%) |
| `c12d639` | Extend V4.1 SSD prefill sweeps and release temporary Metal storage | adopt -> `60-prefill-sweeps` | with `bac91c2`: 2048 rows, the F_NOCACHE descriptor and the purgeable discard; about 370 runtime lines together, so the CI rule applied |
| `2b9d1c2` | Fuse V4.1 Metal BF16 boundaries in normalization and Q8 decode | history: zone | bit-exact, under about 1%; the `70` zone |
| `9f7e4eb` | Fuse V4.1 shared Q8 projections and BF16 SwiGLU on Metal | history: zone | as `2b9d1c2` |
| `2da41a4` | Fuse V4.1 BF16 activation and hyper-connection epilogues | history: zone | as `2b9d1c2` |
| `5d83b55` | Fuse V4.1 scalar Metal decode HC and BF16 epilogues | history: zone | as `2b9d1c2`; needs `0edc553` |
| `0edc553` | Separate GPU execution phases and reuse HC normalization operands | history: zone | the base of `5d83b55` |
| `ecf0b13` | Reuse selected V4.1 KV rows during sequential Metal decode | history: zone | as `2b9d1c2`, with indexer and mask skips |
| `2c9d48f` | Account for fixed weights in Metal manual SSD cache budgets | drop | not a fix: it redefines `--ssd-streaming-cache-experts`, capping a manual size at 7/8 of memory with the static weights counted. `82GB` would give about 7500 slots instead of 8078 at ctx 32K (about 7175 at 256K), the same as the automatic cache, and every recorded measurement at 8078 slots would stop being comparable. It would merge into `ds4.c` without a conflict: if it reaches upstream/main, block it with an `sf-ablate` marker at that sync |

### #874 (head `d06eba3`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `595e06d` | metal: restrict the matvec reduction tree to simdgroup 0 | history: resident | bit-exact and device-agnostic, hits `kernel_mul_mv_q8_0_f32`; about zero here |

### #864 (head `482e246`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `482e246` | metal: speed up IQ2_XXS MoE prefill with half LUT and split MPP | history | the half LUT only, ported in `60-prefill-sweeps` S4b (bitwise; all 2048 entries checked against the grid) and reverted on GPU section time against S3: `shared/routed ffn` share at 2048 rows (`cold-2500`) -3.8% (-4.1..-2.9) and 1452 rows -2.4% (-3.1..-1.0), 2048 rows in `cold-3500` +8.5% (+2.6..+11.6); ttfts across zero. The split MPP (one 32-row op -> two 16-row ops) is `drop: output`: it may change the accumulation |

### #849 (head `9b4bb9e`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `60051d4` | ssd streaming: prefetch the next layer's experts during idle disk time | history | a background thread runs layer L+1's router on layer L's input and pre-reads the predicted experts into staging buffers; a retain mark protects them. A port would register the F32 router and drop the hash-layer and GLM hunks: about 800 lines, so at least +1.5% decode, against a ceiling of about 1.0 ms of a 45.6 ms token (`50` S0); not ported |
| `9b4bb9e` | let DS4_PF_TOPK=0 keep the certain hash-layer prefetch without speculative top-k | drop | a knob for hash layers, which V4.1 has none of |

### #828 (head `3add8f9`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `3f20d5e` | metal: non-blocking GPU stage timestamps behind DS4_METAL_GPU_STAGE_TIMESTAMPS | open | Metal `ds4_gpu_stage_flush`/`report`; its `metal_graph_*` hooks reach only the layer-slice path and its CUDA stub targets removed code |
| `3add8f9` | metal: GPU stage timestamps cover the DeepSeek V4.1 decode graph | open | V4.1 decode stage tags; adds about 15 commits per layer when on, so it measures a different schedule |

`1950f62` is a merge.

### #778 (head `d81a28f`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `c813ff1` | metal: fix staged B-tile tensor extents in the mm_id mpp kernel | next sync | the same patch as #777 `9cb0271` |

### #758 (head `a3393d7`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `a3393d7` | metal: accelerate M5 Max indexed prefill | history | force-pushed from `e154aa8`. The `heads16_dual_rb16` kernel and gate only, ported in `60-prefill-sweeps` S4a (bitwise) and reverted on GPU section time against S3: `attention core/index` share at 2048 rows (`cold-2500`) -2.0% (-3.6..-0.7), 1452 rows +3.0% (+0.8..+4.5), 2048 rows in `cold-3500` +1.4% (-5.9..+4.1); ttft 2500 +1.9% (+0.1..+2.6). `topk_fused512` is not reachable (the V4.1 indexer top-k is causal) |

### #621 (head `6a20b13`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `8f5a745` | Metal streaming: split expert slab preads to raise NVMe queue depth | adopt -> `40-ssd-expert-reads` | each expert pread split into up to N 16 KiB-aligned pieces on the same pool; the same bytes. Measured +16% decode on M1 Pro. Here, with `--b-env`: split 4 append +300 +0.9% (pooled CI +0.20..+2.42), ttft 5000 +0.76%, decode flat; split 8 against 4 decode 8192 -1.0% (wholly below). Default 4, and the pread thread limit 9 -> 18 with it (ttft 5000 +0.66%, append +1500 +1.27%, decode flat) |
| `f7695ea` | Metal streaming: opt-in F_NOCACHE descriptor for expert preads | history | not ported: the reads run at 9-10 GB/s per task because the page cache serves part of them, and a decode token spends about 2 ms in them (`perf-record.md`, Read path); the descriptor gives up the page cache, and its A/B would inherit a colder page cache in A B B A order |
| `61e35e2` | metal: index live IQ2 SSD cache entries | history | a live-entry index for eviction, sized for V4 Flash. Measured by `110-expert-cache-efficiency`: a V4.1 victim scan visits 15360 entries in 0.05 ms, at most 0.7% of a short-answer token, below the harness and far from the +1.5% its 722 lines would need; not ported |

### #570 (head `66ca6ef`)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `a1afb82` | metal: report pread pool dispatch stats in the timing summary | adopt -> `40-ssd-expert-reads` | dispatches, `qd_avg`, `pool_gbps` and `task_gbps` in the timing summary; measurement only |
| `66ca6ef` | metal: keep expert pread threads on the important IO tier | drop | user-initiated QoS and `IOPOL_IMPORTANT`; neutral in the foreground on M1 Ultra and M5 Pro |

### upstream/main commits (not a PR)

| Commit | Subject | Verdict | Reason |
|---|---|---|---|
| `ee7e840` | cuda: improve SSD-streamed prefill with ordered expert reads | drop | CUDA. The child already reads in file order with adjacent ranges joined, and its two-buffer whole-layer read runs at disk speed. The idea it suggests, reading only the selected experts in the decoder tail of a sweep of 8192 rows or more, is closed on theory: the gain is bounded by the read wait still exposed in layers 38-39, about 0.15-0.45 s, which is 0.6-1.7% of ttft on 10K prompts and 0 below 8K, under the 1.5% bar. Reopen only if a cold 10K profile shows more than 0.4 s of read wait in layers 37-39 |

## Excluded

The 141 of the 211 candidates without a row above, and the seven PRs updated
since the review that do not touch engine files or are dominated by another
model, classed by title and hit columns. A PR that could reach V4.1's Metal
or streaming code and fits no class cleanly is read and gets a row above
instead; that is how #947 and #798 got theirs.

- Server and KV store: #1055 #1022 #1020 #1017 #1005 #1003 #1000 #985 #983
  #977 #969 #961 #960 #927 #924 #883 #882 #843 #827 #767 #752 #720 #704 #686
  #489 #363 #353 #327 #292 #148 #111 #106 #66 #59 #19.
- Agent: #963 #492 #443 #241.
- CLI, startup, build and CI: #876 #575 #379 #274 #184 #181 #119 #92.
- Tokenizer and loader: #942 #548 #545 #347 #295 #281 #82 #60 #58.
- Sampling: #841 #302 #195.
- Steering: #970 #282 #203 #168.
- Speculative decoding (DSpark, MTP, prompt lookup, suffix trees): #965 #915
  #835 #749 #677 #645 #590 #482 #480 #411 #396 #385 #371 #276 #261 #206.
- CUDA, ROCm and multi-GPU: #1130 #1116 #1070 #1064 #1036 #1031 #1011 #861
  #820 #817 #795 #717 #701 #592 #589 #568 #535 #517 #488 #451 #441 #383 #349
  #343 #187 #83.
- Vulkan: #557.
- CPU and x86: #796 #529 #511 #508 #305 #239 #218 #72.
- Other models (GLM, Qwen, MiMo, Hy3, V4 PRO, Vision-Exp): #1129 #1122 #1121
  #1047 #937 #571 #553 #528 #527 #523 #520 #502 #212.
- Distributed (a second Mac): #1018 #919 #715 #631 #401 #351.
- Multi-session batching (streaming sessions are never batched): #799 #530
  #516 #515 #67.
- KV or weight quantization and model variants (excluded by the output
  rule): #416 #265 #124.
- Quantizer and offline tools: #664 #662.
- Refactors and Metal work on a May base: #628 #286 #32 #31 #30.
