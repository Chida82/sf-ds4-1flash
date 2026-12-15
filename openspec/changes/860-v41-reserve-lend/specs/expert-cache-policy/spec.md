# Spec Delta

## ADDED Requirements

### Requirement: Decode may borrow the idle prefill reserve
On a single box under SSD streaming, scalar decode MAY use the prefill
reserve as extra expert-cache slots while no sweep holds it. Before a sweep
binds its layer buffers, every borrowed slot SHALL be emptied and unlocked,
and the permanent cache SHALL be unchanged by the return.
`DS4_METAL_DISABLE_V41_DECODE_RESERVE_LEND=1` SHALL disable borrowing.

#### Scenario: Borrow and return
- **WHEN** a session decodes 2500 tokens after an 8192 prefill, then appends 2048 tokens
- **THEN** the cache holds more than its permanent slot count during decode, the append's sweep starts with exactly the permanent slots, and logits are bitwise equal to a run with borrowing disabled

### Requirement: Borrowing does not slow the first token or raise peak wired memory
Borrowing SHALL NOT put an allocation between a sweep's end and its first
token, and peak wired memory SHALL stay within the engine's wired plan.

#### Scenario: First token after a sweep
- **WHEN** the harness compares borrowing on and off
- **THEN** the first token after a sweep has no interval wholly below zero, and `vm_stat` peak wired with borrowing on exceeds the off run by no more than 0.5 GiB
