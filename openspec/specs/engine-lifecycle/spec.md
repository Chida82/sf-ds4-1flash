# engine-lifecycle Specification

## Purpose

Defines what a V4.1 engine gives back to the machine when it closes.

## Requirements

### Requirement: Close returns the wired memory of a streaming engine
After `ds4_engine_close`, the memory the engine wired (expert cache slots,
static weight locks, narrow decode copies, prefill reserve buffers) SHALL be
unlocked and released. Metal and the system counter return them 0.8-1.6 s
after close, so the next open in the same process SHALL wait (at most 5 s)
until the wired total is within 1 GiB of its value before the previous engine
was opened.

#### Scenario: Three engines in turn
- **WHEN** one process opens a streaming engine with a 16 GiB expert cache, runs a short prefill and decode, closes it, and does this three times
- **THEN** no cycle wires more than 3 GiB above the first (a kept cache adds 8.4 GiB), and within 5 s of the last close the wired total is within 1 GiB of the value before the first open

### Requirement: A second engine in the same process behaves like the first
An engine opened after another was closed in the same process SHALL admit the
same expert cache and produce the same logits as the first.

#### Scenario: Reopen is bitwise
- **WHEN** the reopen test decodes the same 16 tokens after the same 256-token prefill in each cycle
- **THEN** the logits of every cycle are bitwise equal and the cache line reports the same slot count

### Requirement: An engine that does not fit under the wire limit does not start
A streaming engine SHALL refuse to open when the memory already wired (other
processes and its own locked statics), its full expert cache, the prefill
reserve and a 6 GiB margin exceed `vm.global_user_wire_limit`. It SHALL NOT
shrink the cache to fit, and the refused open SHALL leave nothing wired.

#### Scenario: Wire limit too low for the cache
- **WHEN** a 16 GiB engine opens with `DS4_METAL_TEST_WIRE_LIMIT_GIB` 3 GiB short of what it needs
- **THEN** `ds4_engine_open` fails with an error naming the wired bytes and the limit, and the wired total returns to its value before the open
