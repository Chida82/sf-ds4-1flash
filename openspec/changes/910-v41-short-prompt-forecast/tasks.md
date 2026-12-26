# Tasks

Rules for every task:
- Never commit or push: staging is allowed, a commit needs the owner's request.
- Timing runs need the owner to say the machine is free.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Never edit or build a tree while a bench runs on it.
- A test passes when its output names what ran.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. Reading

- [x] 1.1 Read `f45833a` against this tree's `ds41_selective_deliver` and the explicit-buffer reader. Result: where the forecast runs, which scratch is free (D3), how the next layer's read is started early. Result: after the true ids are read and their reads started; `mix` holds ids and weights, `routed` the norm; the next slot is free once this layer is bound.
- [x] 1.2 Check that no decode path, wide sweep or token-by-token path can reach the forecast. Result: the guards, quoted. Result: called only from `ds41_selective_deliver`, reached only when `selective` (`explicit_experts && !wide && tp_world == 1 && !image_count && total_count <= max`).

## 2. Code

- [x] 2.1 Forecast router and wanted-set merge in `ds4.c`, cap per D2; `DS4_METAL_DISABLE_V41_SHORT_FORECAST` in `ds4_env.def`. Verify: `make` with no new warning, `make test` (env-check line). Result: done; no warning.
- [x] 2.2 Test: `make test-deepseek41-selective-sweep` with the forecast on and with the switch; one forced wrong forecast (test hook) at one frontier. Verify: PASS lines for every frontier in each mode. Result: PASS at 150, 450, 962, 1962, 2112, 2176 and 16 decode steps, twice (forecast, and every guess wrong).
- [x] 2.3 Model-backed: row-tail, last-tile-pass, `--decoder-suffix`. Verify: PASS lines. Result: row-tail, last-tile-pass, decoder-suffix PASS.

## 3. Measure (timing: ask first)

- [x] 3.1 Harness A/B against `main`: short-96/128/150, append-tiny, append (+300, +512, +1500), bitwise. Result: table with CIs. Result: perf-record "910": ttft 512 +24.7%, 96-150 +36 to +43%, append +300 +5.6%.
- [x] 3.2 D4 gate. Result: kept or rejected; if rejected, a Rejected-ideas row and stop. Result: kept.
- [ ] 3.3 If kept: README `short` table, this tree against `f9d70f7`. Result: ttft 512 both columns. Open: measured 6.8 s ds4 against 5.7 s here with thermal protection on; the README table needs `fanboost pause` and a commit to cite.

## 4. Record

- [x] 4.1 `speed-bench/perf-record.md` section; `docs/upstream-prs.md` `f45833a` row; `AGENTS.md` prefill paragraph (switch and test). Result: done; `make test` (99 pass lines) and `make cpu` clean.
- [x] 4.2 Report to the owner. Result: done.
