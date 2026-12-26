# Tasks

Rules: never commit or push without the owner's request.

## 1. History check (S1)

- [x] 1.1 Failing test for D1 on `/v1/messages` and `/v1/responses`. Verify: the live tier is selected on the edited history. STOP and report if it is not. Result: reproduced at unit level: with the check disabled the new tests fail 10 times. The service log shows no use of this tier, so its current clients do not meet the defect.
- [x] 1.2 Read #1175 against the slot's remembered transcript. Result: whether D2's record is enough, quoted. Result: not enough; the slot keeps the hash of the history before the tool results.
- [x] 1.3 Implement. Verify: 1.1 passes; tests for unchanged, reasoning omitted, edited system or tools, changed image, results only. Result: `test_tool_replay_needs_same_history`; branch `sf/960-server-replay`. Not taken from #1175: user messages queued after tool results on Responses.

## 2. Responses (S2)

- [x] 2.1 #1417, #1161 and #1162, V4.1 paths only, with their tests. Verify: streaming and full response for each. Result: ported with tests.
- [x] 2.2 `make test`, `make cpu`. Verify: test names in the output. So far without a GPU: `make`, `make cpu`, the CPU suites, all passing. The Metal entries are left. 2026-12-25, GPU: full `make test` passes on the branch and on all branches merged.

## 3. Model-backed

- [x] 3.1 A scripted tool session of about 10 turns on each API, before and after. Verify: evaluated tokens per turn equal, answers identical at temperature 0. 2026-12-25, GPU: 11 turns on each API: same answers, 12-13 tokens evaluated per turn, before and after.
- [x] 3.2 The same session with the history compacted at turn 6. Verify: prompt size drops and a fact present only in the summary is used. 2026-12-25, GPU: on `main` the compacted history is ignored (2564 tokens, the old transcript); now 385 tokens, and the code given in the summary is used.

## 4. Record

- [x] 4.1 `docs/upstream-prs.md`, `docs/SERVER.md`. Result: `SERVER.md` on the branch, `upstream-prs.md` on `sync/dd23541`.
- [x] 4.2 Report to the owner. No A/B: the compute path is untouched.
