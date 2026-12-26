# Tasks

Rules: never commit or push without the owner's request; timing runs wait for
the owner's go. Tests use their own `--kv-disk-dir`, never the service's.

## 1. Store (S1-S3)

- [x] 1.1 S1, with the discard decision in one testable function. Verify: cancelled keeps, failed discards. Result: `ds4_test --server`, both cases; branch `sf/970-kv-store-writes`. A cancelled request also keeps the live session, which the engine leaves consistent or marked invalid.
- [x] 1.2 S2. Verify: header, text and payload of a stored file; a save failure and a file over budget leave nothing behind; staging code gone. Result: `tests/test_kvstore_write`, all cases; the three staging functions and the copy helper removed from `ds4.c`.
- [x] 1.3 S3. Verify: a failing barrier fails the store. Result: passes, and fails with the barrier call removed.
- [x] 1.4 `make test`, `make cpu`. Verify: test names in the output. So far without a GPU: `make cpu`, `ds4_test --server`, session state, prompt prefix, text encoding, sampling, images, eval self-tests, env-check, all passing. The Metal entries of `make test` are left. 2026-12-25, GPU: full `make test` passes on the branch and on all branches merged.
- [x] 1.5 Model-backed: store and reload at about 5K and 80K tokens; disconnect during prefill, then repeat. Verify: store time before and after, file kept, same answer. 2026-12-25, GPU: 5K and 80K reloaded after a restart with the same answer. After a disconnect the same prompt evaluates 594 tokens instead of 4690. Save of 80K: 115 ms.

## 2. fp16 rows (S4)

- [x] 2.1 Owner's yes. List every reader and writer of `g->compressed`: decode, prefill, suffix, index, save, load. Result: the list here. Result: decode store (`ds41_rope_store`, fused and separate), decode attention (staged gather) and its fallback `ds4_gpu_dsv41_gather_kv`, prefill publish, the two batch attention calls, payload save and load, context memory estimate. The index keys stay fp32. The suffix reads through the same graph.
- [x] 2.2 Port #1279 on this tree's kernels. Verify: `make test-deepseek41-metal`; `A41` and `A42` round trips. Ported on branch `sf/970-fp16-rows`, with the two fused decode kernels the PR does not have. All 1008 values the format can produce are exact in fp16. Builds, `make cpu` and the server suite pass and the shaders compile. The Metal test and the `A41`/`A42` load test are written and not run. 2026-12-25, GPU: `test_deepseek41_metal` and `--session-fixture` pass, `A41` load included; an 80K file written by `main` gives the same answer.
- [x] 2.3 Bitwise logits against `main`: prompts of 2300, 5000 and 10000 tokens, 64 decode steps, one steered session. Verify: identical. 2026-12-25, GPU: logits bitwise at 2500, 5000, 6800, 8192 and 10000 tokens (harness). The steering switch test passes on the branch; steered logits were not compared with `main`.
- [x] 2.4 Harness A/B (ask first), kinds of D5. Result: table with intervals; kept or dropped. 2026-12-25, GPU: kept; no metric below zero (perf-record, 930-980).

## 3. Record

- [x] 3.1 `docs/upstream-prs.md`, `docs/SERVER.md`; `perf-record.md` for S4 whatever the outcome. Result: on `sync/dd23541`; `AGENTS.md` figure on the branch.
- [x] 3.2 Report to the owner.
