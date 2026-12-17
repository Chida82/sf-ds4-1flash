# Design

## Context

Two steering sites will exist on the V4.1 graph:

| | Profile (`401`, here) | Raw file (upstream `dd8d342`) |
|---|---|---|
| Admission | `--steering-profile`, server `--steering-profile-on-request` | CLI `--dir-steering-file` |
| Site | weighted HC attention-input fold, after Engram, before the norm | each of the four post-FFN residual streams, after the HC expand |
| Vectors | up to two, phase-gated, with a schedule | one per layer, a zero row skips the layer |
| Strength | fixed by the profile | `--dir-steering-ffn`, live `/steer`, `--dir-steering-fade` |
| Switch | per session, drops live KV (`630`) | per session, cached tokens stay (upstream) |

The profile engine stores its vector paths in the engine's
`directional_steering_file` and `directional_steering_file2`. Upstream's
session-creation hook loads `e->directional_steering_file` as the FFN vector.
Ported as written, a profile's vector would be loaded a second time at the
FFN site.

## Goals / Non-Goals

**Goals:**
- the CLI's raw options behave as upstream's on V4.1;
- the off state is bitwise the unsteered model;
- the profile path is untouched.

**Non-Goals:**
- raw options in the server or the eval;
- composing a profile with a raw vector;
- an attention-site raw vector (upstream refuses it too);
- replacing the recommended profile.

## Decisions

**The FFN vector loads only for a raw file.** Session creation calls
`graph_load_steering` when the engine has a steering file and no profile
(`steering_profile_path` unset). Alternative: a second engine field for the
raw path. Rejected: the mutual-exclusion check at engine open already
guarantees one or the other.

**Upstream's hook, at upstream's three places.** `ds41_after_ffn` runs after
the HC expand in `ds41_graph_after_moe` (decode and every per-row loop of the
sweep, the `840` selective rows included, since a row copy carries the
fields), after the batched expand of the sweep, and in the batched step.
Each per-row caller is checked against `DS41_PREFILL_ROWS`: the hook must
read the row's residual, not the graph's.

**Live strength is the session's.** `ds4_session_set_directional_steering_ffn`
sets the graph's scale when a raw vector is loaded, and keeps the `401`
error otherwise. Cached tokens stay as they were, as upstream documents. The
profile switch keeps its own rule (a change drops live KV).

**A loaded raw vector counts as steered for persistence.** The predicate
behind "Steering and persistent state" also holds when the graph has a raw
vector, whatever the current scale: a faded reply was still computed under
steering. Upstream does not refuse; this child already does for profiles and
one rule is simpler than two.

**The fade is the raw file's only.** `--dir-steering-fade` requires
`--dir-steering-file`, as upstream. A profile carries its own schedule
(`403`, `418`).

**`--inject` is independent of steering.** It appends rendered text after
the assistant marker and forces the session path. The profile's think and
answer gates read the phase from the tokens, so an opening inside the
reasoning must leave the gate in the think phase: tested, not assumed.

**`build_direction.py` drops upstream's `DS4_ROCM_GRAPH_DUMP_NONINVASIVE`
line.** This build would report it as a `DS4_*` name it never reads.

**No speculative lines.** The two hunks of `861af30` that resume a
speculative batch after the fade have no site here.

## Risks / Trade-offs

- Two sites, two mental models -> the docs open with the table above and say
  which admission reaches which.
- A sweep and a token-by-token run must steer the same rows the same way, or
  the schedule decides the steered output more than it already does ->
  upstream's regression test, plus one schedule comparison with steering on.
- The hook sits on the decode path -> it returns before any GPU call when the
  scale is zero or the layer's row is zero; the bitwise test covers it.

## Open Questions

- Whether upstream's 1214 vector is worth a slot in a profile. Group 5
  measures it; the answer does not block the port.
