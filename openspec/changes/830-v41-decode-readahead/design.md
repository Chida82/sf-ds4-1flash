# Design

## Context

This child's decode, per layer:
1. Router batch (attention, HC mix, router, mailbox), committed with the
   shared expert (`132`/`210`).
2. The CPU reads the ids from the mailbox and looks them up in the cache.
3. Misses start on the 18-thread pread pool (`145`: resident experts compute
   in a separate stage while a miss loads).
4. The routed batch is committed.

A miss costs a pread of 9.49 MiB (gate, up and down), about 0.5 ms. Upstream
`2c2efba` has the same steps under other names, plus the forecast of
`a646358`/`da02932`. Its `ds41_should_forecast` reads `ri_diskio_bytesread`
once per token, keeps a 3:1 running average, and switches on at 128 MiB per
token, off at 64.

## Goals / Non-Goals

Goals: know the ceiling on this machine before porting. If it pays, port with
the fewest lines that keep this child's decode structure.

Non-goals: no read into cache slots on a guess (`145`/`170` measured that
policy). No change to cache admission. No prefill.

## Decisions

**D1. Measure upstream in place first.** Upstream at `2c2efba` (the `800`
worktree) runs decode at 2048/8192 with `DS4_METAL_V41_SSD_LOOKAHEAD=1` and
`=0`, ABBA twice, same flags as the harness. This measures the mechanism with
its own code and kernels, which a port could only approximate. The ratio is
the ceiling. Also log the per-token physical reads (a scratch
`proc_pid_rusage` print: the counter is per process and needs no root) in this child's decode, to know whether the
default gate would fire.

**D2. Port only past a 2% ceiling.** `145` paid 2.1% for its guess.
Upstream's GPU guess costs a norm, a BF16 router matmul and a top-6 per layer
on the GPU queue, which the decode timeline shows as GPU time. A ceiling under
2% leaves no room for the port's own costs on this child's tighter schedule.

**D3. Where the guess goes in this child.** The forecast router must run after
this layer's FFN input exists and before the routed batch is committed, so
that it rides in the batch the CPU already waits on. `da02932` reads guess
and route at one sync point. Here that point is `210`'s mailbox: the guess's
ids go into the same mailbox publish, so there is no extra readback. S1 starts
by checking this against `ds41_moe_partial` and the mailbox layout. If the
mailbox cannot carry 6 more ids without a second wait, STOP and ask.

**D4. Gate thresholds.** Keep upstream's 64/128 MiB first. If D1's log shows
this child's decode under 64 MiB per token at `82GB` while forced read-ahead
gains, S2 sets this child's thresholds from the logged rates, and the harness
judges S2 against S1.

## Risks / Trade-offs

- [`F_RDADVISE` hints compete with demand reads on one drive] → required reads
  are issued first (`da02932`), and the hint is advisory.
- [The per-token rusage syscall costs CPU] → upstream calls it once per token.
  A switch-off run measures it.
- [The forecast's extra GPU work lands on the critical path] → this is
  exactly what D1's forced-on run measures. Nothing is ported if it loses.
