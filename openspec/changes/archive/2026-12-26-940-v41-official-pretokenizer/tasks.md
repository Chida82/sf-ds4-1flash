# Tasks

Rules: never commit or push without the owner's request; no GPU before 3.

## 1. Decision

- [x] 1.1 Owner's yes to the output change (proposal, "Output changes"). Sections 3 and 4 do not start without it; section 2 was prepared on branch `sf/940-official-pretokenizer`. Adopted 2026-12-25.

## 2. Code (CPU only)

- [x] 2.1 Unicode table file and the new split in `ds4.c`; delete the functions left without a caller. Verify: `make`, `make cpu`, no new warning. Result: both build, no warning; table in `ds4_unicode.inc`.
- [x] 2.2 Test with #1346's 241 vectors, in `make test`. Verify: the count line; the old split differs on real text (2.3). Result: 241/241.
- [x] 2.3 Corpus check against the official 1214 `tokenizer.json`, tool and cache in a temporary directory: the proposal's table, plus one long Italian and one Chinese text. Verify: all equal; tokenization time of `promessi_sposi.txt` before and after. Result: 73 of 73 real texts equal (54 before); 279 of 300 random Unicode texts (0 before). The 21 left hold characters the official splitter does not class: a probe of every assigned range found 492, unassigned in Unicode 16. `promessi_sposi.txt` 123-155 ms before, 148-177 after, for 1.3 MB.
- [x] 2.4 ASCII identity: every tracked ASCII source and `.md` file, old against new. Verify: 0 differences. Result: 434 files, 0 differences.

- [x] 2.5 Full `make test` (it dispatches Metal). Run so far without a GPU: `ds4_test --server`, session state, sampling, text encoding, env-check, all passing. 2026-12-25, GPU: full `make test` passes on the branch and on all branches merged.

## 3. Model-backed

- [ ] 3.1 `ds4_test` entries by name (not `--all`): long story, tool calls, server. Verify: PASS lines. 2026-12-25, GPU: `--session-snapshot`, `--long-context`, `--think-tool-recovery` pass on the merged tree. `--tool-call-quality` not run (hours in streaming).
- [x] 3.2 Parity oracle. Expected: identical where the prompt is ASCII. List any prompt that differs and check its tokens against the official tokenizer. 2026-12-25: 10 of 11 identical. The 5K prompt differs: its one `»` before a blank line is one token (31682), as in the official tokenizer, two upstream; without this change it is identical.
- [x] 3.3 `sf-ds4-1flash-eval --suite core` once, next to the last recorded result. Verify: no drop beyond the known run-to-run variation. Not run, with reason: none of the 142 eval questions changes tokens. Instead: six typographic texts copied exactly 6 of 6, 5 of 6 on `main`.

## 4. Record

- [x] 4.1 `docs/upstream-prs.md` (#1346, and "Child divergences" until upstream merges it); `perf-record.md`: the bench text changes tokens here. Result: on branch `sync/dd23541`.
- [x] 4.2 Report to the owner.
