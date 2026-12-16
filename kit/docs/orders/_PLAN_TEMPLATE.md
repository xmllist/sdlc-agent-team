# Plan <Mx-Ty>

Stage 3 (Build) artifact. The builder writes it as `docs/orders/<task>.plan.md` and commits it before
the first code commit (preflight checks the order of commits). The order is the spec; this file is
how the builder intends to meet it. The coordinator reads it before implementation starts and may
stop a wrong approach at a cost of minutes instead of review rounds.

## Approach
<3–8 lines: the design in plain words. Name the invariant each change protects.>

## Steps
1. Red tests: <AC tests and invariant tables to write first>
2. <change> in <file>
3. <change> in <file>

## Files touched
- <path> (must be inside the order's ## Files)

## Risks and checks
- <what could go wrong> → <test or check that catches it>

## Not doing
- <tempting extra the order does not ask for>
