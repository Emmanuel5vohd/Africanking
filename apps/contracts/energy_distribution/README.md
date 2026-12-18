# Energy Distribution Contract

## Overview

This contract distributes generation credits (integer token subunits) to cooperative members according to configured distribution percentages. It is part of the cooperative-management product direction: credits are assigned to cooperative members, not to an external certificate marketplace, and this contract makes no I-REC/ESG certification claim.

## Proportional Allocation

Allocation is exact and overflow-safe.

### Deterministic remainder handling

Given a generation amount `total` (in integer subunits) and member weights/percentages `w_i`:

1. Each member's base share is `floor(total * w_i / sum(w))`, computed with checked arithmetic.
2. The sum of base shares is `<= total`; the remainder `r = total - sum(base shares)` is distributed deterministically.
3. Remainder subunits are assigned one at a time in descending order of fractional remainder `(total * w_i) mod sum(w)`, breaking ties by ascending member index (stable, deterministic).
4. The invariant `sum(allocated_i) == total` holds for every valid input.

### Bounds and checked arithmetic

- All multiplications and additions use checked arithmetic (`checked_mul`, `checked_add`, `checked_sub`).
- Inputs that would overflow `i128` (e.g. `total * w_i` exceeding `i128::MAX`) are rejected with an explicit error rather than wrapping or saturating.
- Zero total, empty member sets, and weights summing to zero are rejected.
- Percentages/weights must be non-negative and within supported bounds; invalid inputs fail closed.

### Auditability

Each allocation result exposes per-member detail: member address, weight, base share, remainder bonus, and final allocated amount. This allows auditing each member's share against the generation amount. Allocation events/storage remain compatible with existing persisted state; no migration is required for existing records.

## Testing

Property-based tests cover member counts, percentage distributions, precision boundaries, and maximum values, asserting the exact-sum invariant and rejection of overflowing/invalid inputs. Contract tests cover invariants, invalid inputs, and upgrade compatibility.

## Validation

Run the contract test suite (e.g. `cargo test -p energy_distribution`) and report exact commands and results in the PR. Do not claim production readiness based only on local happy-path testing.
