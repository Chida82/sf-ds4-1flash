# Tasks

Rules: never commit or push without the owner's request; no GPU needed.

## 1. Sync

- [x] 1.1 From the orchestrator (`SYNC.md`), start the sync to `dd23541`; keep this tree for `ds4.c`, drop `ds4_mistral5_cuda.cuh` and `tests/test_mistral5_parity.py`. Verify: `git diff main -- ds4.c ds4_metal.m metal` is empty. Result: `git merge --no-ff --no-commit` in worktree `930-sync-dd23541` (branch `sync/dd23541`), staged and still open as a merge; the diff is empty. Every upstream hunk in `ds4.c` is Mistral.
- [x] 1.2 Check the two shared hunks, `docs/MODELS.md` and `tests/test_server_vision_live_state.py`. Verify: no Mistral text or test remains. Result: no Mistral text; the vision live-state test keeps only the generic `finish_reason` check.
- [ ] 1.3 `make test`, `make cpu`. Verify: the lines naming the tests that ran. Not run: the compiled code is identical to `main`.

## 2. Registry

- [x] 2.1 Re-list PRs updated after 2026-12-24 and re-check the recorded heads. Verify: moved heads written here. Result: list read again on 2026-12-24 at the end of the day. The heads of #1469, #1489 and #1425 are the recorded ones. #1008 and #1013 (image resize speed) were updated today and have no verdict.
- [x] 2.2 Copy the tables of `design.md` into `docs/upstream-prs.md`; set "Last review" and the start of the next one to 2026-12-24. Result: section "Sync `dd23541` and PR review (2026-12-24)".
- [x] 2.3 Rows for #1489, #1321 and #1281 in the Rejected ideas or registry, with the reopening condition. Result: rows in the same section, "Not taken".
- [x] 2.4 Report to the owner.

## Trial merge of the branches (2026-12-24)

`960`, `950` (both), `970` (both), `940` and `980` merge in that order with one
conflict: two test lists in the `Makefile`, `940` against `970`; keep both
sides. The merged copy builds (Metal and `make cpu`) and passes the twelve CPU
suites. Nothing was dispatched to the GPU.
