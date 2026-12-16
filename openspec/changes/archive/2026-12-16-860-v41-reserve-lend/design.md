# Design

## Context

This child locks every permanent cache slot at engine open (`270`, the user
wire limit of 108.8 GiB) and, since `760`, also locks the static weights when
the planned total fits under that limit less 6 GiB. The plan includes the
prefill reserve. The explicit buffers of `100` live inside the reserve.
Upstream's `bc6d1c6` adds a decode extra count on top of the budget override.
It refuses when an mlock budget cap is set, allocates borrowed slabs lazily
(never mixing permanent and borrowed slots in one buffer), and on return
synchronizes, clears borrowed entries, unlocks their pages and trims the free
list.

## Goals / Non-Goals

Goals: decode with a larger cache at no cost to the first token, appends or
peak wired memory.

Non-goals: a slab that survives sweeps (the second half of `230`'s retry
condition). That would need the sweep to run with less reserve, which `100`
sizes exactly.

## Decisions

**D1. Read the reserve's life first (S0).** The lend only helps if the
reserve's pages are free during decode. If `100`'s buffers stay allocated
(or wired) across sweeps, borrowing double-counts memory, and the design must
change first.

**D2. Lazy and locked.** Borrowed slabs are allocated when decode first needs
a slot beyond the permanent count, and mlocked as they are allocated, as `230`
did lazily before `270`. This keeps the allocation off the first token after
a sweep, which is where `230` S1 lost 455 ms.

**D3. Return cost is measured where it lands.** The return synchronizes and
unlocks before the next sweep. That cost appears in `append` and in the next
prompt's TTFT, not in decode. The harness reads `append`, `append-medium`
and `cold-*` after a decode.

## Risks / Trade-offs

- [Lazy mlock in decode met the wire limit before `270`] → the borrowed total
  is the reserve, which `760`'s plan already counts. S0 confirms the
  arithmetic, and `vm_stat` checks it.
- [Dropping borrowed entries on every sweep discards hot experts] → prefill
  seeding still fills the permanent cache. The return keeps permanent slots
  untouched.
