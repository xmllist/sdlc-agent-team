# Intent <Mx> — <one-line outcome>

Stage 1 (Plan) artifact. One file per milestone or feature, written with the owner before any order.
Orders link to it with `Intent: docs/intent/<Mx>.md`. Keep it under one page.

Owner: <name or role accountable for the outcome>
Success metric: <one measurable number and threshold, e.g. "p95 file import < 60 s on 10k rows">
Kill date: <YYYY-MM-DD>  (if the metric is not met by then: kill, shrink or re-decide; never drift)
Outcome: <empty until decided: met <date> | killed <date> | extended to <date> by owner>

## Problem
<Who has it, how often, what it costs today. Facts, not the solution.>

## Users and moments
- <user role>: <the moment they need this>

## Constraints
Real (security, compliance, money, contracts):
- <constraint and its source>
Assumed (legacy rituals to question; "divide by 30": what would it take to ship in 3 days?):
- <assumption>

## Non-goals
- <what this milestone deliberately does not do>

## Verification first
<How we will know it works before building it: oracle tests, evals, fixtures, telemetry to watch
after deploy (feeds docs/runbooks/telemetry.md).>

## Open questions
- Q1: <question> → <who decides: Fable | owner>
