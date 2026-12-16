# Design

## Context

`800` ran three builds through `speed-bench/readme_bench.py`: U0 `9954874`,
U1 `2c2efba`, C `main` at `14d60a1e`. Its table is in perf-record. Since
then:

| Side | Change | Measured where |
|---|---|---|
| `main` | `810` decay 96: decode +1.6-1.8% | perf-record, 810 |
| `main` | `840` S1 row tail: ttft 2300 +52% | perf-record, 840 |
| `main` | `850` last tile: ttft 10000 +21% | perf-record, 850 |
| upstream | 40 commits, none on single-box Metal streaming (by reading) | this change |

## Goals / Non-Goals

**Goals:**
- one table with U1, U2 and C on the `sweep` and `short` scenarios;
- a verdict line for each of the 40 commits.

**Non-Goals:**
- a sync merge: the merge-base stays `9954874`, as after `800`;
- porting anything: `880` and `890` do;
- new README tables.

## Decisions

**D1. Reuse U1.** `800`'s U1 column was measured on this machine, GGUF and
protocol two days earlier. Rerunning it costs an hour and answers a question
the reading already answers. The rule: for each table, U2 is compared with
the recorded U1; where a prefill or decode metric differs by more than 3%
(the README protocol's spread on those columns), that table's U1 is rerun in
the same session and the fresh pair replaces the recorded one. The
first-token column is exempt: `800` recorded a spread up to 155% on it.

**D2. C is measured, not reused.** `main` changed, and the `sf` column runs
in the same invocation as U2, block after block, from the same temperature.

**D3. Scenarios outside the README tables are cited.** `sweep` uses whole
tiles and `short` 512-1536 tokens, so the row tail (2300) and the last tile
(10000) do not appear. Their rows quote the harness medians of `840` and
`850` for C, and upstream has no figure there. An upstream run at those two
sizes is task 3.3, optional.

**D4. Commits by group.** One row per commit that touches a file this child
has; one row per group for the rest.

## Verdicts by reading

| Group | Commits | Verdict |
|---|---|---|
| Vision pairing | `f966b23` (`c7a1aa4`), `66a8d7b`, `812770d` | adopt -> `880`: this child pairs 1214 with the first release's encoder |
| Converters | `9280e4e`, `ff83efc` | not reachable: `gguf-tools/deepseek41_*.py` are not here |
| Steering and CLI | `dd8d342`, `b9ff4b1`, `861af30`, `17fe560`, `f9d70f7` | adopt -> `890` |
| ROCm | `a92f2e6`, `e7e0648`, `893c405`, `722e2d1`, `94b8881`, `bf94887`, `aac999e`, `60e00f2`, `e742273`, `e39c961`, `f85cdaa`, `696ca1f`, `ee76e16`, `cf99766`, `66ab038`, `81386b9` | not reachable. Their shared-file hunks sit under `DS4_ROCM_BUILD`; the mechanisms (two slots, seed from the layer present, cached experts skipped) are this child's `100` and `268` |
| CUDA and Spark | `d4bde5c`, `ebd9227`, `2c6a966` | not reachable. `d4bde5c`'s overlap is `132`/`210` here |
| Agent | `a65bcd9`, `e8f808e` | not reachable: no agent binary |
| Two-Mac Metal | 8 commits | below |

## Two-Mac Metal commits

None can be run here: there is one Mac. Each was read against this child's
code to see whether it applies without a port and whether it can touch a
single box.

| Commit | What it does | Needs | Single box | Verdict |
|---|---|---|---|---|
| `7126512` | TP decode queues through layer 13 and the head | head half: `4fbbc4a`'s queued head (history: no gain here). Drain half: one term in `ds41_graph_step`, on this child's own queue | untouched (`tp_world == 2` term) | applies (1 line); not taken untested |
| `1c3a838` | encoder tiles up to the prefill cap on two Macs, 4096-12288-row appends | this child's `wide` differs from upstream's (no `suffix_all`) | untouched (`tp_world == 2`, own switch) | applies in form (9 lines); not taken untested |
| `e8a00e4`, `12dc2fe` | per-token RoPE table on both TP shards, and its test | `f0b4f55`'s RoPE table, a candidate of `720` | - | rides `720` if it lands |
| `add43a8` | shared expert next to resident IQ2 routes | `e91c453`'s TP concurrent FFN encoder, not here | - | needs a port; no |
| `8a70d84` | half-logit frames on RDMA | the execution-mode handshake, dropped here (`sf-ablate(tp)` in `ds4_engine_tp_bind`) | - | with the handshake, if it returns |
| `788cb74` | decoder suffix on TP ranks | `565db43` (dropped) | - | no: "can change rounding", excluded by the output rule |
| `8285ac4` | docs with the figures of the above | - | - | no: figures of code not here |

`7126512` and `1c3a838` are the only two that fit without a port, and neither
can change a single-box run. They are left out unless the owner asks for
them: this child's two-Mac path has not run since the handshake was dropped
and never on 1214, so a change to its queue order or tile size cannot be
shown correct here. If asked for, `7126512`'s drain half is the safer of the
two: its precondition (each Engram table owns its buffer, `1be7b4d`) is in
this tree, and `DS4_METAL_DISABLE_V41_TP_DECODE_QUEUE` still restores the
per-layer drain.


## Risks / Trade-offs

- U1 reused from another day -> D1's 3% rule and the rerun it triggers.
- The reading is wrong and U2 did move -> the table shows it; the commit is
  then found by bisecting the eight Metal commits, a task added at that
  point, not planned now.
- An upstream build at `f9d70f7` fails here -> as in `800`: record the error
  and stop; do not patch upstream.
