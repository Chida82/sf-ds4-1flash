# Tasks

- [x] 1.1 Reader: experts below the share's bound go through the cached descriptor, runs break at the bound. Verify: `make` without warnings, `make test` (env-check line). Result: done; `make` without warnings, env-check 529 names.
- [x] 1.2 `make test-deepseek41-selective-sweep` with the share on. Verify: PASS lines. Result: not run: rejected at 3.1.
- [x] 2.1 Size screen: bench at 2048 and 4096, 0 / 8 / 14 / 20 GiB. Result: table. Result: perf-record "990": 8 GiB +6.7%, 14 +8.1%, 20 +3.1% with decode -7%.
- [x] 2.2 A/B against `main`, bitwise: decode, cold, append. Result: table with CIs. Result: not run: the server test decided first.
- [x] 2.3 Server, one process, different prompts. Result: ttft with and without. Result: prefill -1%, decode -1.5 to -2.7%.
- [x] 3.1 D3 gate. Kept, or a Rejected-ideas row. Result: not kept; Rejected-ideas row added, prototype removed.
- [x] 3.2 If kept: default size, `AGENTS.md`, `speed-bench/perf-record.md`. Result: not applicable.
- [x] 3.3 Report to the owner. Result: done.
