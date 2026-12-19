# Tasks

## 1. Gate (S0, no runtime change; timing run, waits for the owner's go)

- [ ] 1.1 On `main` with the sync to `3ac9b79` landed, decode 2048 and 8192, 256 tokens, `82GB`, with `DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY=1` and `DS4_METAL_STREAMING_EXPERT_SPLIT_PROFILE=1`: miss layers per token, missing experts per layer, resident wait and missing wait per miss layer
- [ ] 1.2 Encoder timeline (`DS4_METAL_ENCODER_TIMELINE`) on 16 decode tokens: gate/up pair and down GPU time per expert
- [ ] 1.3 Ceiling per token = movable GPU time + resident wait; record S0 in `speed-bench/perf-record.md`; below 0.5% of a decode token stop here with a rejected-ideas row and the `docs/upstream-prs.md` verdict

## 2. Port

- [ ] 2.1 Pread pool: `pair_started` / `pair_ready` in the pending load, set under the pool mutex when both input tasks of a slot succeed, condition signalled (`a804790`)
- [ ] 2.2 Split-deferred branch: after the resident stage, encode the masked pair kernel for each group of newly ready slots without a CPU wait; one down pass when every slot is ready; cache entries installed only after all reads (D3)
- [ ] 2.3 Masked down kernel: resident-prefix pass that saves lane sums to MoE scratch, final pass that resumes at the first missing slot and reduces once (`a6de644`, D4)
- [ ] 2.4 `DS4_METAL_DISABLE_V41_STREAM_PAIRS` in `ds4_env.def` (`disable`, unset), read where D3 and D4 are chosen; `make env-check`
- [ ] 2.5 Split profiler counters: groups submitted and early-down slots per layer (`f231d4e`)

## 3. Verify

- [ ] 3.1 `make test`; `make test-metal-ssd-experts`
- [ ] 3.2 `make test-v41-ssd-pairs`: small cache so layers miss, every logit identical with the switch on and off, fails if no layer used the progressive path; once with the lane-sum scratch poisoned between passes
- [ ] 3.3 `make test-deepseek41-decode-switch SWITCH=DS4_METAL_DISABLE_V41_STREAM_PAIRS`

## 4. Measure (timing run, waits for the owner's go)

- [ ] 4.1 `ab_bench.py --kinds decode,cold-2500 --bitwise` against `main`, D3+D4 against switch off; if within resolution, also D3 alone to decide D5
- [ ] 4.2 Keep under the intake rule (end-to-end gain, output bitwise), else revert with a rejected-ideas row

## 5. Record

- [ ] 5.1 `AGENTS.md` decode switch list; `docs/upstream-prs.md` verdict for `a804790`, `a6de644`, `f231d4e`; `speed-bench/perf-record.md` entry with the conditions of each figure
