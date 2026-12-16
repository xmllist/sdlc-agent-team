# Order Mx-Ty — <one-line title>

Kind: normal | risk
Base: main
Network: no
Slice: <Mx-Sn> | none

## Goal
<2–5 sentences: the behaviour required, not how to build it.>

## AC
- <copy every AC line of the task from docs/PLAN.md verbatim>

## Invariants
<Risk tasks only. Each line is a checkable statement covering a whole family of cases, e.g.
"for every ID absent from a complete day snapshot, the item is closed; a reappearing ID is rejected".
Each has a table or property test listed under AC tests.>
- INV1: <statement>

## Files
- <exact path; a trailing / means the whole directory>

## Don't
- No edits outside Files. No new dependency unless listed here.
- Do not edit PLAN, .review/, other tasks' tests. Do not push or merge.

## AC tests
- AC1: <test file path> :: <part of the test name>

## Migration regressions
<Only when the diff has a migration. One existing test path per line, no prose.>

## Bootstrap regressions
<Only when the diff touches an app bootstrap file. Same line discipline.>

## Known traps
<Project trap list; the builder writes a test for each that applies.>

## Performance budget
<Performance tasks only: phase budgets that add up to the total, N runs, warm-up, quiet machine,
stop rule (see OPERATIONS §5).>

## Rulings
- **R1. <title> (Fable, <date>).** <ruling and reason>
- **O1. <title> (owner, <date time>).** <policy decision>
- R<n> extended by owner <date time>: <reason>  (one line per round above the cap)
